import Foundation

/// One `nettop -P -x -J bytes_in,bytes_out` row: `name.pid,bytes_in,bytes_out,`.
/// Byte counts are cumulative since the process started.
struct NettopSample: Equatable {
    var name: String
    var pid: Int32
    var bytesIn: UInt64
    var bytesOut: UInt64
}

enum NettopParser {
    /// nil for the header (`,bytes_in,bytes_out,`) and anything malformed.
    /// Names may contain spaces and dots ("Spark Desktop H.1003"); the pid is after the last dot.
    static func parse(line: String) -> NettopSample? {
        var fields = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        if fields.last == "" { fields.removeLast() }
        guard fields.count >= 3, let out = UInt64(fields[fields.count - 1]),
              let inn = UInt64(fields[fields.count - 2]) else { return nil }
        let label = fields[0..<(fields.count - 2)].joined(separator: ",")
        guard let dot = label.lastIndex(of: "."), let pid = Int32(label[label.index(after: dot)...]) else { return nil }
        return NettopSample(name: String(label[..<dot]), pid: pid, bytesIn: inn, bytesOut: out)
    }

    /// A sample batch starts at each header line.
    static func isHeader(_ line: String) -> Bool { line.hasPrefix(",bytes_in") }
}

/// Turns cumulative counters into deltas. Only the first batch (history from before the app started) is
/// baseline; after that a pid first seen is a new process, so its whole count is traffic. A counter that went
/// down (restarted process, reused pid) also counts its whole new value. Pids missing from a batch are forgotten.
// shortcut: a process that starts and ends between two 1 s samples is still never seen; narrows with -s 1, no lower interval worth the CPU.
struct DeltaTracker {
    private var last: [Int32: (inn: UInt64, out: UInt64)] = [:]
    private var seen = Set<Int32>()
    private(set) var primed = false

    mutating func delta(for s: NettopSample) -> (inn: UInt64, out: UInt64) {
        seen.insert(s.pid)
        let prev = last[s.pid]
        last[s.pid] = (s.bytesIn, s.bytesOut)
        guard let prev else { return primed ? (s.bytesIn, s.bytesOut) : (0, 0) }
        return (s.bytesIn >= prev.inn ? s.bytesIn - prev.inn : s.bytesIn,
                s.bytesOut >= prev.out ? s.bytesOut - prev.out : s.bytesOut)
    }

    /// Ends a batch; returns the pids that were not in it (gone), already dropped from the tracker.
    @discardableResult
    mutating func endBatch() -> [Int32] {
        primed = true
        let gone = last.keys.filter { !seen.contains($0) }
        for pid in gone { last[pid] = nil }
        seen = []
        return gone
    }
}
