import AppKit
import Foundation
import UserNotifications

enum AlertLevel: String { case warn, full }

/// Notifications for network limits and app quotas, each sent once per period. The decision logic is pure; `post` talks to the system.
enum Alerts {
    static let enabledKey = "notifications", sentKey = "sentAlerts"

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    static func level(used: UInt64, bytes: UInt64, warnPercent: Int) -> AlertLevel? {
        guard bytes > 0 else { return nil }
        if used >= bytes { return .full }
        return used * 100 >= bytes * UInt64(max(warnPercent, 1)) ? .warn : nil
    }

    static func key(id: String, period: String, level: AlertLevel) -> String { "\(id)|\(period)|\(level.rawValue)" }

    /// True the first time (id, period, level) is seen; records it and drops this id's records of older periods.
    static func mark(id: String, period: String, level: AlertLevel, in sent: inout Set<String>) -> Bool {
        let k = key(id: id, period: period, level: level)
        guard !sent.contains(k) else { return false }
        sent = sent.filter { !$0.hasPrefix(id + "|") || $0.hasPrefix("\(id)|\(period)|") }
        sent.insert(k)
        return true
    }

    // MARK: System

    /// No notifications (and no permission prompt) under XCTest or `--render-screens`.
    private static var canPost: Bool {
        NSClassFromString("XCTestCase") == nil && !CommandLine.arguments.contains("--render-screens")
    }

    private static let delegate = Presenter()
    private static var asked = false

    @MainActor static func post(title: String, body: String) {
        guard enabled, canPost else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = delegate   // the panel makes DataPath the active app; still show the banner
        let send = {
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = body
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
        }
        if asked { send(); return }
        asked = true
        center.requestAuthorization(options: [.alert]) { granted, _ in if granted { send() } }
    }

    /// Onboarding: current system authorization (nothing is asked here).
    static func authorization(_ done: @escaping @MainActor (UNAuthorizationStatus) -> Void) {
        guard canPost else { return }
        UNUserNotificationCenter.current().getNotificationSettings { s in
            let status = s.authorizationStatus
            DispatchQueue.main.async { MainActor.assumeIsolated { done(status) } }
        }
    }

    /// Onboarding "Allow": the system prompt the first time; after a denial it never returns, so open the pane.
    static func requestPermission(current: UNAuthorizationStatus, _ done: @escaping @MainActor (UNAuthorizationStatus) -> Void) {
        guard canPost else { return }
        guard current == .notDetermined else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
            return
        }
        asked = true
        let center = UNUserNotificationCenter.current()
        center.delegate = delegate
        center.requestAuthorization(options: [.alert]) { _, _ in authorization(done) }
    }

    private final class Presenter: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent n: UNNotification,
                                    withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) { done([.banner]) }
    }
}
