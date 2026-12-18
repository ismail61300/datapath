import AppKit
import SwiftUI

/// Reads the live filter state; `PanelView` itself takes plain values so it can be rendered offscreen.
struct PanelRoot: View {
    let model: AppModel
    let open: (AppWindow) -> Void
    var body: some View {
        PanelView(model: model, filter: FilterController.shared.status, install: { FilterController.shared.install() },
                  open: open)
    }
}

struct PanelView: View {
    let model: AppModel
    let filter: FilterController.Status
    let install: () -> Void
    let open: (AppWindow) -> Void
    @AppStorage(ActivationMode.defaultsKey) private var mode = ActivationMode.auto.rawValue
    @AppStorage(Shortcut.defaultsKey) private var shortcutJSON = ""

    var body: some View {
        VStack(spacing: 8) {
            header
            statusCard
            if model.blockAll { blockAllCard }
            if filter != .active && needsFilter { filterCard }
            if showLocationCard { locationCard }
            appList
        }
        .padding(Metrics.panelPadding)
        .frame(width: Metrics.panelWidth, height: Metrics.panelHeight)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 0) {
            Text("DataPath")
                .font(.system(size: 17, weight: .semibold))
                .padding(.leading, 12)
            Spacer()
            Menu {
                Button(L(.settings)) { open(.settings) }
                    .keyboardShortcut(",")
                Divider()
                Picker(L(.language), selection: languageChoice) {
                    Text(L(.systemLanguage)).tag(Lang?.none)
                    Divider()
                    ForEach(Lang.allCases) { Text($0.nativeName).tag(Lang?.some($0)) }
                }
                Divider()
                helpMenu
                Button(L(.about)) { open(.about) }
                Divider()
                Button(L(.quit)) { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .padding(.trailing, 5)
            .help(L(.options))
            .accessibilityLabel(L(.options))
        }
        .padding(.top, 2)
    }

    private static let repo = URL(string: "https://github.com/ismail61300/datapath")!

    private var helpMenu: some View {
        Menu(L(.help)) {
            Button(L(.github)) { NSWorkspace.shared.open(Self.repo) }
            Button(L(.reportIssue)) { NSWorkspace.shared.open(Self.repo.appending(path: "issues/new")) }
            Divider()
            shortcutList.disabled(true)
        }
    }

    /// Shortcut reference: disabled rows, the menu draws the key glyphs on the right.
    @ViewBuilder private var shortcutList: some View {
        Button(L(.settings)) {}
            .keyboardShortcut(",")
        Button(L(.quit)) {}
            .keyboardShortcut("q")
        if let shortcut = Shortcut(json: shortcutJSON) {
            Button(L(.showHide) + "   " + shortcut.display) {}
        }
    }

    private var languageChoice: Binding<Lang?> {
        Binding(get: { L.choice }, set: { L.choice = $0 })
    }

    // MARK: Status

    private var reasonText: String {
        switch model.reason {
        case .hotspot: L(.reasonHotspot)
        case .network(let name): L(.reasonNetwork, name)
        case .manual: L(.reasonManual)
        case .scheduled: L(.reasonScheduled)
        case nil: ActivationMode(rawValue: mode) == .off ? L(.reasonOff) : L(.reasonNone)
        }
    }

    private var statusCard: some View {
        HStack(spacing: 8) {
            square(statusSquare)
            square(usingNowSquare)
        }
    }

    private func square<C: View>(_ content: C) -> some View {
        Card { content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
            .frame(width: Metrics.squareCard, height: Metrics.squareCard)
    }

    /// Shared header of the square cards: symbol centred in a fixed frame, title + subtitle beside it.
    private func cardHeader(symbol: String, title: String, subtitle: String, subtitleLines: Int,
                            extra: String? = nil) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .regular))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(.tint)
                .frame(width: Metrics.headerSymbol, height: Metrics.headerSymbol, alignment: .center)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(subtitleLines)
                if let extra {
                    Text(extra).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }

    /// Monitoring first: today's total leads, blocking state is one small line at the bottom.
    private var statusSquare: some View {
        let t = model.todayTotals
        return VStack(alignment: .leading, spacing: 8) {
            cardHeader(symbol: "chart.line.uptrend.xyaxis", title: L(.today), subtitle: L.bytes(t.inn + t.out),
                       subtitleLines: 1, extra: model.profile.isDefault ? nil : L(.profileLine, model.profile.title))
            UsageText(inn: t.inn, out: t.out, size: 12, stacked: true)
            totals(L(.thisMonth), model.monthTotals)
            Spacer(minLength: 0)
            limitsLine
        }
    }

    private var limitsLine: some View {
        HStack(spacing: 4) {
            Image(systemName: model.isActive ? "checkmark.shield.fill" : "shield").font(.system(size: 10))
            Text(model.isActive ? L(.limitsOn) + " · " + reasonText : L(.limitsOff))
                .font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(model.isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }

    private var usingNowSquare: some View {
        let top = model.topNow()
        return VStack(alignment: .leading, spacing: 8) {
            cardHeader(symbol: "chart.bar.fill", title: L(.usingNow),
                       subtitle: top.isToday ? L(.today) : L(.last30s), subtitleLines: 1)
            if top.items.isEmpty {
                Text(L(.noActivity)).font(.system(size: 12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(top.items, id: \.id) { app in
                        HStack(spacing: 6) {
                            AppIcon.view(for: app.id).frame(width: 18, height: 18)
                            Text(AppIdentity.display(id: app.id, name: app.name)).font(.system(size: 13)).lineLimit(1).truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading).layoutPriority(0)
                            Text(top.isToday ? L.bytes(UInt64(app.value)) : L.rate(app.value))
                                .font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                                .lineLimit(1).fixedSize().layoutPriority(1)
                        }
                        .frame(height: 18)
                    }
                }
            }
        }
    }

    private func totals(_ title: String, _ t: (inn: UInt64, out: UInt64)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
            UsageText(inn: t.inn, out: t.out, size: 12, stacked: true)
        }
    }

    // MARK: Cards

    private var blockAllCard: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.red).frame(width: 20)
                Text(L(.blockAllBanner))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.red)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: Metrics.controlSize)
        }
    }

    private var filterCard: some View {
        banner("exclamationmark.triangle.fill", filterText) {
            switch filter {
            case .waitingForApproval, .disabled:
                Button(L(.openSystemSettings)) { Self.openLoginItems() }
            case .notInstalled, .failed:
                Button(L(.install), action: install)
            case .active, .needsReboot:
                EmptyView()
            }
        }
    }

    /// One-line card: icon, short text, pill button at the end (like the permission banner in CoPi / SoundPath).
    private func banner<A: View>(_ symbol: String, _ text: String, @ViewBuilder action: () -> A) -> some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(.orange).frame(width: 20)
                Text(text)
                    .font(.system(size: 12))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .leading)
                action().buttonStyle(PillButtonStyle())
            }
            .frame(minHeight: Metrics.controlSize)
        }
    }

    /// The banner only matters once something needs blocking; monitoring works without the filter.
    private var needsFilter: Bool {
        model.rules.values.contains { !$0.allowed || $0.quotaMB != nil } || model.limits.contains(where: \.enabled)
    }

    private var filterText: String { Self.filterText(filter) }

    static func filterText(_ filter: FilterController.Status) -> String {
        switch filter {
        case .notInstalled: L(.filterNotInstalled)
        case .waitingForApproval: L(.filterWaiting)
        case .needsReboot: L(.filterReboot)
        case .disabled: L(.filterDisabled)
        case .failed(let message): L(.filterFailed, message)
        case .active: ""
        }
    }

    /// Sistem Ayarları > Genel > Giriş Öğeleri ve Uzantılar.
    static func openLoginItems() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
    }

    private var showLocationCard: Bool {
        !model.network.locationAuthorized && [.auto, .marked].contains(ActivationMode(rawValue: mode))
    }

    private var locationCard: some View {
        banner("location.fill", L(.locationNeeded)) {
            Button(L(.allowShort)) { model.network.requestLocation() }
        }
    }

    // MARK: App list

    private var appList: some View {
        let rows = model.rows
        let maxToday = rows.map(\.today.total).max() ?? 0
        return Card {
            if rows.isEmpty {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down.circle")
                        .font(.system(size: 30)).foregroundStyle(.tertiary)
                    Text(L(.emptyTitle)).font(.system(size: 14, weight: .semibold))
                    Text(L(.emptyBody)).font(.system(size: 12)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(rows) { row in AppRowView(row: row, model: model, maxToday: maxToday) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

/// "↓ 12 MB  ↑ 3 MB" in the chosen language's number style.
struct UsageText: View {
    let inn: UInt64
    let out: UInt64
    var size: CGFloat = 11
    /// ↓ above ↑ instead of side by side, for narrow cards.
    var stacked = false
    var body: some View {
        (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1)) : AnyLayout(HStackLayout(spacing: 8))) {
            Label(L.bytes(inn), systemImage: "arrow.down")
            Label(L.bytes(out), systemImage: "arrow.up")
        }
        .labelStyle(CompactLabel())
        .font(.system(size: size).monospacedDigit())
    }
}

private struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon.font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            configuration.title
        }
    }
}
