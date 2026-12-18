import SwiftUI

@main
struct DataPathApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    // The UI is the status item + panel owned by AppDelegate; no windows here.
    var body: some Scene {
        Settings { EmptyView() }
    }
}

/// Own status item + panel instead of MenuBarExtra, which doesn't allow the panel's corner radius.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel.shared
    private var statusItem: NSStatusItem?
    private var windows: [AppWindow: NSWindow] = [:]
    /// Runs only while the Domains window is visible (started in `show`, stopped on close/minimise/quit).
    let connections = ConnectionMonitor()
    private var onboarding: NSWindow?
    private var appliedTheme: ThemeChoice?
    private var shownSpeed: MenuBarSpeed.State?
    private var signalSources: [DispatchSourceSignal] = []
    private lazy var panel = Panel(rootView: AnyView(Localized {
        PanelRoot(model: model) { [weak self] in self?.show($0) }
    }
    .background {
        PanelBackground()
            .clipShape(RoundedRectangle(cornerRadius: Metrics.panelRadius, style: .continuous))
    }))

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--render-screens"), i + 1 < args.count {
            ScreenRenderer.run(into: args[i + 1])  // offscreen screenshots, then exit
            return
        }
        // Unit tests load the app as host: no status item, no nettop, no filter calls.
        if NSClassFromString("XCTestCase") != nil { return }

        // One instance only: two writers corrupted usage.json. exit, not terminate: terminate would save a stale log.
        let me = ProcessInfo.processInfo.processIdentifier
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0.processIdentifier != me }) {
            exit(0)
        }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageOnly
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        statusItem = item
        updateStatusItem()
        // Live speed: once a second, redraw only when the text changed.
        let speedTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateStatusItem() }
        }
        RunLoop.main.add(speedTimer, forMode: .common)

        // SIGTERM/SIGINT: normal termination so applicationShouldTerminate stops nettop, flushes the log and lifts blocks.
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume()
            signalSources.append(src)
        }

        model.start()
        FilterController.shared.reactivateIfInstalled()
        Task { await UpdateChecker.shared.runAutomaticChecks() }
        HotKey.shared.action = { [weak self] in self?.togglePanel() }
        applyPreferences()
        if !UserDefaults.standard.bool(forKey: OnboardingView.doneKey) { showOnboarding() }
        // Settings writes to UserDefaults; apply what needs an AppKit side effect when it changes.
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                               queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPreferences() }
        }
    }

    /// Quit lifts all blocks: the saved filter config would otherwise keep apps blocked until DataPath runs again.
    /// saveToPreferences is async and not awaitable, so give it a short grace period before replying.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if NSClassFromString("XCTestCase") != nil { return .terminateNow }
        model.stop()
        connections.stop()
        FilterController.shared.apply(blocked: [], watched: [], blockAll: false, watchAll: false)
        let done = Timer(timeInterval: 0.7, repeats: false) { _ in NSApp.reply(toApplicationShouldTerminate: true) }
        RunLoop.main.add(done, forMode: .common)  // terminateLater spins the loop in a modal mode; GCD main blocks don't run there
        return .terminateLater
    }

    private func updateStatusItem() {
        let state = MenuBarSpeed.state(model)
        guard state != shownSpeed, let button = statusItem?.button else { return }
        shownSpeed = state
        button.image = MenuBarSpeed.image(state)
        button.setAccessibilityLabel(MenuBarSpeed.accessibility(state, active: model.isActive))
    }

    /// First-launch tour, set up like CoPi's: dark, fixed size, exactly centred. Closing it (or "Get started")
    /// marks it done; "Get started" then opens the panel to show where DataPath lives.
    private func showOnboarding() {
        let root = Localized {
            OnboardingRoot(model: model) { [weak self] in
                self?.onboarding?.close()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.togglePanel() }
            }
        }
        let hosting = NSHostingController(rootView: root)
        hosting.sizingOptions = []  // the window size is fixed below, not derived from the content
        let window = NSWindow(contentViewController: hosting)
        window.title = L(.onbWindow)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.setContentSize(OnboardingView.size)
        if let frame = NSScreen.main?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: frame.midX - window.frame.width / 2, y: frame.midY - window.frame.height / 2))
        }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window,
                                               queue: .main) { _ in
            UserDefaults.standard.set(true, forKey: OnboardingView.doneKey)
        }
        onboarding = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func applyPreferences() {
        updateStatusItem()  // menu bar display / speed units changed in Settings
        HotKey.shared.set(Shortcut.load())  // idempotent: skips an unchanged shortcut
        windows[.monitor]?.level = UserDefaults.standard.bool(forKey: MonitorView.onTopKey) ? .floating : .normal
        let theme = ThemeChoice.current
        if theme != appliedTheme {
            appliedTheme = theme
            NSApp.appearance = theme.nsAppearance
        }
    }

    @objc private func togglePanel() {
        if panel.isVisible { panel.close(); return }
        // The click on the icon may have just closed the panel by taking its focus; don't reopen it.
        if Date().timeIntervalSince(panel.autoClosedAt) < 0.35 { return }
        guard let button = statusItem?.button, let buttonWindow = button.window,
              let screen = buttonWindow.screen else { return }
        let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let size = panel.frame.size
        let visible = screen.visibleFrame
        let x = min(max(anchor.midX - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
        panel.setFrameOrigin(NSPoint(x: x, y: anchor.minY - size.height - 6))
        panel.makeKeyAndOrderFront(nil)
    }

    /// Settings, About, Reports and Live Monitor as ordinary windows; the title follows the language on each show.
    func show(_ kind: AppWindow) {
        panel.close()
        let window = windows[kind] ?? makeWindow(kind)
        windows[kind] = window
        window.title = switch kind {
        case .settings: L(.settingsTitle)
        case .about: L(.about)
        case .reports: L(.reports)
        case .monitor: L(.liveMonitor)
        case .domains: L(.domains)
        }
        window.level = kind == .monitor && UserDefaults.standard.bool(forKey: MonitorView.onTopKey) ? .floating : .normal
        if kind == .domains { connections.start() }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow(_ kind: AppWindow) -> NSWindow {
        let root: AnyView = switch kind {
        case .settings: AnyView(SettingsView(model: model) { [weak self] in self?.show($0) })
        case .about: AnyView(AboutView())
        case .reports: AnyView(ReportsRoot(model: model))
        case .monitor: AnyView(MonitorRoot(model: model))
        case .domains: AnyView(DomainsView(monitor: connections))
        }
        // Default hosting sizing, as in CoPi: `.preferredContentSize` loops in Update Constraints on the macOS 26+ SDK.
        let host = NSHostingController(rootView: Localized { root })
        let resizable = kind == .reports || kind == .monitor || kind == .domains
        if resizable { host.sizingOptions = [] }  // the user resizes these; the content only sets minimum sizes
        let window = NSWindow(contentViewController: host)
        window.styleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
        if resizable {
            let (minSize, size): (NSSize, NSSize) = switch kind {
            case .reports: (NSSize(width: 480, height: 600), NSSize(width: 520, height: 700))
            case .domains: (NSSize(width: 560, height: 420), NSSize(width: 680, height: 520))
            default: (NSSize(width: 400, height: 520), NSSize(width: 440, height: 600))
            }
            window.contentMinSize = minSize
            window.setContentSize(size)
        }
        window.isReleasedWhenClosed = false
        if kind == .domains {
            // nettop-based connection sampling runs only while the window is visible.
            let nc = NotificationCenter.default
            for name in [NSWindow.willCloseNotification, NSWindow.didMiniaturizeNotification] {
                nc.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.connections.stop() }
                }
            }
            nc.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.connections.start() }
            }
        }
        window.center()
        return window
    }
}

/// Transparent borderless panel; the rounded background comes from the SwiftUI root. Closes when it loses focus.
final class Panel: NSPanel {
    private(set) var autoClosedAt = Date.distantPast

    init(rootView: AnyView) {
        let host = NSHostingView(rootView: rootView)
        super.init(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        contentView = host
    }

    override var canBecomeKey: Bool { true }

    override func resignKey() {
        super.resignKey()
        guard isVisible else { return }
        autoClosedAt = Date()
        close()
    }
}

struct PanelBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
