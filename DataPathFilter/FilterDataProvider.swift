import Darwin
import Foundation
import Network
import NetworkExtension
import Security
import os

final class FilterDataProvider: NEFilterDataProvider {
    private struct State {
        var blocked = Set<String>()
        var watched = Set<String>()
        var blockAll = false                       // drop every non-local flow
        var watchAll = false                       // data verdict for every flow, so blockAll can cut open ones
        var lastRead = Date.distantPast
        var flows: [UUID: Flow] = [:]              // watched flow -> identities + open directions
        var flowOrder: [UUID] = []                 // insertion order, oldest first (may hold stale ids)
        var idCache: [ProcKey: String?] = [:]      // (pid, pidversion) -> signing identifier (nil = unresolved)
        var idOrder: [ProcKey] = []
    }
    private struct Flow { var ids: [String]; var inDone = false; var outDone = false }
    private struct ProcKey: Hashable { let pid: pid_t; let version: UInt32 }
    private let state = OSAllocatedUnfairLock(initialState: State())
    private var observation: NSKeyValueObservation?
    // 64 KB peek: a smaller window re-checks the blocked set sooner on busy streams. Cost: more verdict
    // round-trips on bulk transfers (a 100 MB download = ~1600 callbacks, negligible CPU).
    private static let peek = 64 * 1024
    private static let flowLimit = 4096
    private static let idCacheLimit = 512

    /// libsystem exports it but no header declares it; skipped when missing.
    private static let responsiblePid: (@convention(c) (pid_t) -> pid_t)? = {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil } // RTLD_DEFAULT
        return unsafeBitCast(sym, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    private func reload() {
        let cfg = filterConfiguration.vendorConfiguration
        let b = Set(cfg?["blocked"] as? [String] ?? [])
        let w = Set(cfg?["watched"] as? [String] ?? [])
        let ba = cfg?["blockAll"] as? Bool ?? false, wa = cfg?["watchAll"] as? Bool ?? false
        state.withLock { $0.blocked = b; $0.watched = w; $0.blockAll = ba; $0.watchAll = wa; $0.lastRead = Date() }
    }

    /// Fallback for a KVO that never fires: every decision re-reads the live
    /// `filterConfiguration` (the framework updates it in place), at most once a second.
    private func current() -> (blocked: Set<String>, watched: Set<String>, blockAll: Bool, watchAll: Bool) {
        if state.withLock({ Date().timeIntervalSince($0.lastRead) > 1 }) { reload() }
        return state.withLock { ($0.blocked, $0.watched, $0.blockAll, $0.watchAll) }
    }

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        reload()
        observation = observe(\.filterConfiguration, options: [.new]) { [weak self] _, _ in self?.reload() }
        let rule = NENetworkRule(remoteNetworkEndpoint: nil, remotePrefix: 0, localNetworkEndpoint: nil, localPrefix: 0,
                                 protocol: .any, direction: .outbound)
        let settings = NEFilterSettings(rules: [NEFilterRule(networkRule: rule, action: .filterData)], defaultAction: .allow)
        apply(settings) { completionHandler($0) }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        observation = nil
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        let (blocked, watched, blockAll, watchAll) = current()
        if blocked.isEmpty && watched.isEmpty && !blockAll && !watchAll { return .allow() }
        if case .hostPort(let host, _)? = (flow as? NEFilterSocketFlow)?.remoteFlowEndpoint,
           isLocalHost(Self.hostString(host)) { return .allow() }
        if blockAll { return .drop() }
        let ids = identities(of: flow)
        if ids.contains(where: { isBlocked(identifier: $0, blocked: blocked) }) { return .drop() }
        guard watchAll || ids.contains(where: { isBlocked(identifier: $0, blocked: watched) }) else { return .allow() }
        track(flow.identifier, ids)
        return .filterDataVerdict(withFilterInbound: true, peekInboundBytes: Self.peek,
                                  filterOutbound: true, peekOutboundBytes: Self.peek)
    }

    override func handleInboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data) -> NEFilterDataVerdict {
        recheck(flow, passing: readBytes.count)
    }

    override func handleOutboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data) -> NEFilterDataVerdict {
        recheck(flow, passing: readBytes.count)
    }

    override func handleInboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        finish(flow.identifier, inbound: true)
        return .allow()
    }

    override func handleOutboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict {
        finish(flow.identifier, inbound: false)
        return .allow()
    }

    private func track(_ id: UUID, _ ids: [String]) {
        state.withLock { s in
            if s.flows.updateValue(Flow(ids: ids), forKey: id) == nil { s.flowOrder.append(id) }
            // Evict oldest (a still-open evicted flow is re-resolved in recheck, not lost). Order may hold
            // ids that already finished; those are skipped for free.
            if s.flows.count > Self.flowLimit {
                while s.flows.count > Self.flowLimit * 3 / 4, !s.flowOrder.isEmpty { s.flows.removeValue(forKey: s.flowOrder.removeFirst()) }
            }
            if s.flowOrder.count > Self.flowLimit * 2 { s.flowOrder = s.flowOrder.filter { s.flows[$0] != nil } }
        }
    }

    /// Entry goes away only when both directions are done; half-close keeps the other direction cuttable.
    private func finish(_ id: UUID, inbound: Bool) {
        state.withLock {
            guard var f = $0.flows[id] else { return }
            if inbound { f.inDone = true } else { f.outDone = true }
            if f.inDone && f.outDone { $0.flows.removeValue(forKey: id) } else { $0.flows[id] = f }
        }
    }

    /// Open flow: re-check its stored identity against the current blocked set.
    private func recheck(_ flow: NEFilterFlow, passing n: Int) -> NEFilterDataVerdict {
        let (blocked, _, blockAll, _) = current()
        if blockAll {
            state.withLock { _ = $0.flows.removeValue(forKey: flow.identifier) }
            return .drop()
        }
        var ids = state.withLock { $0.flows[flow.identifier]?.ids }
        if ids == nil {   // evicted or never tracked: resolve again (cached per process) instead of allowing blindly
            let fresh = identities(of: flow)
            track(flow.identifier, fresh)
            ids = fresh
        }
        if ids!.contains(where: { isBlocked(identifier: $0, blocked: blocked) }) {
            state.withLock { _ = $0.flows.removeValue(forKey: flow.identifier) }
            return .drop()
        }
        return NEFilterDataVerdict(passBytes: n, peekBytes: Self.peek)
    }

    // MARK: identity

    /// Signing identifiers of the socket owner, the originating app and the responsible process.
    private func identities(of flow: NEFilterFlow) -> [String] {
        var ids: [String] = []
        var keys: [ProcKey] = []
        var tokens: [Data] = []
        if let t = flow.sourceAppAuditToken { tokens.append(t) }
        if #available(macOS 13.0, *), let t = flow.sourceProcessAuditToken, !tokens.contains(t) { tokens.append(t) }
        for t in tokens {
            guard let k = Self.key(token: t) else { continue }
            keys.append(k)
            if let id = cachedIdentifier(k, attributes: [kSecGuestAttributeAudit: t], pid: k.pid) { ids.append(id) }
        }
        for k in keys { ids += responsibleIdentities(pid: k.pid) }
        return Array(Set(ids))
    }

    /// Responsible process is looked up by pid only; the cache key uses the pidversion read from its own
    /// audit-less guest lookup, so a reused pid is not confused (version = process start time stand-in, 0 if unknown).
    private func responsibleIdentities(pid: pid_t) -> [String] {
        guard let fn = Self.responsiblePid else { return [] }
        let r = fn(pid)
        guard r > 0, r != pid else { return [] }
        return cachedIdentifier(ProcKey(pid: r, version: Self.pidVersion(r)), attributes: [kSecGuestAttributePid: r], pid: r).map { [$0] } ?? []
    }

    /// Cache hit (nil included) skips every Sec* call. Oldest entry is evicted past the limit.
    private func cachedIdentifier(_ k: ProcKey, attributes: [CFString: Any], pid: pid_t) -> String? {
        if let hit = state.withLock({ $0.idCache[k] }) { return hit }
        let (id, source) = Self.signingIdentifier(attributes: attributes, pid: pid)
        Self.log.info("pid \(pid, privacy: .public) signing=\(id ?? "nil", privacy: .public) via \(source, privacy: .public)")
        state.withLock {
            if $0.idCache.updateValue(id, forKey: k) == nil { $0.idOrder.append(k) }
            while $0.idCache.count > Self.idCacheLimit { $0.idCache.removeValue(forKey: $0.idOrder.removeFirst()) }
        }
        return id
    }

    /// audit_token_t.val[5] = pid, val[7] = pidversion (audit_token_to_pid/pidversion need libbsm, not linked).
    private static func key(token: Data) -> ProcKey? {
        guard token.count == MemoryLayout<audit_token_t>.size else { return nil }
        return token.withUnsafeBytes {
            ProcKey(pid: pid_t(bitPattern: $0.loadUnaligned(fromByteOffset: 5 * 4, as: UInt32.self)),
                    version: $0.loadUnaligned(fromByteOffset: 7 * 4, as: UInt32.self))
        }
    }

    /// Stand-in for pidversion of a bare pid: process start time (secs ^ usecs) from proc_pidinfo; 0 when gone.
    private static func pidVersion(_ pid: pid_t) -> UInt32 {
        var info = proc_bsdinfo()
        let n = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size))
        return n > 0 ? UInt32(truncatingIfNeeded: info.pbi_start_tvsec) ^ UInt32(truncatingIfNeeded: info.pbi_start_tvusec << 8) : 0
    }

    private static func hostString(_ host: Network.NWEndpoint.Host) -> String {
        switch host {
        case .ipv4(let a): return "\(a)"
        case .ipv6(let a): return "\(a)"
        case .name(let n, _): return n
        @unknown default: return ""
        }
    }

    private static let log = Logger(subsystem: "com.datapath.DataPath.Filter", category: "identity")

    /// Identifier plus where it came from ("static", "dynamic", "csops" or "none").
    private static func signingIdentifier(attributes: [CFString: Any], pid: pid_t) -> (String?, String) {
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &code) == errSecSuccess,
              let code else { return (Self.csopsIdentifier(pid), "csops") }
        func identifier(_ c: SecStaticCode) -> String? {
            var info: CFDictionary?
            guard SecCodeCopySigningInformation(c, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
                  let dict = info as? [String: Any] else { return nil }
            return dict[kSecCodeInfoIdentifier as String] as? String
        }
        var staticCode: SecStaticCode?
        if SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode, let id = identifier(staticCode) {
            return (id, "static")
        }
        // Bundle unreadable from the sandbox: a SecCode is also a valid SecStaticCode for the info call.
        if let id = identifier(unsafeBitCast(code, to: SecStaticCode.self)) { return (id, "dynamic") }
        // Kernel's cached signature: no file access at all.
        return (csopsIdentifier(pid), "csops")
    }

    private static let csops: (@convention(c) (pid_t, UInt32, UnsafeMutableRawPointer?, Int) -> Int32)? = {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "csops").map { unsafeBitCast($0, to: (@convention(c) (pid_t, UInt32, UnsafeMutableRawPointer?, Int) -> Int32).self) }
    }()

    /// CS_OPS_IDENTITY (11): 8-byte header (magic, length), then the NUL-terminated signing identifier.
    private static func csopsIdentifier(_ pid: pid_t) -> String? {
        guard let csops, pid > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: 1032)
        guard csops(pid, 11, &buf, buf.count) == 0 else { return nil }
        let s = String(decoding: buf[8...].prefix { $0 != 0 }, as: UTF8.self)
        return s.isEmpty ? nil : s
    }
}
