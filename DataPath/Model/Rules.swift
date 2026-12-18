import Foundation

struct AppRule: Codable, Equatable {
    var allowed = true
    /// Daily quota in MB while DataPath is active; nil = none.
    var quotaMB: Int?
}

enum ActivationMode: String, CaseIterable, Identifiable {
    static let defaultsKey = "mode"
    case auto, marked, always, off
    var id: String { rawValue }
    static var current: ActivationMode {
        ActivationMode(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .auto
    }
}

enum ActiveReason: Equatable {
    case hotspot, network(String), manual, scheduled
}

enum Rules {
    /// Legacy single rule set; only read once to seed the default profile (see `Profiles.load`).
    static let defaultsKey = "rules"
    static let networksKey = "markedNetworks"

    static var markedNetworks: [String] {
        get { UserDefaults.standard.stringArray(forKey: networksKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: networksKey) }
    }

    /// When DataPath is on, and why. Without Location permission `ssid` is nil: hotspot and manual still work.
    /// An active schedule entry wins over the mode: `.on` activates, `.off` deactivates.
    static func activation(mode: ActivationMode, expensive: Bool, ssid: String?, marked: [String],
                           schedule: ScheduleEntry? = nil) -> ActiveReason? {
        if let schedule { return schedule.action == .on ? .scheduled : nil }
        switch mode {
        case .off: return nil
        case .always: return .manual
        case .auto, .marked:
            if let ssid, marked.contains(ssid) { return .network(ssid) }
            return mode == .auto && expensive ? .hotspot : nil
        }
    }

    /// Bundle IDs to block: apps not allowed plus apps over today's quota (usage while active only). Empty when inactive.
    /// Process groups ("group:…", legacy "proc:…") have no bundle ID the filter could match, so they are left out.
    static func blocked(active: Bool, rules: [String: AppRule], today: [String: UsageEntry]) -> Set<String> {
        guard active else { return [] }
        var out = Set<String>()
        for (id, rule) in rules where !AppIdentity.isUnowned(id) {
            if !rule.allowed { out.insert(id) }
        }
        for (id, e) in today where !AppIdentity.isUnowned(id) {
            if let mb = rules[id]?.quotaMB, e.active >= UInt64(mb) * 1_000_000 { out.insert(id) }
        }
        return out
    }

    /// Bundle IDs the filter should see at all: apps not allowed or with a quota, whether or not DataPath is active.
    static func watched(rules: [String: AppRule]) -> Set<String> {
        Set(rules.filter { !AppIdentity.isUnowned($0.key) && (!$0.value.allowed || $0.value.quotaMB != nil) }.keys)
    }
}
