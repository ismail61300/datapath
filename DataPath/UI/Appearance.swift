import AppKit
import SwiftUI

// Theme and accent colour, as in SoundPath's Settings → Appearance.

enum ThemeChoice: String, CaseIterable, Identifiable {
    static let defaultsKey = "appearance"
    case system, light, dark
    var id: String { rawValue }

    static var current: ThemeChoice {
        ThemeChoice(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }

    var title: K {
        switch self {
        case .system: .matchSystem
        case .light: .themeLight
        case .dark: .themeDark
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    static let defaultsKey = "accent"
    case system, blue, purple, pink, red, orange, yellow, green, graphite
    var id: String { rawValue }

    /// `nil` = follow the system accent colour.
    var color: Color? {
        switch self {
        case .system: nil
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .graphite: .gray
        }
    }

    var title: K {
        switch self {
        case .system: .matchSystem
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .graphite: .graphite
        }
    }
}

/// Applies the accent choice; every window root goes through `Localized`, which uses it.
struct AccentTint: ViewModifier {
    @AppStorage(AccentChoice.defaultsKey) private var accent = AccentChoice.system.rawValue
    func body(content: Content) -> some View {
        content.tint(AccentChoice(rawValue: accent)?.color)
    }
}
