import AppKit
import Carbon.HIToolbox
import SwiftUI

// Global show/hide shortcut, ported from CoPi's Shortcut.swift.

struct Shortcut: Codable, Equatable {
    static let defaultsKey = "shortcut"

    var keyCode: UInt32
    var modifiers: UInt32  // Carbon modifier mask
    var display: String

    init(keyCode: UInt32, modifiers: UInt32, display: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.display = display
    }

    init?(json: String) {
        guard !json.isEmpty, let data = json.data(using: .utf8),
              let value = try? JSONDecoder().decode(Shortcut.self, from: data) else { return nil }
        self = value
    }

    static func load() -> Shortcut? {
        Shortcut(json: UserDefaults.standard.string(forKey: defaultsKey) ?? "")
    }

    var json: String { (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "" }
}

private func hotKeyCallback(_: EventHandlerCallRef?, _ event: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    DispatchQueue.main.async { MainActor.assumeIsolated { HotKey.shared.action?() } }
    return noErr
}

/// One system-wide hot key (Carbon `RegisterEventHotKey`, needs no Accessibility permission).
@MainActor
final class HotKey {
    static let shared = HotKey()

    var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var current: Shortcut?
    private var handlerInstalled = false

    /// Registers `shortcut`, replacing the previous one; nil removes it.
    func set(_ shortcut: Shortcut?) {
        guard shortcut != current else { return }
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        current = nil
        guard let shortcut else { return }
        if !handlerInstalled {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), hotKeyCallback, 1, &spec, nil, nil)
            handlerInstalled = true
        }
        let id = EventHotKeyID(signature: OSType(0x4474_5068), id: 1)  // 'DtPh'
        // Fails silently when another app already owns the combination.
        guard RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr
        else { return }
        current = shortcut
    }
}

/// Click-to-record shortcut field (needs at least one of ⌘ ⌃ ⌥). Delete clears, Esc cancels.
struct ShortcutRecorder: View {
    @Binding var json: String
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button { recording ? stop() : start() } label: {
            Text(recording ? L(.typeShortcut) : (Shortcut(json: json)?.display ?? L(.recordShortcut)))
                .frame(minWidth: 110)
        }
        .buttonStyle(.bordered)
        .tint(recording ? .accentColor : nil)
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { event in
            // Any click ends recording so key presses are never swallowed for long.
            if event.type != .keyDown { MainActor.assumeIsolated { stop() }; return event }
            MainActor.assumeIsolated {
                switch Int(event.keyCode) {
                case kVK_Escape: stop()
                case kVK_Delete: json = ""; stop()
                default:
                    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    guard flags.contains(.command) || flags.contains(.control) || flags.contains(.option) else { return }
                    var carbon: UInt32 = 0
                    var symbols = ""
                    if flags.contains(.control) { carbon |= UInt32(controlKey); symbols += "⌃" }
                    if flags.contains(.option) { carbon |= UInt32(optionKey); symbols += "⌥" }
                    if flags.contains(.shift) { carbon |= UInt32(shiftKey); symbols += "⇧" }
                    if flags.contains(.command) { carbon |= UInt32(cmdKey); symbols += "⌘" }
                    let key = Int(event.keyCode) == kVK_Space ? "Space" : (event.charactersIgnoringModifiers ?? "").uppercased()
                    json = Shortcut(keyCode: UInt32(event.keyCode), modifiers: carbon, display: symbols + key).json
                    stop()
                }
            }
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
