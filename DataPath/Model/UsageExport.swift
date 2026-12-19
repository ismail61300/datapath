import Foundation

/// Pure helpers behind Settings > Monitoring: the overview card and the CSV export.
enum UsageExport {
    static let header = "date,app_id,app_name,bytes_in,bytes_out,bytes_active"

    /// One row per day and app, oldest first; fields starting with = + - @ tab or CR get a leading single quote; fields with a comma, quote or line break are quoted.
    static func csv(_ log: UsageLog) -> String {
        func field(_ raw: String) -> String {
            // Spreadsheet formula injection: app names come from other apps' bundles.
            let lead = raw.first(where: { $0 != " " })   // " =1+1" is a formula too
            let s = lead.map { "=+-@\t\r".contains($0) } == true ? "'" + raw : raw
            // ; and tab are separators in some locales: quote them so no new cell starts mid-field.
            return s.contains(where: { ",;\t\"\n\r".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        var lines = [header]
        for day in log.days.keys.sorted() {
            for (id, e) in log.days[day]!.sorted(by: { $0.key < $1.key }) {
                lines.append([day, field(id), field(e.name), "\(e.bytesIn)", "\(e.bytesOut)", "\(e.active)"].joined(separator: ","))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// Today / this week / this month totals and the three busiest apps of the week.
struct MonitoringOverview: Equatable {
    struct Totals: Equatable { var inn: UInt64 = 0, out: UInt64 = 0 }
    struct App: Equatable, Identifiable { var id: String; var name: String; var bytes: UInt64 }

    var today = Totals(), week = Totals(), month = Totals()
    var topApps: [App] = []

    static func make(log: UsageLog, now: Date = Date(), calendar: Calendar = .current) -> MonitoringOverview {
        func sum(_ e: [String: UsageEntry]) -> Totals { e.values.reduce(into: Totals()) { $0.inn += $1.bytesIn; $0.out += $1.bytesOut } }
        let week = log.entries(in: .week, containing: now, calendar: calendar)
        var o = MonitoringOverview()
        o.today = sum(log.entries(in: .day, containing: now, calendar: calendar))
        o.week = sum(week)
        o.month = sum(log.entries(in: .month, containing: now, calendar: calendar))
        o.topApps = week.filter { $0.value.total > 0 }
            .map { App(id: $0.key, name: $0.value.name, bytes: $0.value.total) }
            .sorted { ($0.bytes, $1.name) > ($1.bytes, $0.name) }.prefix(3).map { $0 }
        return o
    }
}
