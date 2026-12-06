import SwiftUI
import UIKit

/// The colour palette the reader picks on Profile. It tints the whole app: the Today feed's
/// backdrop, the tab bar and buttons, the monthly grid on Progress, the boards on Chapters
/// and the wrap.
enum AppTheme: String, CaseIterable, Identifiable {
    case nude, cocoa, fadedJade, deepSea, seafoam, graphite

    static let storageKey = "scriptori.theme"
    static let `default` = AppTheme.nude

    var id: String { rawValue }

    var name: String {
        switch self {
        case .nude: "Nude"
        case .cocoa: "Cocoa"
        case .fadedJade: "Faded Jade"
        case .deepSea: "Deep Sea"
        case .seafoam: "Seafoam"
        case .graphite: "Graphite"
        }
    }

    /// The palette as it was given, for the picker on Profile.
    var swatches: [Color] {
        switch self {
        case .nude: [0xEDE9E3, 0xE7D7C9, 0xD4B2A7, 0xCDC6C3, 0xA38F85].map { Color(hex: $0) }
        case .cocoa: [0x7A3B22, 0x55241A, 0x8F5E3A, 0xC0AA98].map { Color(hex: $0) }
        case .fadedJade: [0xD5B8B0, 0xA4BEBF, 0x729086, 0x457373].map { Color(hex: $0) }
        case .deepSea: [0x4E8FA3, 0x2A6F80, 0x153F4E, 0x121816].map { Color(hex: $0) }
        case .seafoam: [0xFFFFFF, 0x8ED9C6, 0x76B4A4, 0x4FA38B, 0x3F7B6C].map { Color(hex: $0) }
        case .graphite: [0x595959, 0x7F7F7F, 0xA5A5A5, 0xCCCCCC, 0xF2F2F2].map { Color(hex: $0) }
        }
    }

    /// Four shades from faint to deep, for "a little" to "a lot" on the monthly grid.
    private var rampHex: [UInt32] {
        switch self {
        case .nude: [0xE7D7C9, 0xD4B2A7, 0xA38F85, 0x6F5A50]
        case .cocoa: [0xC0AA98, 0x8F5E3A, 0x7A3B22, 0x55241A]
        case .fadedJade: [0xA4BEBF, 0x729086, 0x457373, 0x2E5252]
        case .deepSea: [0x9CC4D1, 0x4E8FA3, 0x2A6F80, 0x153F4E]
        case .seafoam: [0x8ED9C6, 0x76B4A4, 0x4FA38B, 0x3F7B6C]
        case .graphite: [0xCCCCCC, 0xA5A5A5, 0x7F7F7F, 0x595959]
        }
    }

    /// Shades for intensity levels 1–4. In dark mode the order flips, so more reads brighter.
    var ramp: [Color] {
        let hex = rampHex
        return hex.indices.map { index in
            Color(UIColor { traits in
                let pick = traits.userInterfaceStyle == .dark ? hex[hex.count - 1 - index] : hex[index]
                return UIColor(Color(hex: pick))
            })
        }
    }

    /// Buttons, selected tabs and icons on the system-styled screens.
    var tint: Color {
        let (light, dark): (UInt32, UInt32) = switch self {
        case .nude: (0x8C7468, 0xD4B2A7)
        case .cocoa: (0x7A3B22, 0xC0AA98)
        case .fadedJade: (0x457373, 0xA4BEBF)
        case .deepSea: (0x2A6F80, 0x6FB1C5)
        case .seafoam: (0x3F7B6C, 0x8ED9C6)
        case .graphite: (0x4A4A4A, 0xCCCCCC)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }

    /// The page colour behind lists and boards.
    var background: Color {
        let (light, dark): (UInt32, UInt32) = switch self {
        case .nude: (0xF6F2EE, 0x1C1917)
        case .cocoa: (0xF5EFEA, 0x1B1411)
        case .fadedJade: (0xF2F2EF, 0x131A1A)
        case .deepSea: (0xEEF3F5, 0x0E1518)
        case .seafoam: (0xF0F7F5, 0x101917)
        case .graphite: (0xF4F4F4, 0x141414)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }

    /// Cards sitting on `background`.
    var surface: Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.07) : UIColor.white.withAlphaComponent(0.85)
        })
    }

    /// The Today feed's backdrop and everything that sits on it (reflection, completion, share
    /// card). Every palette has a light and a dark version, picked by light or dark mode.
    var palette: Palette {
        // (light top, middle, bottom, accent), (dark top, middle, bottom, accent)
        let (light, dark): ([UInt32], [UInt32]) = switch self {
        case .nude: ([0xF4EFEA, 0xE7D7C9, 0xD4B2A7, 0x8C6A5C], [0x1C1917, 0x3A2F2A, 0x6F5A50, 0xE7D7C9])
        case .cocoa: ([0xF5EFEA, 0xE6D6C8, 0xC0AA98, 0x7A3B22], [0x3A170F, 0x55241A, 0x8F5E3A, 0xE8CDB5])
        case .fadedJade: ([0xF2F2EF, 0xDCE6E4, 0xA4BEBF, 0x457373], [0x223B3B, 0x457373, 0x729086, 0xF0D8D0])
        case .deepSea: ([0xEEF3F5, 0xCFE2E8, 0x9CC4D1, 0x2A6F80], [0x121816, 0x153F4E, 0x2A6F80, 0xA8D4E0])
        case .seafoam: ([0xF0F7F5, 0xD3EEE6, 0x8ED9C6, 0x3F7B6C], [0x264F45, 0x3F7B6C, 0x4FA38B, 0xD2F3EA])
        case .graphite: ([0xF4F4F4, 0xE2E2E2, 0xCCCCCC, 0x4A4A4A], [0x262626, 0x4A4A4A, 0x7F7F7F, 0xF2F2F2])
        }
        return Palette(
            id: rawValue,
            colors: (0..<3).map { Color(light: light[$0], dark: dark[$0]) },
            accent: Color(light: light[3], dark: dark[3]),
            isAdaptive: true
        )
    }

    /// Two shades for a cover tile, chosen from the palette by `seed` so each book keeps its own.
    func coverColors(seed: String) -> (colors: [Color], foreground: Color) {
        let hex = rampHex
        let index = seed.unicodeScalars.reduce(0) { $0 &+ Int($1.value) } % (hex.count - 1)
        let top = Color(hex: hex[index + 1])
        let bottom = Color(hex: hex[index])
        // The lightest pairing gets dark text; the rest read in white.
        let foreground: Color = index == 0 && self != .deepSea ? Color(hex: 0x2A2320) : .white
        return ([top, bottom], foreground)
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue = AppTheme.default
}

extension EnvironmentValues {
    var appTheme: AppTheme {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}

extension View {
    /// The theme's page colour behind a List or ScrollView.
    func themedBackground(_ theme: AppTheme) -> some View {
        scrollContentBackground(.hidden)
            .background(theme.background.ignoresSafeArea())
    }
}

/// Light or dark mode for the whole app, or follow the system setting.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "scriptori.appearance"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// The override for `preferredColorScheme`; nil follows the system.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
