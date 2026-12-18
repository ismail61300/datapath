import AppKit

/// AppleScript properties (see DataPath.sdef). KVC target is NSApplication: SwiftUI wraps the delegate, so delegateHandlesKey is never asked.
extension NSApplication {
    @objc var scriptMode: String {
        get { ActivationMode.current.rawValue }
        set {
            guard let m = ActivationMode(rawValue: newValue.lowercased()) else {
                NSScriptCommand.current()?.scriptErrorNumber = errAECoercionFail
                NSScriptCommand.current()?.scriptErrorString = "Mode must be auto, marked, always or off."
                return
            }
            UserDefaults.standard.set(m.rawValue, forKey: ActivationMode.defaultsKey)
        }
    }
    @objc var scriptActive: Bool { AppModel.shared.isActive }
    @objc var scriptCurrentProfile: String {
        get { NSApplication.profileName(AppModel.shared.profile) }
        set {
            let m = AppModel.shared
            guard let p = m.profiles.first(where: { NSApplication.profileName($0).caseInsensitiveCompare(newValue) == .orderedSame }) else {
                NSScriptCommand.current()?.scriptErrorNumber = errAEEventFailed
                NSScriptCommand.current()?.scriptErrorString = "No profile named \(newValue)."
                return
            }
            m.selectProfile(p.id)
        }
    }
    @objc var scriptProfileNames: [String] { AppModel.shared.profiles.map(NSApplication.profileName) }
    @objc var scriptTodayDownload: Double { Double(AppModel.shared.todayTotals.inn) }
    @objc var scriptTodayUpload: Double { Double(AppModel.shared.todayTotals.out) }
    @objc var scriptDownloadSpeed: Double { AppModel.shared.totalRate.inn }
    @objc var scriptUploadSpeed: Double { AppModel.shared.totalRate.out }
    @objc var scriptBlockingAll: Bool { AppModel.shared.blockAll }

    /// Always the English "Default", whatever the UI language: scripts match profiles by name, so it must not change with the locale.
    static func profileName(_ p: Profile) -> String { p.name.isEmpty ? "Default" : p.name }
}
