import Foundation

/// Runs `nettop` and reports per-app byte deltas, one batch per sample (every 1 s).
/// `nettop -P -L 0 -s 1 -x -J bytes_in,bytes_out` streams cumulative per-process totals; each sample starts
/// with a `,bytes_in,bytes_out,` header line.
/// nettop needs an open stdin (`<&0` keeps the pipe; plain `&` would give it /dev/null and it spins).
/// nettop runs inside `script` (a pty) so it line-buffers its output instead of block-buffering a pipe (~20 s bursts); the pty also keeps its stdin open.
/// nettop runs under a small `sh` watchdog that kills it when the app dies (even by `kill -9`) or the shell is terminated.
@MainActor
final class UsageMonitor {
    typealias Batch = [(id: String, name: String, bytesIn: UInt64, bytesOut: UInt64)]
    var onBatch: ((Batch) -> Void)?

    private var process: Process?
    private var pipe: Pipe?
    private var stdin: Pipe?
    private let pump = Pump()
    private let queue = DispatchQueue(label: "com.datapath.nettop")
    private var stopped = false

    func start() {
        stopped = false
        closePipe()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", Self.script(parent: getpid()), "datapath-nettop"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        // nettop busy-loops (~130% CPU) when its stdin is at EOF (/dev/null, which `sh` gives background jobs).
        // Hand it an open pipe that never gets data; if the app dies it closes and the watchdog ends nettop.
        let input = Pipe()
        p.standardInput = input
        stdin = input
        self.pipe = pipe
        // Chunks are split into lines on a serial queue; finished batches reach the main actor in order.
        let pump = pump, queue = queue
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            if data.isEmpty { h.readabilityHandler = nil }  // EOF: nettop is gone, stop polling
            queue.async {
                let batches = pump.receive(data)
                guard !batches.isEmpty else { return }
                DispatchQueue.main.async { MainActor.assumeIsolated { batches.forEach { self?.onBatch?($0) } } }
            }
        }
        p.terminationHandler = { [weak self, weak p] _ in
            Task { @MainActor in
                guard let self, !self.stopped, self.process === p else { return }
                self.reset()
                try? await Task.sleep(for: .seconds(5))
                if !self.stopped, self.process === p { self.start() }
            }
        }
        do { try p.run(); process = p } catch { reset() }
    }

    func stop() {
        stopped = true
        process?.terminate()
        process = nil
        closePipe()
        queue.sync { pump.flush() }.forEach { onBatch?($0) }
    }

    /// nettop in the background, polled parent: ends when the app is gone, nettop died, or sh gets SIGTERM.
    private static func script(parent: pid_t) -> String {
        """
        /usr/bin/script -q /dev/null /usr/bin/nettop -P -L 0 -s 1 -x -J bytes_in,bytes_out <&0 & NP=$!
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

    private func reset() {
        closePipe()
        queue.sync { pump.reset() }
    }

    /// Test hook: feeds lines synchronously and returns the batches they completed.
    func handle(lines: [String]) -> [Batch] { pump.handle(lines: lines) }
}

/// Parser state; touched only from `UsageMonitor.queue` (or synchronously by tests).
private final class Pump: @unchecked Sendable {
    private var buffer = Data()
    private var tracker = DeltaTracker()
    private var headers = 0
    private var pending: [String: (name: String, inn: UInt64, out: UInt64)] = [:]
    private let resolver = IdentityResolver()

    func reset() {
        buffer = Data()
        tracker = DeltaTracker()
        headers = 0
        pending = [:]
    }

    func receive(_ data: Data) -> [UsageMonitor.Batch] {
        buffer.append(data)
        var lines: [String] = []
        while let nl = buffer.firstIndex(of: 0x0A) {
            lines.append(String(decoding: buffer[buffer.startIndex..<nl], as: UTF8.self))
            buffer.removeSubrange(buffer.startIndex...nl)
        }
        return handle(lines: lines) + flush()  // don't hold a sample until the next header arrives (+1 s)
    }

    func handle(lines: [String]) -> [UsageMonitor.Batch] {
        var out: [UsageMonitor.Batch] = []
        for raw in lines {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw  // pty ends lines with \r\n
            if NettopParser.isHeader(line) {
                if headers > 0 { resolver.forget(tracker.endBatch()) }
                headers += 1
                out += flush()
            } else if let s = NettopParser.parse(line: line) {
                let d = tracker.delta(for: s)
                guard d.inn > 0 || d.out > 0 else { continue }
                let who = resolver.resolve(pid: s.pid, name: s.name)
                // A group keeps one pending entry per process so the log can list them as children.
                let key = ProcessGroup.of(id: who.id) == nil ? who.id : who.id + "\u{0}" + who.name
                var e = pending[key] ?? (who.name, 0, 0)
                e.inn += d.inn
                e.out += d.out
                pending[key] = e
            }
        }
        return out
    }

    func flush() -> [UsageMonitor.Batch] {
        guard !pending.isEmpty else { return [] }
        defer { pending = [:] }
        return [pending.map { (String($0.key.split(separator: "\u{0}").first ?? ""), $0.value.name, $0.value.inn, $0.value.out) }]
    }
}
