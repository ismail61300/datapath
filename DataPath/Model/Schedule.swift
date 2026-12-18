import Foundation

struct ScheduleEntry: Codable, Identifiable, Equatable {
    enum Action: String, Codable { case on, off }
    var id = UUID()
    var enabled = true
    /// Calendar weekday: 1 = Sunday … 7 = Saturday. The day an entry starts on.
    var weekdays: Set<Int> = []
    /// Minutes since midnight. `end <= start` runs past midnight into the next day.
    var start: Int
    var end: Int
    var action: Action = .on
    var profileID: UUID?
}

enum Schedule {
    static let key = "schedule"

    static func load() -> [ScheduleEntry] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([ScheduleEntry].self, from: $0) } ?? []
    }

    static func save(_ entries: [ScheduleEntry]) { UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: key) }

    /// First enabled entry that covers `date`.
    static func activeEntry(entries: [ScheduleEntry], at date: Date, calendar: Calendar = .current) -> ScheduleEntry? {
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let day = c.weekday!, minute = c.hour! * 60 + c.minute!
        let yesterday = day == 1 ? 7 : day - 1
        return entries.first { e in
            guard e.enabled else { return false }
            if e.start < e.end { return e.weekdays.contains(day) && minute >= e.start && minute < e.end }
            return (e.weekdays.contains(day) && minute >= e.start) || (e.weekdays.contains(yesterday) && minute < e.end)
        }
    }
}
