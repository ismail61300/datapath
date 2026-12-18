import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

enum AppWindow: CaseIterable {
    case settings, about, reports, monitor, domains
}

enum SettingsTab: String, CaseIterable, Identifiable {
    static let defaultsKey = "settingsTab"
    case general, monitoring, limits, advanced
    var id: String { rawValue }
    var title: K { switch self { case .general: .general; case .monitoring: .monitoring; case .limits: .limitsSection; case .advanced: .advanced } }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .monitoring: "chart.bar.xaxis"
        case .limits: "gauge.with.dots.needle.50percent"
        case .advanced: "slider.horizontal.3"
        }
    }
}

/// Grouped forms in CoPi's / SoundPath's Settings layout, one per tab (segmented switcher on top).
struct SettingsView: View {
    let model: AppModel
    var open: (AppWindow) -> Void = { _ in }
    @State private var sheet: AdvancedSheet?
    @State private var confirmReset = false
    @AppStorage(SettingsTab.defaultsKey) private var tab = SettingsTab.general.rawValue
    @AppStorage(Alerts.enabledKey) private var notify = true
    @AppStorage(Shortcut.defaultsKey) private var shortcutJSON = ""
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage(ActivationMode.defaultsKey) private var mode = ActivationMode.auto.rawValue
    @AppStorage(ThemeChoice.defaultsKey) private var theme = ThemeChoice.system.rawValue
    @AppStorage(AccentChoice.defaultsKey) private var accent = AccentChoice.system.rawValue
    @AppStorage(UpdateChecker.autoKey) private var updateAuto = false
    @AppStorage(MenuBarDisplay.defaultsKey) private var menuBar = MenuBarDisplay.speed.rawValue
    @State private var marked = Rules.markedNetworks
    private let updates = UpdateChecker.shared
    private var filter: FilterController.Status { FilterController.shared.status }

    /// Natural height of the form; the window is that tall, or as tall as the screen allows (then it scrolls).
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        let cap = (NSScreen.main?.visibleFrame.height ?? 800) - 40
        ScrollView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    ForEach(SettingsTab.allCases) { Label(L($0.title), systemImage: $0.symbol).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.top, 14)
                .padding(.horizontal, 20)
                Group {
                    switch SettingsTab(rawValue: tab) ?? .general {
                    case .general: generalForm
                    case .monitoring: monitoringForm
                    case .limits: limitsForm
                    case .advanced: advancedForm
                    }
                }
                .scrollDisabled(true)
                .padding(EdgeInsets(top: 0, leading: 20, bottom: 20, trailing: 20))
            }
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 500, height: min(contentHeight == 0 ? cap : contentHeight, cap))
        .navigationTitle(L(.settingsTitle))
        .sheet(item: $sheet) { which in
            switch which {
            case .profiles: ProfilesEditor(model: model) { sheet = nil }
            case .schedule: ScheduleEditor(model: model) { sheet = nil }
            case .limits: LimitsEditor(model: model) { sheet = nil }
            }
        }
        .alert(L(.resetTitle), isPresented: $confirmReset) {
            Button(L(.resetConfirm), role: .destructive) { model.resetStatistics() }
            Button(L(.cancel), role: .cancel) {}
        } message: {
            Text(L(.resetBody))
        }
        .onChange(of: marked) { _, list in Rules.markedNetworks = list }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.network.refresh()
        }
    }

    // MARK: General

    private var generalForm: some View {
        Form {
            Section {
                Toggle(L(.launchAtLogin), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                LabeledContent {
                    ShortcutRecorder(json: $shortcutJSON)
                } label: {
                    HStack(spacing: 6) { Text(L(.showHide)); InfoButton(text: L(.shortcutHint)) }
                }
            }

            Section {
                Toggle(L(.updateAuto), isOn: $updateAuto)
                    .onChange(of: updateAuto) { _, on in if on { Task { await updates.check() } } }
                LabeledContent {
                    switch updates.state {
                    case .available:
                        Button(L(.updateInstall)) { Task { await updates.install() } }
                    default:
                        Button(L(.updateCheck)) { Task { await updates.check() } }
                            .disabled(updates.state == .checking || updates.state == .installing)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L(.versionLabel) + " " + UpdateChecker.currentVersion).textSelection(.enabled)
                        if updates.state != .idle {
                            Text(updateStatus).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text(L(.updates))
            } footer: {
                Text(L(.updateNote)).font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Section(L(.appearance)) {
                Picker(L(.theme), selection: $theme) {
                    ForEach(ThemeChoice.allCases) { choice in
                        Label(L(choice.title), systemImage: choice.symbol).tag(choice.rawValue)
                    }
                }
                .pickerStyle(.inline)

                Picker(L(.accent), selection: $accent) {
                    ForEach(AccentChoice.allCases) { choice in
                        Label {
                            Text(L(choice.title))
                        } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(choice.color ?? .accentColor)
                        }
                        .tag(choice.rawValue)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Monitoring

    private var monitoringForm: some View {
        let o = MonitoringOverview.make(log: model.log)
        return Form {
            Section(L(.overview)) {
                totalsRow(L(.today), o.today)
                totalsRow(L(.thisWeek), o.week)
                totalsRow(L(.thisMonth), o.month)
            }
            Section(L(.topAppsWeek)) {
                if o.topApps.isEmpty {
                    Text(L(.noData)).foregroundStyle(.secondary)
                }
                ForEach(o.topApps) { app in
                    LabeledContent(app.name) { Text(L.bytes(app.bytes)).monospacedDigit().foregroundStyle(.secondary) }
                }
            }
            Section(L(.windows)) {
                windowRow(.reports, L(.reportsDesc), L(.reports))
                windowRow(.monitor, L(.monitorDesc), L(.liveMonitor))
                windowRow(.domains, L(.domainsDesc), L(.domains))
            }
            Section(L(.display)) {
                Picker(L(.menuBarShows), selection: $menuBar) {
                    Text(L(.mbSpeed)).tag(MenuBarDisplay.speed.rawValue)
                    Text(L(.mbToday)).tag(MenuBarDisplay.today.rawValue)
                    Text(L(.mbIcon)).tag(MenuBarDisplay.icon.rawValue)
                }
                Picker(L(.speedUnits), selection: Binding(get: { L.speedUnits }, set: { L.speedUnits = $0 })) {
                    Text(L(.unitsBytes)).tag(SpeedUnits.bytes)
                    Text(L(.unitsBits)).tag(SpeedUnits.bits)
                }
            }
            Section(L(.dataSection)) {
                HStack {
                    Button(L(.exportCSV)) { exportCSV() }
                    Spacer()
                    Button(L(.resetStats), role: .destructive) { confirmReset = true }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func totalsRow(_ title: String, _ t: MonitoringOverview.Totals) -> some View {
        LabeledContent(title) {
            Text("↓ \(L.bytes(t.inn))   ↑ \(L.bytes(t.out))").monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func windowRow(_ window: AppWindow, _ description: String, _ title: String) -> some View {
        LabeledContent {
            Button(L(.open)) { open(window) }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(description).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "DataPath-usage.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try UsageExport.csv(model.log).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert()
            alert.messageText = L(.exportFailed)
            alert.runModal()
        }
    }

    // MARK: Limits

    private var limitsForm: some View {
        Form {
            Section {
                Picker(selection: $mode) {
                    ForEach(ActivationMode.allCases) { Text(label($0)).tag($0.rawValue) }
                } label: {
                    HStack(spacing: 6) { Text(L(.activation)); InfoButton(text: L(.modeHint)) }
                }
                LabeledContent(L(.filterRow)) {
                    HStack(spacing: 8) {
                        Text(filter == .active ? L(.statusOn) : PanelView.filterText(filter)).foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                        switch filter {
                        case .waitingForApproval, .disabled:
                            Button(L(.openSystemSettings)) { PanelView.openLoginItems() }
                        case .notInstalled, .failed:
                            Button(L(.install)) { FilterController.shared.install() }
                        case .active, .needsReboot:
                            EmptyView()
                        }
                    }
                }
                LabeledContent(L(.currentNetwork)) {
                    HStack(spacing: 8) {
                        Text(model.network.ssid ?? (model.network.locationAuthorized ? L(.noWifi) : "—"))
                            .foregroundStyle(.secondary)
                        Button(L(.markNetwork)) { if let s = model.network.ssid { marked.append(s) } }
                            .disabled(model.network.ssid.map(marked.contains) ?? true)
                    }
                }
                if !model.network.locationAuthorized {
                    LabeledContent {
                        Button(L(.allowLocation)) { model.network.requestLocation() }
                    } label: {
                        Label(L(.locationNeeded), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                LabeledContent(L(.markedNetworks)) {
                    HStack(spacing: 6) {
                        if marked.isEmpty { Text(L(.noMarked)).foregroundStyle(.secondary) }
                        Menu(marked.isEmpty ? "" : "\(marked.count)") {
                            ForEach(marked, id: \.self) { name in
                                Button(L(.removeNetwork, name)) { marked.removeAll { $0 == name } }
                            }
                        }
                        .fixedSize()
                        .disabled(marked.isEmpty)
                    }
                }
                ForEach(marked, id: \.self) { name in
                    Label(name, systemImage: "wifi")
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Advanced

    private var advancedForm: some View {
        Form {
            Section {
                LabeledContent(L(.profiles)) { summary(model.profile.title, .profiles) }
                LabeledContent(L(.schedule)) {
                    summary(count(model.schedule.filter(\.enabled).count), .schedule)
                }
                LabeledContent(L(.dataLimits)) {
                    summary(count(model.limits.filter(\.enabled).count), .limits)
                }
                Toggle(L(.notifications), isOn: $notify)
            }
        }
        .formStyle(.grouped)
    }

    /// Current value and an Edit… button that opens the sheet.
    private func summary(_ value: String, _ which: AdvancedSheet) -> some View {
        HStack(spacing: 8) {
            Text(value).foregroundStyle(.secondary)
            Button(L(.edit) + "…") { sheet = which }
        }
    }

    private var updateStatus: String {
        switch updates.state {
        case .idle: ""
        case .checking: L(.updateChecking)
        case .upToDate: L(.upToDate)
        case .available(let version, _, _): L(.updateAvailable, version)
        case .installing: L(.updateInstalling)
        case .failed: L(.updateFailed)
        }
    }

    private func count(_ n: Int) -> String { n == 0 ? L(.noneChoice) : L(.nActive, n) }

    private func label(_ mode: ActivationMode) -> String {
        switch mode {
        case .auto: L(.modeAuto)
        case .marked: L(.modeMarked)
        case .always: L(.modeAlways)
        case .off: L(.modeOff)
        }
    }
}

/// ⓘ next to a setting; its explanation opens in a popover.
private struct InfoButton: View {
    let text: String
    @State private var shown = false

    var body: some View {
        Button { shown.toggle() } label: { Image(systemName: "info.circle") }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .popover(isPresented: $shown, arrowEdge: .bottom) {
                Text(text)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 280, alignment: .leading)
                    .padding(14)
            }
    }
}

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("DataPath")
                .font(.title2.bold())
            Text(L(.version, version))
                .font(.callout)
                .foregroundStyle(.secondary)
            Text(L(.aboutBody))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .padding(28)
        .frame(width: 320)
        .navigationTitle(L(.about))
    }
}
