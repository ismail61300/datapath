import Foundation

struct UsageEntry: Codable, Equatable {
    var name: String
    var bytesIn: UInt64 = 0
    var bytesOut: UInt64 = 0
    /// Bytes (in + out) counted while DataPath was active; quotas compare against this. Missing in old files = 0.
    var active: UInt64 = 0
    /// Groups only: process name -> bytes (in + out) it contributed. Missing in old files = empty.
    var children: [String: UInt64] = [:]
    var total: UInt64 { bytesIn + bytesOut }
}

extension UsageEntry {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        bytesIn = try c.decodeIfPresent(UInt64.self, forKey: .bytesIn) ?? 0
        bytesOut = try c.decodeIfPresent(UInt64.self, forKey: .bytesOut) ?? 0
        active = try c.decodeIfPresent(UInt64.self, forKey: .active) ?? 0
        children = try c.decodeIfPresent([String: UInt64].self, forKey: .children) ?? [:]
    }
}

/// Daily per-app byte counts: day ("yyyy-MM-dd") -> app id -> entry.
struct UsageLog: Codable, Equatable {
    var days: [String: [String: UsageEntry]] = [:]
    /// day -> network key ("hotspot" / "ssid:<name>") -> bytes (in + out, all apps). Missing in old files = empty.
    var networks: [String: [String: UInt64]] = [:]

    init(days: [String: [String: UsageEntry]] = [:], networks: [String: [String: UInt64]] = [:]) {
        self.days = days
        self.networks = networks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        days = try c.decodeIfPresent([String: [String: UsageEntry]].self, forKey: .days) ?? [:]
        networks = try c.decodeIfPresent([String: [String: UInt64]].self, forKey: .networks) ?? [:]
    }

    static func dayKey(_ date: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    mutating func add(id: String, name: String, bytesIn: UInt64, bytesOut: UInt64, active: Bool = false, on day: String = dayKey()) {
        var e = days[day]?[id] ?? UsageEntry(name: name)
        if let g = ProcessGroup.of(id: id) {  // `name` is the process; the entry keeps the group's name
            e.name = g.englishName
            e.children[name, default: 0] += bytesIn + bytesOut
        } else {
            e.name = name
        }
        e.bytesIn += bytesIn
        e.bytesOut += bytesOut
        if active { e.active += bytesIn + bytesOut }
        days[day, default: [:]][id] = e
    }

    mutating func addNetwork(keys: [String], bytes: UInt64, on day: String = dayKey()) {
        for k in keys { networks[day, default: [:]][k, default: 0] += bytes }
    }

    /// Per-app totals over the days from `from` to `to` (inclusive).
    func entries(from: Date, to: Date, calendar: Calendar = .current) -> [String: UsageEntry] {
        let a = Self.dayKey(from, calendar: calendar), b = Self.dayKey(to, calendar: calendar)
        var out: [String: UsageEntry] = [:]
        for (d, apps) in days where d >= a && d <= b {
            for (id, e) in apps {
                var m = out[id] ?? UsageEntry(name: e.name)
                m.bytesIn += e.bytesIn
                m.bytesOut += e.bytesOut
                m.active += e.active
                m.children.merge(e.children, uniquingKeysWith: +)
                out[id] = m
            }
        }
        return out
    }

    /// Day, week or month totals per app for the period containing `date`.
    func entries(in period: Period, containing date: Date = Date(), calendar: Calendar = .current) -> [String: UsageEntry] {
        let r = period.range(containing: date, calendar: calendar)
        return entries(from: r.from, to: r.to, calendar: calendar)
    }

    /// Bytes on one network key over the period containing `date`.
    func networkTotal(_ key: String, in period: Period, containing date: Date = Date(), calendar: Calendar = .current) -> UInt64 {
        let r = period.range(containing: date, calendar: calendar)
        let a = Self.dayKey(r.from, calendar: calendar), b = Self.dayKey(r.to, calendar: calendar)
        return networks.reduce(0) { $1.key >= a && $1.key <= b ? $0 + ($1.value[key] ?? 0) : $0 }
    }

    func today(on day: String = dayKey()) -> [String: UsageEntry] { days[day] ?? [:] }

    /// Sum of the month `day` falls in (prefix "yyyy-MM").
    func month(of day: String = dayKey()) -> [String: UsageEntry] {
        var out: [String: UsageEntry] = [:]
        for (d, apps) in days where d.hasPrefix(day.prefix(7)) {
            for (id, e) in apps {
                var m = out[id] ?? UsageEntry(name: e.name)
                m.bytesIn += e.bytesIn
                m.bytesOut += e.bytesOut
                m.active += e.active
                m.children.merge(e.children, uniquingKeysWith: +)
                out[id] = m
            }
        }
        return out
    }

    mutating func prune(keeping n: Int = 62) {
        for d in days.keys.sorted().dropLast(n) { days[d] = nil }
        for d in networks.keys.sorted().dropLast(n) { networks[d] = nil }
    }
}

/// ~/Library/Application Support/DataPath/usage.json. Atomic writes under flock; a corrupt file is moved aside.
/// `save` writes on a background serial queue; `saveSync` waits for it (quit).
struct UsageStore {
    private static let queue = DispatchQueue(label: "com.datapath.usage-store")

    var url: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "DataPath/usage.json")

    func load() -> UsageLog {
        guard let data = try? Data(contentsOf: url) else { return UsageLog() }
        if let log = try? JSONDecoder().decode(UsageLog.self, from: data) {
            return log
        }
        let stamp = String(Int(Date().timeIntervalSince1970))
        try? FileManager.default.moveItem(at: url, to: url.appendingPathExtension("corrupt-\(stamp)"))
        return UsageLog()
    }

    func save(_ log: UsageLog) { let url = url; Self.queue.async { Self.write(log, to: url) } }

    func saveSync(_ log: UsageLog) { let url = url; Self.queue.sync { Self.write(log, to: url) } }

    private static func write(_ log: UsageLog, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Exclusive flock on a sidecar file (the atomic write replaces usage.json itself) so two processes never write at once.
        let fd = open(url.appendingPathExtension("lock").path, O_CREAT | O_RDWR, 0o644)
        if fd >= 0 { flock(fd, LOCK_EX) }
        defer { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
        if let data = try? JSONEncoder().encode(log) { try? data.write(to: url, options: .atomic) }
    }
}
