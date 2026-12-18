import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

// First-launch tour, ported from CoPi's Onboarding.swift: icon colours, sliding pages, pill buttons.

/// Colours of the app icon: graphite, orange and cream.
private enum Brand {
    static let graphiteTop = Color(red: 0x2a / 255, green: 0x2d / 255, blue: 0x35 / 255)
    static let graphiteBottom = Color(red: 0x16 / 255, green: 0x18 / 255, blue: 0x1d / 255)
    static let orange = Color(red: 1, green: 0x6b / 255, blue: 0x3d / 255)
    static let cream = Color(red: 0xf4 / 255, green: 0xef / 255, blue: 0xe6 / 255)
}

/// Reads the live filter, location, notification and login-item state; `OnboardingView` itself takes plain values so it can be rendered offscreen.
struct OnboardingRoot: View {
    let model: AppModel
    let finish: () -> Void
    @State private var notify = UNAuthorizationStatus.notDetermined
    @State private var launch = SMAppService.mainApp.status == .enabled
    var body: some View {
        OnboardingView(filter: FilterController.shared.status, locationOn: model.network.locationAuthorized,
                       notificationsOn: notify == .authorized || notify == .provisional, launchOn: launch,
                       install: { FilterController.shared.install() },
                       allowLocation: { model.network.requestLocation() },
                       allowNotifications: { Alerts.requestPermission(current: notify) { notify = $0 } },
                       setLaunch: {
                           try? $0 ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                           launch = SMAppService.mainApp.status == .enabled
                       }, finish: finish)
            .onAppear { Alerts.authorization { notify = $0 } }
            // Granting happens in another window; look again whenever this one comes back to the front.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Alerts.authorization { notify = $0 }
                launch = SMAppService.mainApp.status == .enabled
            }
    }
}

struct OnboardingView: View {
    static let size = CGSize(width: 720, height: 540)
    nonisolated static let doneKey = "onboardingDone"

    let filter: FilterController.Status
    let locationOn: Bool
    let notificationsOn: Bool
    let launchOn: Bool
    let install: () -> Void
    let allowLocation: () -> Void
    let allowNotifications: () -> Void
    let setLaunch: (Bool) -> Void
    /// Called by "Get started" on the last page.
    let finish: () -> Void
    var startPage = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0
    @State private var movingForward = true

    private struct Page { let art: Art; let title: K; let body: K }
    private enum Art { case icon, modes, permissions }

    private let pages = [
        Page(art: .icon, title: .onbWelcomeTitle, body: .onbWelcomeBody),
        Page(art: .modes, title: .onbModesTitle, body: .onbModesBody),
        Page(art: .permissions, title: .onbPermTitle, body: .onbPermBody),
    ]

    private var lastPage: Int { pages.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                pageView(pages[page])
                    .id(page)
                    .transition(reduceMotion ? .opacity : .asymmetric(
                        insertion: .move(edge: movingForward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: movingForward ? .leading : .trailing).combined(with: .opacity)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { background }
        .ignoresSafeArea()  // the background runs under the transparent title bar
        .foregroundStyle(Brand.cream)
        .tint(Brand.orange)
        .onAppear { page = min(max(startPage, 0), lastPage) }
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Brand.graphiteTop, Brand.graphiteBottom], startPoint: .top, endPoint: .bottom)
            // The icon's faint dot grid.
            Canvas { context, size in
                for x in stride(from: 32.0, to: size.width, by: 48) {
                    for y in stride(from: 32.0, to: size.height, by: 48) {
                        context.fill(Path(ellipseIn: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)),
                                     with: .color(Brand.cream.opacity(0.06)))
                    }
                }
            }
        }
    }

    // MARK: Pages

    private func pageView(_ page: Page) -> some View {
        VStack(spacing: page.art == .permissions ? 16 : 22) {
            if page.art != .permissions { art(page.art).frame(height: 200) }
            VStack(spacing: 12) {
                Text(L(page.title)).font(.system(size: 32, weight: .semibold)).multilineTextAlignment(.center)
                Text(L(page.body))
                    .font(.system(size: 17))
                    .foregroundStyle(Brand.cream.opacity(0.65))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 480)
            }
            if page.art == .permissions { permissionRows }
        }
        .padding(.horizontal, 56)
    }

    /// One card, one row per permission: icon, title + what it is for, then Allow / Install or a live "Allowed".
    private var permissionRows: some View {
        VStack(spacing: 0) {
            permRow("location.fill", .onbLocationTitle, L(.permLocationSub), done: locationOn) {
                Button(L(.allowShort), action: allowLocation).buttonStyle(OnboardingPill(filled: false, compact: true))
            }
            divider
            permRow("bell.badge.fill", .notifications, L(.permNotifySub), done: notificationsOn) {
                Button(L(.allowShort), action: allowNotifications).buttonStyle(OnboardingPill(filled: false, compact: true))
            }
            divider
            permRow("lock.shield.fill", .filterRow, filterSub, done: filter == .active) { filterButton }
            divider
            permRow("power", .launchAtLogin, nil, done: false) {
                Toggle("", isOn: Binding(get: { launchOn }, set: setLaunch)).labelsHidden().toggleStyle(.switch)
            }
        }
        .padding(.horizontal, 18)
        .background(RoundedRectangle(cornerRadius: 23, style: .continuous).fill(Brand.cream.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(Brand.cream.opacity(0.14), lineWidth: 1))
        .frame(maxWidth: 520)
    }

    private var divider: some View { Rectangle().fill(Brand.cream.opacity(0.1)).frame(height: 1) }

    private var filterSub: String {
        switch filter {
        case .waitingForApproval: L(.filterWaiting)
        case .disabled: L(.filterDisabled)
        case .needsReboot: L(.filterReboot)
        default: L(.permFilterSub)
        }
    }

    @ViewBuilder private var filterButton: some View {
        switch filter {
        case .notInstalled, .failed:
            Button(L(.install), action: install).buttonStyle(OnboardingPill(filled: false, compact: true))
        case .waitingForApproval, .disabled:
            Button(L(.openSystemSettings)) { PanelView.openLoginItems() }.buttonStyle(OnboardingPill(filled: false, compact: true))
        default: EmptyView()
        }
    }

    private func permRow<Trailing: View>(_ symbol: String, _ title: K, _ sub: String?, done: Bool,
                                         @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).frame(width: 28)
                .foregroundStyle(Brand.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(title)).font(.system(size: 15, weight: .semibold))
                if let sub {
                    Text(sub).font(.system(size: 12.5)).foregroundStyle(Brand.cream.opacity(0.6)).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if done {
                Label(L(.permAllowed), systemImage: "checkmark.circle.fill")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Brand.orange)
            } else {
                trailing()
            }
        }
        .frame(minHeight: 58)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func art(_ art: Art) -> some View {
        switch art {
        case .icon: Image(nsImage: NSApp.applicationIconImage).resizable().scaledToFit().frame(width: 190, height: 190)
        case .modes: ModesArt()
        case .permissions: EmptyView()
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            Button(L(.onbBack)) { go(to: page - 1) }
                .buttonStyle(.plain)
                .font(.system(size: 15))
                .foregroundStyle(Brand.cream.opacity(0.65))
                .opacity(page == 0 ? 0 : 1)
                .disabled(page == 0)
                .frame(width: 140, alignment: .leading)
            Spacer()
            HStack(spacing: 8) {
                ForEach(0...lastPage, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Brand.orange : Brand.cream.opacity(0.22))
                        .frame(width: index == page ? 22 : 8, height: 8)
                }
            }
            .animation(.snappy(duration: 0.3), value: page)
            .accessibilityHidden(true)
            Spacer()
            Button(L(page == lastPage ? .onbDone : .onbNext)) {
                if page == lastPage { finish() } else { go(to: page + 1) }
            }
            .buttonStyle(OnboardingPill(filled: true))
            .keyboardShortcut(.defaultAction)
            .frame(width: 140, alignment: .trailing)
        }
        .padding(.horizontal, 36)
        .padding(.bottom, 30)
        .padding(.top, 8)
    }

    private func go(to target: Int) {
        guard (0...lastPage).contains(target) else { return }
        movingForward = target > page
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .snappy(duration: 0.35)) { page = target }
    }
}

// MARK: - Pieces

/// Orange pill (primary) or cream outline (secondary).
private struct OnboardingPill: ButtonStyle {
    let filled: Bool
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 14 : 16, weight: .semibold))
            .foregroundStyle(filled ? Brand.graphiteBottom : Brand.cream)
            .padding(.horizontal, compact ? 18 : 26)
            .padding(.vertical, compact ? 7 : 11)
            .background {
                if filled {
                    Capsule().fill(Brand.orange)
                } else {
                    // A large-radius RoundedRectangle is a capsule; Capsule().strokeBorder drew ticks at its
                    // left/right ends in offscreen renders.
                    RoundedRectangle(cornerRadius: 100, style: .circular)
                        .strokeBorder(Brand.cream.opacity(0.4), lineWidth: 1.5)
                }
            }
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Where DataPath works: phone hotspot and a marked Wi-Fi lit, home Wi-Fi dim.
private struct ModesArt: View {
    private let symbols = ["personalhotspot", "wifi", "house.fill"]

    var body: some View {
        HStack(spacing: 18) {
            ForEach(symbols.indices, id: \.self) { index in
                let on = index < 2
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Brand.cream.opacity(on ? 0.9 : 0.12))
                    .frame(width: 96, height: 96)
                    .overlay(Image(systemName: symbols[index]).font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(on ? Brand.graphiteBottom : Brand.cream.opacity(0.7)))
                    .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous)
                        .strokeBorder(on ? Brand.orange : .clear, lineWidth: 4).padding(-6))
            }
        }
    }
}
