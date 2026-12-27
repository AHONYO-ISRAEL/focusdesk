import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Centralized appearance preferences persisted locally and shared across windows.
@MainActor @Observable final class AppearanceSettings {
    static let shared = AppearanceSettings()

    static let themeModeKey = "appearanceMode"
    static let accentHexKey = "accentHex"
    static let gradientsEnabledKey = "focusdeck.appearance.gradientsEnabled"
    static let reduceTransparencyKey = "focusdeck.appearance.reduceTransparency"

    private let defaults = UserDefaults.standard

    var themeMode: ThemeMode {
        didSet { defaults.set(themeMode.rawValue, forKey: Self.themeModeKey) }
    }

    var accentHex: String {
        didSet { defaults.set(accentHex, forKey: Self.accentHexKey) }
    }

    var gradientsEnabled: Bool {
        didSet { defaults.set(gradientsEnabled, forKey: Self.gradientsEnabledKey) }
    }

    var reduceTransparency: Bool {
        didSet { defaults.set(reduceTransparency, forKey: Self.reduceTransparencyKey) }
    }

    var accentColor: Color {
        Color(hex: accentHex)
    }

    static let presetAccents: [(name: String, hex: String)] = [
        ("Purple", "#A78BFA"),
        ("Blue", "#60A5FA"),
        ("Cyan", "#22D3EE"),
        ("Teal", "#5EEAD4"),
        ("Green", "#4ADE80"),
        ("Orange", "#FB923C"),
        ("Pink", "#F472B6"),
        ("Red", "#F87171"),
    ]

    private init() {
        let rawTheme = defaults.string(forKey: Self.themeModeKey) ?? ThemeMode.system.rawValue
        self.themeMode = ThemeMode(rawValue: rawTheme) ?? .system
        self.accentHex = defaults.string(forKey: Self.accentHexKey) ?? "#A78BFA"
        self.gradientsEnabled = defaults.object(forKey: Self.gradientsEnabledKey) as? Bool ?? true
        self.reduceTransparency = defaults.bool(forKey: Self.reduceTransparencyKey)
    }

    func setAccent(from color: Color) {
        if let hex = color.toHexString() {
            accentHex = hex
        }
    }
}

extension Color {
    func toHexString() -> String? {
        #if os(macOS)
        guard let nsColor = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = Int(round(nsColor.redComponent * 255))
        let g = Int(round(nsColor.greenComponent * 255))
        let b = Int(round(nsColor.blueComponent * 255))
        return String(format: "#%02X%02X%02X", max(0, min(255, r)), max(0, min(255, g)), max(0, min(255, b)))
        #else
        return nil
        #endif
    }
}
