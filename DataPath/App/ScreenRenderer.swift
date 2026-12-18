import AppKit
import SwiftUI

/// `DataPath --render-screens <dir>`: draws the panel with sample data into <dir>/panel.png via
/// `NSHostingView.cacheDisplay` (screencapture returns black without Screen Recording permission), then exits.
@MainActor
enum ScreenRenderer {
    static func run(into dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        Task { @MainActor in
            let full = AppModel(log: sampleLog(), rules: sampleRules())
            full.reason = .hotspot
            full.applyFilter = { _, _, _, _ in }
            full.ingest([("com.google.Chrome.helper.Renderer", "Google Chrome Helper (Renderer)", 240_000_000, 1_200_000),
                         ("com.apple.Safari", "Safari", 2_400_000, 120_000), ("group:system", "nsurlsessiond", 380_000, 4_000),
                         ("com.spotify.client", "Spotify", 60_000, 20_000), ("com.tinyspeck.slackmacgap", "Slack", 9_000, 3_000),
                         ("com.apple.AppStore", "App Store", 700, 300), ("x.y", "Other", 0, 0)])
            let today = AppModel(log: sampleLog(), rules: sampleRules()) // no recent traffic: "Using Now" falls back to today
            today.reason = .hotspot
            today.applyFilter = { _, _, _, _ in }
            let monitorOnly = AppModel(log: sampleLog(), rules: [:]) // no rules or limits: no filter banner even though it is not installed
            monitorOnly.reason = nil
            monitorOnly.applyFilter = { _, _, _, _ in }
            let empty = AppModel(log: UsageLog(), rules: [:])
            empty.reason = .hotspot
            let panel = { (m: AppModel, f: FilterController.Status) in
                AnyView(PanelView(model: m, filter: f, install: {}, open: { _ in }))
            }
            // Render mode must not persist anything: the models below save profiles, limits and so on to UserDefaults.
            // Put every touched key back at the end (exit(0) skips defer).
            let keys = ["language", "sentAlerts", "networkLimits", "schedule", "profiles", "selectedProfile", "networkProfiles",
                        "mode", "markedNetworks", MonitorView.onTopKey, SettingsTab.defaultsKey, MenuBarDisplay.defaultsKey, SpeedUnits.defaultsKey]
            let d = UserDefaults.standard
            let saved = L.choice
            let savedUnits = L.speedUnits
            let snapshot = keys.map { ($0, d.object(forKey: $0)) }
            let restore = {
                L.choice = saved
                L.speedUnits = savedUnits
                for (k, v) in snapshot { if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } }
                d.synchronize()
            }
            d.set(ActivationMode.always.rawValue, forKey: ActivationMode.defaultsKey)
            Rules.markedNetworks = ["Home Wi-Fi", "Office"]
            L.choice = .en

            // Models with profiles, schedule and limits; the filter is never touched.
            let none: @MainActor (Set<String>, Set<String>, Bool, Bool) -> Void = { _, _, _, _ in }
            let pro = AppModel(log: reportsLog(), rules: sampleRules())
            pro.applyFilter = none
            let work = pro.addProfile(name: "Work")
            let travel = pro.addProfile(name: "Travel")
            pro.assignProfile(travel, toNetwork: NetKey.hotspot)
            pro.assignProfile(work, toNetwork: NetKey.ssid("Office"))
            pro.selectProfile(work)
            let schedule = [ScheduleEntry(weekdays: [2, 3, 4, 5, 6], start: 9 * 60, end: 18 * 60, action: .on, profileID: work),
                            ScheduleEntry(weekdays: [1, 7], start: 22 * 60, end: 7 * 60, action: .off)]
            let limits = [NetworkLimit(scope: NetKey.hotspot, period: .month, mb: 5000),
                          NetworkLimit(scope: NetworkLimit.activeScope, period: .week, mb: 6000, warnPercent: 90),
                          NetworkLimit(enabled: false, scope: NetKey.ssid("Office"), period: .day, mb: 2000)]
            pro.saveSchedule(schedule.map { var e = $0; e.enabled = true; return e })
            pro.saveLimits(limits)
            pro.reason = .hotspot

            let blocked = AppModel(log: sampleLog(), rules: sampleRules())
            blocked.applyFilter = none
            blocked.selectProfile(blocked.addProfile(name: "Work"))
            blocked.saveLimits([NetworkLimit(scope: NetworkLimit.activeScope, period: .day, mb: 1000)])
            blocked.reason = .scheduled

            await shot(panel(full, .notInstalled), panel: true, dark: false, to: dir + "/panel.png")
            await shot(panel(today, .notInstalled), panel: true, dark: false, to: dir + "/panel-today.png")
            await shot(panel(full, .notInstalled), panel: true, dark: true, to: dir + "/panel-dark.png")
            await shot(panel(monitorOnly, .notInstalled), panel: true, dark: false, to: dir + "/panel-monitor.png")
            await shot(panel(empty, .active), panel: true, dark: false, to: dir + "/panel-empty.png")
            await shot(panel(blocked, .active), panel: true, dark: false, to: dir + "/panel-blockall.png")
            let settingsShot = { (tab: SettingsTab, name: String) async in
                d.set(tab.rawValue, forKey: SettingsTab.defaultsKey)
                await shot(AnyView(SettingsView(model: pro)), panel: false, dark: false, to: dir + "/" + name + ".png")
            }
            await settingsShot(.general, "settings")
            await settingsShot(.monitoring, "settings-monitoring")
            await settingsShot(.limits, "settings-limits")
            await settingsShot(.advanced, "settings-advanced")
            await shot(AnyView(ProfilesEditor(model: pro) {}), panel: false, dark: false, to: dir + "/profiles.png")
            await shot(AnyView(ScheduleEditor(model: pro, done: {}, initial: schedule)), panel: false, dark: false, to: dir + "/schedule.png")
            await shot(AnyView(LimitsEditor(model: pro, done: {}, initial: limits)), panel: false, dark: false, to: dir + "/limits.png")
            let log = reportsLog()
            let sessionBytes: [String: UInt64] = ["com.apple.Safari": 84_000_000, "com.spotify.client": 41_000_000, "com.apple.mail": 2_000_000]
            await shot(AnyView(ReportsView(log: log, session: sessionBytes, sessionStart: Date().addingTimeInterval(-5400), kind: .week)),
                       panel: false, dark: false, size: NSSize(width: 520, height: 700), to: dir + "/reports.png")
            await shot(AnyView(MonitorView(data: sampleMonitor())), panel: false, dark: false,
                       size: NSSize(width: 440, height: 600), to: dir + "/monitor.png")
            for dark in [false, true] {
                await shot(AnyView(menuBar(dark: dark)), panel: false, dark: dark, to: dir + (dark ? "/menubar-dark.png" : "/menubar.png"))
            }
            await shot(AnyView(DomainsView(apps: sampleDomains())), panel: false, dark: false,
                       size: NSSize(width: 680, height: 520), to: dir + "/domains.png")
            let onboarding = { (f: FilterController.Status, loc: Bool, notif: Bool, page: Int) in
                AnyView(OnboardingView(filter: f, locationOn: loc, notificationsOn: notif, launchOn: loc, install: {}, allowLocation: {},
                                       allowNotifications: {}, setLaunch: { _ in }, finish: {}, startPage: page))
            }
            let onbSize = OnboardingView.size
            await shot(onboarding(.notInstalled, false, false, 0), panel: false, dark: true, size: onbSize, to: dir + "/onboarding.png")
            await shot(onboarding(.notInstalled, false, false, 2), panel: false, dark: true, size: onbSize, to: dir + "/onboarding-permissions.png")
            await shot(onboarding(.active, true, true, 2), panel: false, dark: true, size: onbSize, to: dir + "/onboarding-permissions-done.png")
            L.choice = .ar
            await shot(AnyView(DomainsView(apps: sampleDomains())), panel: false, dark: false,
                       size: NSSize(width: 680, height: 520), to: dir + "/domains-ar.png")
            await shot(panel(full, .notInstalled), panel: true, dark: false, to: dir + "/panel-ar.png")
            await settingsShot(.monitoring, "settings-ar")
            L.choice = .tr
            await shot(panel(full, .notInstalled), panel: true, dark: false, to: dir + "/panel-tr.png")
            await settingsShot(.monitoring, "settings-tr")
            for lang in [Lang.bn, .hi, .ru] {
                L.choice = lang
                await shot(panel(full, .notInstalled), panel: true, dark: false, to: dir + "/panel-\(lang.rawValue).png")
            }
            restore()
            exit(0)
        }
    }

    /// Light or dark menu bar strip with every status item look: idle, moving data, bits, today's total, icon only.
    private static func menuBar(dark: Bool) -> some View {
        let saved = L.speedUnits
        defer { L.speedUnits = saved }
        let text = MenuBarSpeed.text
        L.speedUnits = .bytes
        var states = [MenuBarSpeed.State(up: text(0), down: text(0)), MenuBarSpeed.State(up: text(312_000), down: text(4_200_000))]
        L.speedUnits = .bits
        states.append(MenuBarSpeed.State(up: text(312_000), down: text(4_200_000)))
        states.append(MenuBarSpeed.State(mode: .today, up: L.bytes(18_000_000), down: L.bytes(412_000_000)))
        states.append(MenuBarSpeed.State(mode: .icon))
        return HStack(spacing: 24) {
            ForEach(states.indices, id: \.self) { Image(nsImage: MenuBarSpeed.image(states[$0])) }
        }
        .padding(.horizontal, 16)
        .frame(height: 24)
        .background(dark ? Color(white: 0.2) : Color(white: 0.93))
    }

    /// Draws `view` through `NSHostingView.cacheDisplay` (screencapture is black without Screen Recording permission).
    /// Dark needs an explicit background and colour scheme: the offscreen window does not paint one.
    private static func shot(_ view: AnyView, panel: Bool, dark: Bool, size: NSSize? = nil, to path: String) async {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        let bg = dark ? Color(white: 0.16) : Color(nsColor: .windowBackgroundColor)
        let root = Localized {
            Group {
                if panel {
                    view.background(bg)
                        .clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
                } else {
                    view.background(bg)
                }
            }
            .preferredColorScheme(dark ? .dark : nil)
        }
        let host = NSHostingView(rootView: root)
        host.appearance = appearance
        host.frame = panel ? NSRect(x: 0, y: 0, width: Metrics.panelWidth, height: Metrics.panelHeight)
                           : NSRect(origin: .zero, size: size ?? host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        window.appearance = appearance
        // Capture after a tick, not in a nested run loop, so .task / async content can load.
        try? await Task.sleep(for: .milliseconds(600))
        if !panel { host.frame = NSRect(origin: .zero, size: size ?? host.fittingSize) }
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    static func sampleLog() -> UsageLog {
        var log = UsageLog()
        let mb: UInt64 = 1_000_000
        let today = UsageLog.dayKey()
        log.add(id: "com.apple.Safari", name: "Safari", bytesIn: 412 * mb, bytesOut: 18 * mb, active: true, on: today)
        log.add(id: "com.spotify.client", name: "Spotify", bytesIn: 540 * mb, bytesOut: 3 * mb, active: true, on: today)
        log.add(id: "com.tinyspeck.slackmacgap", name: "Slack", bytesIn: 96 * mb, bytesOut: 41 * mb, active: true, on: today)
        log.add(id: "com.apple.mail", name: "Mail", bytesIn: 22 * mb, bytesOut: 6 * mb, active: true, on: today)
        log.add(id: "com.apple.AppStore", name: "App Store", bytesIn: 9 * mb, bytesOut: 1 * mb, active: true, on: today)
        log.add(id: "com.google.Chrome.helper.Renderer", name: "Google Chrome Helper (Renderer)", bytesIn: 1_800 * mb, bytesOut: 30 * mb, active: true, on: today)
        log.add(id: "group:system", name: "nsurlsessiond", bytesIn: 380 * mb, bytesOut: 2 * mb, active: true, on: today)
        log.add(id: "group:system", name: "cloudd", bytesIn: 9 * mb, bytesOut: 3 * mb, active: true, on: today)
        log.add(id: "group:system", name: "geod", bytesIn: 4 * mb, bytesOut: 100_000, active: true, on: today)
        log.add(id: "group:system", name: "locationd", bytesIn: 1 * mb, bytesOut: 100_000, active: true, on: today)
        log.add(id: "group:cli", name: "curl", bytesIn: 2 * mb, bytesOut: 100_000, active: true, on: today)
        log.add(id: "com.apple.Safari", name: "Safari", bytesIn: 3_100 * mb, bytesOut: 220 * mb, active: true, on: String(today.prefix(8)) + "01")
        return log
    }

    static func sampleRules() -> [String: AppRule] {
        ["com.spotify.client": AppRule(allowed: true, quotaMB: 500),
         "com.apple.Safari": AppRule(allowed: true, quotaMB: 2000),
         "com.tinyspeck.slackmacgap": AppRule(allowed: false, quotaMB: nil)]
    }

    /// A fortnight of usage and network totals for the Reports and Limits screens.
    static func reportsLog() -> UsageLog {
        var log = sampleLog()
        let mb: UInt64 = 1_000_000
        let cal = Calendar.current
        for back in 1...13 {
            let day = UsageLog.dayKey(cal.date(byAdding: .day, value: -back, to: Date())!)
            let k = UInt64(back * 37 % 11 + 3)
            log.add(id: "com.apple.Safari", name: "Safari", bytesIn: 90 * k * mb / 4, bytesOut: 6 * k * mb / 4, active: true, on: day)
            log.add(id: "com.spotify.client", name: "Spotify", bytesIn: 40 * k * mb / 4, bytesOut: mb, active: true, on: day)
            log.add(id: "com.tinyspeck.slackmacgap", name: "Slack", bytesIn: 12 * k * mb / 4, bytesOut: 5 * k * mb / 4, active: true, on: day)
            log.addNetwork(keys: [NetKey.hotspot], bytes: 140 * k * mb / 4, on: day)
            log.addNetwork(keys: [NetKey.ssid("Office")], bytes: 60 * k * mb / 4, on: day)
        }
        log.addNetwork(keys: [NetKey.hotspot], bytes: 1_150 * mb)
        log.addNetwork(keys: [NetKey.ssid("Office")], bytes: 300 * mb)
        return log
    }

    static func sampleDomains() -> [AppHosts] {
        let now = Date()
        func h(_ host: String, _ ip: String, _ port: Int, _ i: UInt64, _ o: UInt64, _ ago: Double) -> HostUsage {
            HostUsage(host: host, ip: ip, port: port, bytesIn: i, bytesOut: o, lastSeen: now.addingTimeInterval(-ago))
        }
        let mb: UInt64 = 1_000_000
        return [
            AppHosts(id: "com.apple.Safari", name: "Safari", hosts: [
                h("a23-45-67-89.deploy.static.akamaitechnologies.com", "23.45.67.89", 443, 38 * mb, 2 * mb, 3),
                h("www.example.com", "93.184.216.34", 443, 12 * mb, mb / 2, 20),
                h("151.101.1.69", "151.101.1.69", 443, 4 * mb, 200_000, 95)]),
            AppHosts(id: "com.spotify.client", name: "Spotify", hosts: [
                h("audio-ak-spotify-com.akamaized.net", "104.154.127.47", 443, 24 * mb, 100_000, 2)]),
            AppHosts(id: ProcessGroup.system.id, name: "nsurlsessiond", hosts: [
                h("gateway.icloud.com", "17.248.176.10", 443, 9 * mb, 400_000, 8)], processes: ["nsurlsessiond", "cloudd", "geod"]),
            AppHosts(id: "com.apple.mail", name: "Mail", hosts: [h("imap.gmail.com", "142.250.102.109", 993, 2 * mb, 300_000, 400)]),
        ]
    }

    static func sampleMonitor() -> MonitorData {
        let history = (0..<60).map { i -> (inn: Double, out: Double) in
            let t = Double(i)
            return (inn: max(0, 2_400_000 + 1_800_000 * sin(t / 7) + 600_000 * sin(t * 1.3)), out: max(0, 260_000 + 180_000 * sin(t / 5 + 1)))
        }
        func row(_ id: String, _ name: String, _ inn: Double, _ out: Double, blocked: Bool = false) -> MonitorData.Row {
            MonitorData.Row(id: id, name: name, inn: inn, out: out, blocked: blocked)
        }
        return MonitorData(total: history.last!, history: history, rows: [
            row("com.spotify.client", "Spotify", 1_650_000, 12_000), row("com.apple.Safari", "Safari", 420_000, 96_000),
            row("com.tinyspeck.slackmacgap", "Slack", 0, 0, blocked: true), row("com.apple.mail", "Mail", 0, 0),
            row("com.apple.AppStore", "App Store", 0, 0), row("group:system", "macOS Services", 0, 0)])
    }
}
