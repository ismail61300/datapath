import Foundation

enum Period: String, Codable, CaseIterable, Identifiable {
    case day, week, month
    var id: String { rawValue }

    /// First and last day of the period containing `date` (week starts on the calendar's first weekday).
    func range(containing date: Date, calendar: Calendar = .current) -> (from: Date, to: Date) {
        let comp: Calendar.Component = switch self { case .day: .day; case .week: .weekOfYear; case .month: .month }
        let i = calendar.dateInterval(of: comp, for: date)!
        return (i.start, i.end.addingTimeInterval(-1))
    }

    /// Stable id of the period instance ("2026-05-04" = its first day), used to send each alert once per period.
    func key(containing date: Date, calendar: Calendar = .current) -> String {
        UsageLog.dayKey(range(containing: date, calendar: calendar).from, calendar: calendar)
    }
}

struct NetworkLimit: Codable, Identifiable, Equatable {
    var id = UUID()
    var enabled = true
    /// "active" (all traffic while DataPath is active), "hotspot" or "ssid:<name>" (all traffic on that network).
    var scope: String
    var period: Period = .month
    var mb: Int
    var warnPercent = 80

    static let activeScope = "active"
    var bytes: UInt64 { UInt64(max(mb, 0)) * 1_000_000 }
}

enum Limits {
    static let key = "networkLimits"

    static func load() -> [NetworkLimit] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([NetworkLimit].self, from: $0) } ?? []
    }

    static func save(_ limits: [NetworkLimit]) { UserDefaults.standard.set(try? JSONEncoder().encode(limits), forKey: key) }

    static func used(_ l: NetworkLimit, log: UsageLog, now: Date = Date(), calendar: Calendar = .current) -> UInt64 {
        l.scope == NetworkLimit.activeScope
            ? log.entries(in: l.period, containing: now, calendar: calendar).values.reduce(0) { $0 + $1.active }
            : log.networkTotal(l.scope, in: l.period, containing: now, calendar: calendar)
    }

    static func isFull(_ l: NetworkLimit, used: UInt64) -> Bool { l.enabled && l.mb > 0 && used >= l.bytes }

    /// Does the limit apply to the network we are on right now?
    static func matches(scope: String, ssid: String?, expensive: Bool) -> Bool {
        scope == NetworkLimit.activeScope || NetKey.keys(ssid: ssid, expensive: expensive).contains(scope)
    }

    /// Block everything: DataPath is active and some full limit applies to the current network.
    static func blockAll(limits: [NetworkLimit], log: UsageLog, active: Bool, ssid: String?, expensive: Bool,
                         now: Date = Date(), calendar: Calendar = .current, usage: ((NetworkLimit) -> UInt64)? = nil) -> Bool {
        active && limits.contains {
            matches(scope: $0.scope, ssid: ssid, expensive: expensive)
                && isFull($0, used: usage?($0) ?? used($0, log: log, now: now, calendar: calendar))
        }
    }
}
