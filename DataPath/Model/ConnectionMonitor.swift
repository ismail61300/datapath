import Foundation
import Observation

struct HostUsage: Equatable, Identifiable {
    var host: String          // reverse-DNS name if known, else the IP
    var ip: String
    var port: Int
    var bytesIn: UInt64
    var bytesOut: UInt64
    var lastSeen: Date
    var id: String { ip }
}

struct AppHosts: Equatable, Identifiable {
    var id: String
    var name: String
    var hosts: [HostUsage]
    /// Groups only: names of the processes behind the entry (the entry's own name is localized for display).
    var processes: [String] = []
    var total: UInt64 { hosts.reduce(0) { $0 + $1.bytesIn + $1.bytesOut } }
}

/// Per-connection deltas from cumulative counters. The first batch (headers seen == 1) is baseline only;
/// afterwards a connection first seen counts in full, a counter that dropped counts its new value.
/// A connection missing from a whole batch is forgotten. Keys: "pid proto local<->remote".
struct ConnectionTracker {
    private var last: [String: (inn: UInt64, out: UInt64)] = [:]
    private var seen = Set<String>()
    private var batches = 0

    mutating func delta(key: String, inn: UInt64, out: UInt64) -> (inn: UInt64, out: UInt64) {
        seen.insert(key)
        let prev = last[key]
        last[key] = (inn, out)
        guard let prev else { return batches > 1 ? (inn, out) : (0, 0) }
        return (inn >= prev.inn ? inn - prev.inn : inn, out >= prev.out ? out - prev.out : out)
    }

    /// Call at each header line, before its rows.
    mutating func beginBatch() {
        if batches > 0 { for k in last.keys where !seen.contains(k) { last[k] = nil } }
        seen = []
        batches += 1
    }
}

/// Runs `nettop` with connection rows (no `-P`) while the Domains window is open and sums bytes per app and remote host.
/// One continuous nettop (-s 2) costs ~1% CPU; spawning one per sample would cost more.
/// Same process setup as `UsageMonitor`: pty via `script`, open stdin, `sh` watchdog.
@MainActor @Observable
final class ConnectionMonitor {
    private(set) var apps: [AppHosts] = []

    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var pipe: Pipe?
    @ObservationIgnored private var stdin: Pipe?
    @ObservationIgnored private var stopped = true
    @ObservationIgnored private var pump = ConnPump()
    @ObservationIgnored private let queue = DispatchQueue(label: "com.datapath.connections")
    /// At most 4 reverse lookups at once; the rest wait here, never on the main thread.
    @ObservationIgnored private let dns: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.datapath.rdns"
        q.maxConcurrentOperationCount = 4
        q.qualityOfService = .utility
        return q
    }()
    private static let maxHostsPerApp = 200   // shortcut: drops the least-used host past 200, raise if one app legitimately talks to more
    private static let maxNames = 2000        // shortcut: cache is cleared whole at 2000 entries, use an LRU if re-lookups show up
    /// ip -> name; "" = lookup failed (cached too).
    @ObservationIgnored private var names: [String: String] = [:]
    @ObservationIgnored private var resolving = Set<String>()

    func start() {
        guard stopped else { return }
        stopped = false
        launch()
    }

    func stop() {
        stopped = true
        process?.terminate()
        process = nil
        closePipe()
        queue.sync { pump = ConnPump() }
        apps = []
    }

    private func launch() {
        closePipe()
        let queue = queue
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", Self.script(parent: getpid()), "datapath-conns"]
        let out = Pipe(), input = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.standardInput = input   // open and silent: nettop spins at ~130% CPU on EOF stdin
        pipe = out
        stdin = input
        let pump = pump
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            if data.isEmpty { h.readabilityHandler = nil }
            queue.async {
                let updates = pump.receive(data)
                guard !updates.isEmpty else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.apply(updates) } }
            }
        }
        p.terminationHandler = { [weak self, weak p] _ in
            Task { @MainActor in
                guard let self, !self.stopped, self.process === p else { return }
                self.closePipe()
                try? await Task.sleep(for: .seconds(5))
                if !self.stopped, self.process === p { self.launch() }
            }
        }
        do { try p.run(); process = p } catch { closePipe() }
    }

    func apply(_ updates: [ConnUpdate]) {
        let now = Date()
        var byId = Dictionary(uniqueKeysWithValues: apps.map { ($0.id, $0) })
        for u in updates {
            var app = byId[u.appID] ?? AppHosts(id: u.appID, name: u.appName, hosts: [])
            if ProcessGroup.of(id: u.appID) != nil, !app.processes.contains(u.appName), app.processes.count < 20 {
                app.processes.append(u.appName)
            }
            if let i = app.hosts.firstIndex(where: { $0.ip == u.ip }) {
                app.hosts[i].bytesIn += u.bytesIn
                app.hosts[i].bytesOut += u.bytesOut
                app.hosts[i].port = u.port
                app.hosts[i].lastSeen = now
            } else {
                app.hosts.append(HostUsage(host: names[u.ip].flatMap { $0.isEmpty ? nil : $0 } ?? u.ip, ip: u.ip, port: u.port,
                                           bytesIn: u.bytesIn, bytesOut: u.bytesOut, lastSeen: now))
                resolve(u.ip)
                if app.hosts.count > Self.maxHostsPerApp,
                   let drop = app.hosts.indices.filter({ app.hosts[$0].ip != u.ip })
                       .min(by: { app.hosts[$0].bytesIn + app.hosts[$0].bytesOut < app.hosts[$1].bytesIn + app.hosts[$1].bytesOut }) {
                    app.hosts.remove(at: drop)
                }
            }
            byId[u.appID] = app
        }
        publish(byId)
    }

    private func publish(_ byId: [String: AppHosts]) {
        apps = byId.values.map { var a = $0; a.hosts.sort { $0.bytesIn + $0.bytesOut > $1.bytesIn + $1.bytesOut }; return a }
            .sorted { $0.total > $1.total }
    }

    /// Reverse DNS off the main thread; a miss is cached as "" so it is not retried.
    private func resolve(_ ip: String) {
        guard names[ip] == nil, resolving.insert(ip).inserted else { return }
        dns.addOperation { [weak self] in
            let name = Self.reverseLookup(ip) ?? ""
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.resolving.remove(ip)
                    if self.names.count >= Self.maxNames { self.names.removeAll() }
                    self.names[ip] = name
                    guard !name.isEmpty else { return }
                    var byId = Dictionary(uniqueKeysWithValues: self.apps.map { ($0.id, $0) })
                    for (id, var app) in byId {
                        for i in app.hosts.indices where app.hosts[i].ip == ip { app.hosts[i].host = name }
                        byId[id] = app
                    }
                    self.publish(byId)
                }
            }
        }
    }

    nonisolated static func reverseLookup(_ ip: String) -> String? {
        var hints = addrinfo(ai_flags: AI_NUMERICHOST, ai_family: AF_UNSPEC, ai_socktype: 0, ai_protocol: 0,
                             ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(ip, nil, &hints, &res) == 0, let ai = res else { return nil }
        defer { freeaddrinfo(res) }
        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(ai.pointee.ai_addr, ai.pointee.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NAMEREQD) == 0
        else { return nil }
        return String(cString: buf)
    }

    private static func script(parent: pid_t) -> String {
        """
        /usr/bin/script -q /dev/null /usr/bin/nettop -L 0 -s 2 -x -n -J bytes_in,bytes_out <&0 & NP=$!
        trap 'kill $NP 2>/dev/null; exit 0' TERM INT
        while kill -0 \(parent) 2>/dev/null && kill -0 $NP 2>/dev/null; do sleep 1 & wait $!; done
        kill $NP 2>/dev/null
        """
    }

    private func closePipe() {
        pipe?.fileHandleForReading.readabilityHandler = nil
        try? pipe?.fileHandleForReading.close()
        pipe = nil
        try? stdin?.fileHandleForWriting.close()
        stdin = nil
    }

    /// Test hook: feeds lines synchronously and returns the updates they produced.
    func handle(lines: [String]) -> [ConnUpdate] { pump.handle(lines: lines) }
}

struct ConnUpdate: Equatable {
    var appID: String
    var appName: String
    var ip: String
    var port: Int
    var bytesIn: UInt64
    var bytesOut: UInt64
}

/// Parser state; touched only from the monitor's serial queue (or synchronously by tests).
final class ConnPump: @unchecked Sendable {
    private var buffer = Data()
    private var tracker = ConnectionTracker()
    private let resolver = IdentityResolver()
    private var current: AppIdentity?
    private var currentPid: Int32 = 0
    private var pids = Set<Int32>(), prevPids = Set<Int32>()

    func receive(_ data: Data) -> [ConnUpdate] {
        buffer.append(data)
        var lines: [String] = []
        while let nl = buffer.firstIndex(of: 0x0A) {
            lines.append(String(decoding: buffer[buffer.startIndex..<nl], as: UTF8.self))
            buffer.removeSubrange(buffer.startIndex...nl)
        }
        return handle(lines: lines)
    }

    func handle(lines: [String]) -> [ConnUpdate] {
        var out: [ConnUpdate] = []
        for line in lines {
            switch ConnectionParser.parse(line: line) {
            case .header:
                tracker.beginBatch()
                resolver.forget(Array(prevPids.subtracting(pids)))
                prevPids = pids
                pids = []
                current = nil
            case .process(let s):
                currentPid = s.pid
                pids.insert(s.pid)
                current = resolver.resolve(pid: s.pid, name: s.name)
            case .connection(let c):
                guard let who = current else { continue }
                let d = tracker.delta(key: "\(currentPid) \(c.key)", inn: c.bytesIn, out: c.bytesOut)
                guard d.inn > 0 || d.out > 0 else { continue }
                out.append(ConnUpdate(appID: who.id, appName: who.name, ip: c.remoteIP, port: c.remotePort,
                                      bytesIn: d.inn, bytesOut: d.out))
            case nil:
                // A skipped (local/wildcard) connection row keeps `current`; only an unparsable row ends it.
                break
            }
        }
        return out
    }
}
