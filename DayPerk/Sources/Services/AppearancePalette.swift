import AppKit
import SwiftUI

struct AppearancePalette {
    let nsColor: NSColor
    let canvasNSColor: NSColor
    let surfaceNSColor: NSColor
    let sidebarNSColor: NSColor
    let secondaryNSColor: NSColor
    let isDark: Bool
    var color: Color { Color(nsColor: nsColor) }
    var canvas: Color { Color(nsColor: canvasNSColor) }
    var surface: Color { Color(nsColor: surfaceNSColor) }
    var sidebar: Color { Color(nsColor: sidebarNSColor) }
    var secondary: Color { Color(nsColor: secondaryNSColor) }
    var border: Color { color.opacity(isDark ? 0.3 : 0.28) }
    var onAccent: Color { isDark ? Color(nsColor: canvasNSColor) : .white }
    var success: Color { semantic(0x18743E, dark: .green) }
    var danger: Color { semantic(0xB52E38, dark: .red) }
    var rest: Color { semantic(0x11756A, dark: .mint) }
    var holiday: Color { success }
    var makeup: Color { semantic(0x9C500E, dark: .orange) }
    var leave: Color { semantic(0x146C8A, dark: .cyan) }
    var compensatory: Color { semantic(0x783D9E, dark: .purple) }
    var muted: Color { isDark ? .white.opacity(0.22) : .black.opacity(0.13) }
    var scheme: ColorScheme { isDark ? .dark : .light }
    var appKitAppearance: NSAppearance? { NSAppearance(named: isDark ? .darkAqua : .aqua) }

    private func semantic(_ hex: UInt32, dark: Color) -> Color {
        isDark ? dark : Color(.sRGB, red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }

    init(theme: BrewTheme) {
        self.init(accent: theme.nsColor, canvas: theme.canvasNSColor,
            surface: theme.nsColor.blended(withFraction: 0.81, of: .black)!,
            sidebar: theme.nsColor.blended(withFraction: 0.76, of: .black)!, secondary: theme.nsColor, dark: true)
    }

    init(accent: NSColor, canvas: NSColor, surface: NSColor, sidebar: NSColor, secondary: NSColor, dark: Bool) {
        nsColor = accent; canvasNSColor = canvas; surfaceNSColor = surface
        sidebarNSColor = sidebar; secondaryNSColor = secondary; isDark = dark
    }
    init(_ accent: UInt32, _ canvas: UInt32, _ surface: UInt32, _ sidebar: UInt32, _ secondary: UInt32, dark: Bool = false) {
        func color(_ hex: UInt32) -> NSColor {
            NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        self.init(accent: color(accent), canvas: color(canvas), surface: color(surface), sidebar: color(sidebar), secondary: color(secondary), dark: dark)
    }
}

private struct AppearancePaletteOverrideKey: EnvironmentKey {
    static let defaultValue: AppearancePalette? = nil
}

extension EnvironmentValues {
    var brewPaletteOverride: AppearancePalette? {
        get { self[AppearancePaletteOverrideKey.self] }
        set { self[AppearancePaletteOverrideKey.self] = newValue }
    }
}
