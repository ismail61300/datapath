import Foundation

struct Profile: Codable, Identifiable, Equatable {
    static let defaultID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    var id = UUID()
    /// Empty on the default profile: the UI shows the translated "Default".
    var name: String
    var rules: [String: AppRule] = [:]
    var isDefault: Bool { id == Self.defaultID }
}

/// Network keys used by profile assignment, per-network usage and limits: "hotspot" or "ssid:<name>".
enum NetKey {
    static let hotspot = "hotspot"
    static func ssid(_ name: String) -> String { "ssid:" + name }
    /// Every key the current network counts as: its SSID (when known) and, on an expensive path, "hotspot".
    static func keys(ssid: String?, expensive: Bool) -> [String] {
        (ssid.map { [Self.ssid($0)] } ?? []) + (expensive ? [hotspot] : [])
    }
}

enum Profiles {
    static let key = "profiles", selectedKey = "selectedProfile", networkKey = "networkProfiles"

    /// Stored profiles (default always present, first). First run after the update: the old `rules` key becomes the default profile.
    static func load(_ d: UserDefaults = .standard) -> [Profile] {
        var list = d.data(forKey: key).flatMap { try? JSONDecoder().decode([Profile].self, from: $0) }
        if list == nil {
            let legacy = d.data(forKey: Rules.defaultsKey).flatMap { try? JSONDecoder().decode([String: AppRule].self, from: $0) } ?? [:]
            list = [Profile(id: Profile.defaultID, name: "", rules: legacy)]
            save(list!, d)
        }
        if !list!.contains(where: \.isDefault) { list!.insert(Profile(id: Profile.defaultID, name: ""), at: 0) }
        return list!
    }

    static func save(_ profiles: [Profile], _ d: UserDefaults = .standard) {
        d.set(try? JSONEncoder().encode(profiles), forKey: key)
    }

    static func selected(_ d: UserDefaults = .standard) -> UUID? { d.string(forKey: selectedKey).flatMap(UUID.init(uuidString:)) }
    static func saveSelected(_ id: UUID, _ d: UserDefaults = .standard) { d.set(id.uuidString, forKey: selectedKey) }

    static func networkMap(_ d: UserDefaults = .standard) -> [String: String] { d.dictionary(forKey: networkKey) as? [String: String] ?? [:] }
    static func saveNetworkMap(_ m: [String: String], _ d: UserDefaults = .standard) { d.set(m, forKey: networkKey) }

    /// Active schedule entry's profile > current SSID's assignment > "hotspot" assignment (expensive path) > selected > default.
    /// An id that no longer exists is skipped.
    static func effective(profiles: [Profile], selected: UUID?, networkMap: [String: String], ssid: String?,
                          expensive: Bool, scheduleProfile: UUID?) -> Profile {
        func find(_ id: UUID?) -> Profile? { id.flatMap { id in profiles.first { $0.id == id } } }
        func assigned(_ key: String) -> Profile? { find(networkMap[key].flatMap(UUID.init(uuidString:))) }
        return find(scheduleProfile)
            ?? ssid.flatMap { assigned(NetKey.ssid($0)) }
            ?? (expensive ? assigned(NetKey.hotspot) : nil)
            ?? find(selected)
            ?? find(Profile.defaultID)
            ?? profiles.first ?? Profile(id: Profile.defaultID, name: "")
    }
}
