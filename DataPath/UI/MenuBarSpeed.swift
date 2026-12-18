import AppKit

/// Settings > Monitoring > "Menu bar shows".
enum MenuBarDisplay: String, CaseIterable, Identifiable {
    static let defaultsKey = "menuBarDisplay"
    case speed, today, icon
    var id: String { rawValue }
    static var current: MenuBarDisplay { UserDefaults.standard.string(forKey: defaultsKey).flatMap(MenuBarDisplay.init(rawValue:)) ?? .speed }
}

/// The status item's content: live upload (top) and download (bottom) speed, drawn as an image of constant width so
/// the menu bar does not jump when digits change. Arrows and text both use `labelColor`, resolved when the image is
/// drawn, so they follow the menu bar.
enum MenuBarSpeed {
    struct State: Equatable {
        var mode: MenuBarDisplay = .speed
        var up: String = ""
        var down: String = ""
    }

    private static let font = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .medium)
    private static let arrowGap: CGFloat = 6

    /// What the status item shows now; the icon mode has no text, so it never redraws.
    @MainActor static func state(_ m: AppModel) -> State {
        switch MenuBarDisplay.current {
        case .speed: State(up: text(m.totalRate.out), down: text(m.totalRate.inn))
        case .today: State(mode: .today, up: L.bytes(m.todayTotals.out), down: L.bytes(m.todayTotals.inn))
        case .icon: State(mode: .icon)
        }
    }

    /// Menu bar only: "KB/s" with a capital K.
    @MainActor static func text(_ r: Double) -> String { L.rate(r).replacingOccurrences(of: "kB", with: "KB") }

    private static func arrow(_ name: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 8.5, weight: .bold))!
    }

    private static func width(of s: String) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: font]).width) }

    /// Wide enough for the widest realistic value ("88.8 MB/s") and for the given texts.
    @MainActor static func image(_ s: State) -> NSImage {
        if s.mode == .icon {
            let symbol = NSImage(systemSymbolName: "arrow.up.arrow.down", accessibilityDescription: nil)!
                .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))!
            symbol.isTemplate = true
            return symbol
        }
        let arrow: CGFloat = 9
        // Widest realistic value of the mode ("88.8 MB/s", "888 GB"), so the width stays constant while digits change.
        let reference = s.mode == .today ? L.bytes(888_000_000_000) : text(88_800_000)
        let textWidth = max(width(of: reference), width(of: s.up), width(of: s.down))
        let size = NSSize(width: 2 + arrow + arrowGap + textWidth + 2, height: 22)
        let tint = NSColor.labelColor
        let image = NSImage(size: size, flipped: false) { rect in
            let para = NSMutableParagraphStyle()
            para.alignment = .right
            let textRect = { (y: CGFloat) in NSRect(x: 2 + arrow + arrowGap, y: y, width: textWidth, height: 12) }
            for (i, line) in [("arrow.up.right", s.up), ("arrow.down.left", s.down)].enumerated() {
                let y: CGFloat = i == 0 ? 10.5 : 0
                let symbol = Self.arrow(line.0)
                let tinted = NSImage(size: symbol.size, flipped: false) { r in
                    symbol.draw(in: r); tint.set(); r.fill(using: .sourceAtop); return true
                }
                tinted.draw(in: NSRect(x: 2, y: y + (12 - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height))
                (line.1 as NSString).draw(in: textRect(y), withAttributes: [.font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: para])
            }
            return true
        }
        image.isTemplate = false
        return image
    }

    @MainActor static func accessibility(_ s: State, active: Bool) -> String {
        let state = ", " + (active ? L(.statusOn) : L(.statusOff))
        switch s.mode {
        case .speed: return L(.speedAccessibility, s.down, s.up) + state
        case .today: return L(.todayAccessibility, s.down, s.up) + state
        case .icon: return "DataPath" + state
        }
    }
}
