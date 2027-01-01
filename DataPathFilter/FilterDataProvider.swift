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
        var watchAll = false                       // track every flow, so a later block can cut open ones
        var lastRead = Date.distantPast
        var flows = FlowTable<Flow>(limit: 16384, quota: 8192)   // watched open flows -> flow object + identities
        var idCache: [ProcKey: Identity] = [:]     // (pid, pidversion) -> who it is
        var idOrder: [ProcKey] = []
    }
    private struct Flow { let flow: NEFilterFlow; let ids: [String]; var cuts = 0 }
    /// `signing`: what the block rules match (nil = unresolved). `owner`: verified, for the flow quota only.
    private struct Identity { let signing: String?; let owner: String }
    private struct ProcKey: Hashable { let pid: pid_t; let version: UInt32 }
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private var observation: NSKeyValueObservation?
    private var timer: DispatchSourceTimer?
    /// Bytes the kernel passes after the first look, without asking again: inspecting every chunk cut bulk
    /// downloads from ~40 to ~6 MB/s. Finite on purpose: NEFilterFlowBytesMax could detach the flow from the
    /// filter, and then `update(_:using:for:)` could no longer drop it.
    private static let passAll = 1 << 50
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
        let changed = state.withLock {
            let c = $0.blocked != b || $0.blockAll != ba
            $0.blocked = b; $0.watched = w; $0.blockAll = ba; $0.watchAll = wa; $0.lastRead = Date()
            return c
        }
        if changed { cutOpenFlows() }
    }

    /// Drops the open flows that the current config blocks. They get no data callbacks, so this is what ends them.
    /// A cut flow stays tracked until its flowClosed report (or 3 tries), and the timer repeats the drop: a pass
    /// verdict from `firstData` that lands after the first drop is corrected on the next tick.
    private func cutOpenFlows() {
        let hit: [NEFilterFlow] = state.withLockUnchecked { s in
            guard s.blockAll || !s.blocked.isEmpty else { return [] }
            let blocked = s.blocked, all = s.blockAll
            let gone = s.flows.filter { f in all || f.ids.contains { isBlocked(identifier: $0, blocked: blocked) } }
            for (id, f) in gone {
                if f.cuts >= 2 { s.flows.remove(id) } else { s.flows.update(id) { $0.cuts += 1 } }
            }
            return gone.map(\.value.flow)
        }
        drop(hit)
    }

    private func drop(_ flows: [NEFilterFlow]) {
        for case let f as NEFilterSocketFlow in flows { update(f, using: .drop(), for: .any) }
        if !flows.isEmpty { Self.log.info("cut \(flows.count, privacy: .public) open flows") }
    }

    /// Fallback for a KVO that never fires: every decision re-reads the live
    /// `filterConfiguration` (the framework updates it in place), at most once a second. `timer` does the same
    /// when no new flow comes in, so open flows are still cut.
    private func current() -> (blocked: Set<String>, watched: Set<String>, blockAll: Bool, watchAll: Bool) {
        if state.withLock({ Date().timeIntervalSince($0.lastRead) > 1 }) { reload() }
        return state.withLock { ($0.blocked, $0.watched, $0.blockAll, $0.watchAll) }
    }

    override func startFilter(completionHandler: @escaping (Error?) -> Void) {
        reload()
        observation = observe(\.filterConfiguration, options: [.new]) { [weak self] _, _ in self?.reload() }
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(200))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            _ = current()
            cutOpenFlows()
            Self.log.debug("tracking \(self.state.withLock { $0.flows.count }, privacy: .public) flows")
        }
        t.resume()
        timer = t
        let rule = NENetworkRule(remoteNetworkEndpoint: nil, remotePrefix: 0, localNetworkEndpoint: nil, localPrefix: 0,
                                 protocol: .any, direction: .outbound)
        let settings = NEFilterSettings(rules: [NEFilterRule(networkRule: rule, action: .filterData)], defaultAction: .allow)
        apply(settings) { completionHandler($0) }
    }

    override func stopFilter(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        observation = nil
        timer?.cancel()
        timer = nil
        completionHandler()
    }

    override func handleNewFlow(_ flow: NEFilterFlow) -> NEFilterNewFlowVerdict {
        let (blocked, watched, blockAll, watchAll) = current()
        if blocked.isEmpty && watched.isEmpty && !blockAll && !watchAll { return .allow() }
        if case .hostPort(let host, _)? = (flow as? NEFilterSocketFlow)?.remoteFlowEndpoint,
           isLocalHost(Self.hostString(host)) { return .allow() }
        if blockAll { return .drop() }
        let (ids, owner) = identities(of: flow)
        if ids.contains(where: { isBlocked(identifier: $0, blocked: blocked) }) { return .drop() }
        guard watchAll || ids.contains(where: { isBlocked(identifier: $0, blocked: watched) }) else { return .allow() }
        track(flow, ids, owner: owner)
        let verdict = NEFilterNewFlowVerdict.filterDataVerdict(withFilterInbound: true, peekInboundBytes: 1,
                                                               filterOutbound: true, peekOutboundBytes: 1)
        verdict.shouldReport = true   // flowClosed report -> untrack
        return verdict
    }

    override func handleInboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data) -> NEFilterDataVerdict {
        firstData(flow)
    }

    override func handleOutboundData(from flow: NEFilterFlow, readBytesStartOffset offset: Int, readBytes: Data) -> NEFilterDataVerdict {
        firstData(flow)
    }

    override func handleInboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict { .allow() }
    override func handleOutboundDataComplete(for flow: NEFilterFlow) -> NEFilterDataVerdict { .allow() }

    override func handle(_ report: NEFilterReport) {
        guard report.event == .flowClosed, let id = report.flow?.identifier else { return }
        state.withLock { $0.flows.remove(id) }
    }

    private func track(_ flow: NEFilterFlow, _ ids: [String], owner: String) {
        // An untracked open flow could never be blocked again, so what the table gives up is closed.
        drop(state.withLockUnchecked { $0.flows.insert(Flow(flow: flow, ids: ids), id: flow.identifier, owner: owner).map(\.flow) })
    }

    /// First bytes of a direction: check once more (the config may have changed since the flow started), then
    /// let the kernel pass the rest. `cutOpenFlows` ends the flow if it is blocked later.
    private func firstData(_ flow: NEFilterFlow) -> NEFilterDataVerdict {
        _ = current()
        if state.withLock({ $0.flows[flow.identifier] == nil }) {
            let (ids, owner) = identities(of: flow)
            track(flow, ids, owner: owner)
        }
        let pass = state.withLock { s in   // decided on the live config, not on a copy
            guard !s.blockAll, let f = s.flows[flow.identifier], f.cuts == 0 else { return false }
            return !f.ids.contains { isBlocked(identifier: $0, blocked: s.blocked) }
        }
        return pass ? NEFilterDataVerdict(passBytes: Self.passAll, peekBytes: Self.passAll) : .drop()
    }

    // MARK: identity

    /// Signing identifiers of the socket owner, the originating app and the responsible process; plus the owner
    /// its flows count against: the responsible process of the originating app, else that app itself.
    private func identities(of flow: NEFilterFlow) -> (ids: [String], owner: String) {
        var ids: [String] = []
        var owner: String?
        var tokens: [Data] = []
        if let t = flow.sourceAppAuditToken { tokens.append(t) }
        if #available(macOS 13.0, *), let t = flow.sourceProcessAuditToken, !tokens.contains(t) { tokens.append(t) }
        for t in tokens {
            guard let k = Self.key(token: t) else { continue }
            let own = cachedIdentity(k, attributes: [kSecGuestAttributeAudit: t], pid: k.pid)
            let responsible = responsibleIdentity(pid: k.pid)
            ids += [own.signing, responsible?.signing].compactMap { $0 }
            if owner == nil { owner = (responsible ?? own).owner }
        }
        return (Array(Set(ids)), owner ?? Self.unverified)
    }

    /// Responsible process is looked up by pid only; the cache key uses the pidversion read from its own
    /// audit-less guest lookup, so a reused pid is not confused (version = process start time stand-in, 0 if unknown).
    private func responsibleIdentity(pid: pid_t) -> Identity? {
        guard let fn = Self.responsiblePid else { return nil }
        let r = fn(pid)
        guard r > 0, r != pid else { return nil }
        return cachedIdentity(ProcKey(pid: r, version: Self.pidVersion(r)), attributes: [kSecGuestAttributePid: r], pid: r)
    }

    /// Cache hit (unresolved included) skips every Sec* call. Oldest entry is evicted past the limit.
    private func cachedIdentity(_ k: ProcKey, attributes: [CFString: Any], pid: pid_t) -> Identity {
        if let hit = state.withLock({ $0.idCache[k] }) { return hit }
        let (id, source) = Self.signingIdentifier(attributes: attributes, pid: pid)
        let who = Identity(signing: id, owner: Self.verifiedOwner(attributes: attributes, signing: id))
        Self.log.info("pid \(pid, privacy: .public) signing=\(id ?? "nil", privacy: .public) via \(source, privacy: .public) owner=\(who.owner, privacy: .public)")
        state.withLock {
            if $0.idCache.updateValue(who, forKey: k) == nil { $0.idOrder.append(k) }
            while $0.idCache.count > Self.idCacheLimit { $0.idCache.removeValue(forKey: $0.idOrder.removeFirst()) }
        }
        return who
    }

    /// Everything without a verified Apple-issued signature shares this one owner: ad-hoc identities are free to
    /// make, so counting them apart would let one program pose as many.
    private static let unverified = "unverified"
    private static let appleCode = requirement("anchor apple")
    private static let teamCode = requirement("anchor apple generic")
    private static func requirement(_ text: String) -> SecRequirement? {
        var r: SecRequirement?
        return SecRequirementCreateWithString(text as CFString, [], &r) == errSecSuccess ? r : nil
    }

    /// "apple:<id>", "team:<team id>" (all apps and helpers of one developer) or `unverified`.
    private static func verifiedOwner(attributes: [CFString: Any], signing: String?) -> String {
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &code) == errSecSuccess, let code else { return unverified }
        // No network: a revocation lookup from inside the filter would wait for the filter itself.
        let flags = SecCSFlags.noNetworkAccess
        if let appleCode, let signing, SecCodeCheckValidity(code, flags, appleCode) == errSecSuccess { return "apple:" + signing }
        var info: CFDictionary?
        guard let teamCode, SecCodeCheckValidity(code, flags, teamCode) == errSecSuccess,
              SecCodeCopySigningInformation(unsafeBitCast(code, to: SecStaticCode.self), SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String else { return unverified }
        return "team:" + team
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
