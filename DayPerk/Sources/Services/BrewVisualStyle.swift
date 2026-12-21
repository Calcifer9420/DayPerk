import AppKit
import SwiftUI

struct BrewVisualStyle: RawRepresentable, Hashable, Identifiable {
    let rawValue: String

    private init(bundled id: String) { rawValue = id }

    init?(rawValue: String) {
        guard BrewSkinRegistry.shared.contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    static let custom = Self(bundled: "custom")
    static let cyberpunk = Self(bundled: "cyberpunk")
    static let postImpressionism = Self(bundled: "monet")
    static let ink = Self(bundled: "ink")
    static let gothic = Self(bundled: "gothic")
    static let ukiyoe = Self(bundled: "ukiyoe")
    static let anime = Self(bundled: "anime")
    static let artDeco = Self(bundled: "artDeco")
    static let bauhaus = Self(bundled: "bauhaus")
    static let porcelain = Self(bundled: "porcelain")
    static let western = Self(bundled: "diner")
    static let cubism = Self(bundled: "artNouveau")
    static let persian = Self(bundled: "persian")

    static let allCases: [Self] = [.custom, .cyberpunk, .postImpressionism, .ink, .gothic, .ukiyoe, .anime, .artDeco, .bauhaus,
        .porcelain, .western, .cubism, .persian]
    static var registered: [Self] { allCases + BrewSkinRegistry.shared.remoteIdentifiers.map(Self.init(bundled:)) }
    static var presets: [Self] { registered.filter { !$0.skin.isCustomizable } }

    var id: String { self == .postImpressionism ? "vanGogh" : rawValue }
    var title: String { BrewSkinRegistry.shared.manifest(for: rawValue)?.localizedTitle ?? L10n.text("style.\(rawValue).title") }
    var detail: String { BrewSkinRegistry.shared.manifest(for: rawValue)?.localizedDetail ?? L10n.text("style.\(rawValue).detail") }
    var skin: any BrewSkin { BrewSkinRegistry.shared.skin(for: rawValue) }

    func palette(custom theme: BrewTheme = .cyan) -> BrewPalette { skin.palette(custom: theme) }
}

private struct BrewPaletteOverrideKey: EnvironmentKey {
    static let defaultValue: BrewPalette? = nil
}

private struct BrewVisualStyleOverrideKey: EnvironmentKey {
    static let defaultValue: BrewVisualStyle? = nil
}

extension EnvironmentValues {
    var brewVisualStyleOverride: BrewVisualStyle? {
        get { self[BrewVisualStyleOverrideKey.self] }
        set { self[BrewVisualStyleOverrideKey.self] = newValue }
    }

    var brewPaletteOverride: BrewPalette? {
        get { self[BrewPaletteOverrideKey.self] }
        set { self[BrewPaletteOverrideKey.self] = newValue }
    }
}

struct BrewPalette {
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

struct BrewContour: Shape {
    var style: BrewVisualStyle
    var radius: CGFloat = 8
    func path(in rect: CGRect) -> Path { style.skin.contourPath(in: rect, radius: radius) }
}

struct BrewPanelOutline: Shape {
    var style: BrewVisualStyle
    func path(in rect: CGRect) -> Path { style.skin.panelOutline(in: rect) }
}

struct BrewSurface: View {
    @ObservedObject var appearance: AppearanceSettings
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat = 12

    private var surfaceOpacity: Double {
        guard !reduceTransparency else { return 1 }
        if styleOverride == nil && appearance.usesBackgroundImage { return 0.78 }
        return (styleOverride ?? appearance.style).skin.surfaceOpacity(paletteOverridden: paletteOverride != nil)
    }

    var body: some View {
        let style = styleOverride ?? appearance.style, palette = paletteOverride ?? appearance.palette
        let skin = style.skin
        let shape = BrewContour(style: style, radius: radius)
        shape.fill(palette.surface.opacity(surfaceOpacity))
            .overlay {
                if !skin.isPlain {
                    if let strength = skin.surfaceTextureStrength { BrewMaterialTexture(style: style, palette: palette, strength: strength).clipShape(shape) }
                    shape.stroke(skin.surfaceStroke(palette), lineWidth: skin.borderWidth)
                    if skin.surfaceOrnament {
                        Canvas { context, size in
                            skin.drawSurfaceOrnament(in: context, size: size, palette: palette)
                        }.clipShape(shape).allowsHitTesting(false)
                    }
                    if skin.surfaceInnerStroke {
                        shape.stroke(palette.color.opacity(0.16), lineWidth: 0.6).padding(4)
                    }
                    if skin.surfaceSeal {
                        Rectangle().fill(palette.secondary.opacity(0.6)).frame(width: 24, height: 2)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(9)
                    }
                }
            }
            .shadow(color: skin.hasOffsetShadow ? palette.color.opacity(0.17) : .clear, radius: 0, x: 3, y: 3)
            .shadow(color: skin.hasDropShadow ? .black.opacity(0.16) : .clear, radius: 1.5, x: 2, y: 3)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewSidebarSurface: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var opacity = 0.92
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let skin = style.skin
        palette.sidebar.opacity(reduceTransparency ? 1 : skin.sidebarTintOpacity ?? opacity)
            .overlay {
                if skin.sidebarTexture {
                    BrewMaterialTexture(style: style, palette: palette, strength: 0.24)
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewDashboardSurface: View {
    enum Placement { case card, readout, estimate, heading }
    @ObservedObject var appearance: AppearanceSettings
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var placement: Placement = .card

    var body: some View {
        let style = styleOverride ?? appearance.style, palette = paletteOverride ?? appearance.palette
        let skin = style.skin
        Group {
            switch placement {
            case .heading:
                switch skin.dashboardHeading {
                case .plate:
                    BrewContour(style: style, radius: 5).fill(palette.surface.opacity(0.97))
                        .padding(.horizontal, -5).padding(.vertical, -2)
                case .material:
                    BrewDashboardMaterial(style: style, palette: palette, placement: .heading, reduceTransparency: reduceTransparency)
                        .padding(.horizontal, -5).padding(.vertical, -2)
                case .none:
                    EmptyView()
                }
            case .readout:
                EmptyView()
            case .estimate:
                if !skin.isPlain {
                    BrewDashboardMaterial(style: style, palette: palette, placement: .estimate, reduceTransparency: reduceTransparency)
                        .padding(.vertical, -8)
                }
            case .card:
                if skin.isPlain {
                    BrewSurface(appearance: appearance)
                } else {
                    BrewDashboardMaterial(style: style, palette: palette, placement: .card, reduceTransparency: reduceTransparency)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

}

struct BrewPanelTrim: View {
    @ObservedObject var appearance: AppearanceSettings
    var panel = false
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    var body: some View {
        GeometryReader { proxy in
            let style = styleOverride ?? appearance.style, p = paletteOverride ?? appearance.palette
            let skin = style.skin
            if !skin.isPlain {
                if skin.panelGlazeRim, panel {
                    BrewPanelOutline(style: style).stroke(LinearGradient(stops: [
                        .init(color: .white.opacity(0.96), location: 0),
                        .init(color: .white.opacity(0.48), location: 0.38),
                        .init(color: p.color.opacity(0.22), location: 1),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2).padding(1.2)
                }
                if skin.usesParchment { BrewParchmentEdge() }
                if skin.panelTrimOutline {
                    if panel {
                        BrewPanelOutline(style: style).stroke(skin.trimStroke(p), lineWidth: skin.borderWidth).padding(5)
                    } else {
                        BrewContour(style: style, radius: 18).stroke(skin.trimStroke(p), lineWidth: skin.borderWidth).padding(5)
                    }
                }
                Canvas { context, size in
                    skin.drawPanelTrim(in: &context, size: size, palette: p, panel: panel)
                }.frame(width: proxy.size.width, height: proxy.size.height)
                if let frame = skin.panelTrimFrame(p) { frame }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewStyleBackdrop: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var panel = true
    var artwork: PostImpressionistArtwork? = nil
    var inkOpacity: Double = 0.56
    var inkMountainScene = false
    var secondaryLevel = 0
    var body: some View {
        let skin = style.skin
        let readingArtwork = (!panel || secondaryLevel > 0) && skin.readsArtworkTone
        let lightTone: BrewArtworkTone = secondaryLevel > 0 ? .lightHelpReading : .lightReading
        let darkTone: BrewArtworkTone = secondaryLevel > 0 ? .darkHelpReading : .darkReading
        let tone: BrewArtworkTone = readingArtwork && !(secondaryLevel == 0 && skin.keepsOriginalWindowTone)
            ? (palette.isDark ? darkTone : lightTone) : .original
        ZStack {
            skin.backdrop(self, tone: tone)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
