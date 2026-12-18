import AppIntents
import AppKit

enum ModeOption: String, AppEnum {
    case auto, marked, always, off
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mode"
    static let caseDisplayRepresentations: [ModeOption: DisplayRepresentation] = [
        .auto: "Automatic", .marked: "Marked networks", .always: "Always", .off: "Off",
    ]
}

struct ProfileEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Profile"
    static let defaultQuery = ProfileQuery()
    var id: UUID
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ProfileQuery: EntityQuery {
    @MainActor private func all() -> [ProfileEntity] {
        AppModel.shared.profiles.map { ProfileEntity(id: $0.id, name: NSApplication.profileName($0)) }
    }
    @MainActor func entities(for identifiers: [UUID]) async throws -> [ProfileEntity] { all().filter { identifiers.contains($0.id) } }
    @MainActor func suggestedEntities() async throws -> [ProfileEntity] { all() }
}

struct SetModeIntent: AppIntent {
    static let title: LocalizedStringResource = "Set DataPath Mode"
    static let openAppWhenRun = false
    @Parameter(title: "Mode") var mode: ModeOption

    @MainActor func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(mode.rawValue, forKey: ActivationMode.defaultsKey)
        return .result()
    }
}

struct SelectProfileIntent: AppIntent {
    static let title: LocalizedStringResource = "Select DataPath Profile"
    static let openAppWhenRun = false
    @Parameter(title: "Profile") var profile: ProfileEntity

    @MainActor func perform() async throws -> some IntentResult {
        AppModel.shared.selectProfile(profile.id)
        return .result()
    }
}

struct GetTodayUsageIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Today's Data Usage"
    static let openAppWhenRun = false

    /// Total bytes (download + upload) today.
    @MainActor func perform() async throws -> some ReturnsValue<Int> {
        let t = AppModel.shared.todayTotals
        return .result(value: Int(t.inn + t.out))
    }
}

struct GetStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get DataPath Status"
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some ReturnsValue<String> {
        let m = AppModel.shared
        let why: String
        switch m.reason {
        case nil: why = String(localized: "inactive")
        case .hotspot?: why = String(localized: "active: hotspot")
        case .network(let n)?: why = String(localized: "active: network \(n)")
        case .manual?: why = String(localized: "active: always on")
        case .scheduled?: why = String(localized: "active: schedule")
        }
        return .result(value: why)
    }
}

struct DataPathShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SetModeIntent(), phrases: ["Set \(.applicationName) mode"], shortTitle: "Set Mode", systemImageName: "slider.horizontal.3")
        AppShortcut(intent: SelectProfileIntent(), phrases: ["Select \(.applicationName) profile"], shortTitle: "Select Profile", systemImageName: "person.crop.circle")
        AppShortcut(intent: GetTodayUsageIntent(), phrases: ["Today's \(.applicationName) usage"], shortTitle: "Today's Usage", systemImageName: "arrow.up.arrow.down")
        AppShortcut(intent: GetStatusIntent(), phrases: ["\(.applicationName) status"], shortTitle: "Status", systemImageName: "info.circle")
    }
}
