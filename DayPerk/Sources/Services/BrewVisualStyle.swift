import AppKit
import SwiftUI

enum BrewVisualStyle: String, CaseIterable, Identifiable {
    case custom, cyberpunk
    case postImpressionism = "monet"
    case ink, gothic, ukiyoe, anime, artDeco, bauhaus, porcelain
    case western = "diner"
    case cubism = "artNouveau"
    case persian
    var id: String { self == .postImpressionism ? "vanGogh" : rawValue }
    static var presets: [Self] { allCases.filter { $0 != .custom } }
    var title: String { L10n.text("style.\(rawValue).title") }
    var detail: String { L10n.text("style.\(rawValue).detail") }
    var fontDesign: Font.Design {
        switch self {
        case .postImpressionism, .ink, .gothic, .ukiyoe, .porcelain, .persian, .western: .serif
        case .cyberpunk: .monospaced
        case .anime: .rounded
        default: .default
        }
    }
    var borderWidth: CGFloat { self == .anime ? 1.8 : self == .bauhaus ? 1.2 : 1 }
    var hasOffsetShadow: Bool { self == .anime }
    var chartTreatment: WorkStatusChartTreatment {
        switch self {
        case .custom: .plain
        case .cyberpunk: .neon
        case .postImpressionism: .impasto
        case .ink: .ink
        case .gothic: .stainedGlass
        case .ukiyoe: .woodblock
        case .anime: .cel
        case .artDeco: .deco
        case .bauhaus: .geometric
        case .porcelain: .porcelain
        case .western: .leather
        case .cubism: .collage
        case .persian: .ornamental
        }
    }

    func palette(custom theme: BrewTheme = .cyan) -> BrewPalette {
        switch self {
        case .custom: BrewPalette(accent: theme.nsColor, canvas: theme.canvasNSColor,
            surface: theme.nsColor.blended(withFraction: 0.81, of: .black)!,
            sidebar: theme.nsColor.blended(withFraction: 0.76, of: .black)!, secondary: theme.nsColor, dark: true)
        case .cyberpunk: BrewPalette(0x59E4D8, 0x08141F, 0x102432, 0x0A1B2A, 0xE778BD, dark: true)
        case .postImpressionism: BrewPalette(0xB8B4EE, 0x141D42, 0x222D56, 0x182345, 0x8DA8C8, dark: true)
        case .ink: BrewPalette(0x272923, 0xFAFAF7, 0xFFFFFF, 0xF2F3F0, 0xA34332)
        case .gothic: BrewPalette(0xE7C58D, 0x141828, 0x20283A, 0x181E2D, 0x8CAED5, dark: true)
        case .ukiyoe: BrewPalette(0x294F6D, 0xF2EBDD, 0xFFF8E9, 0xE4DCCB, 0x407C9B)
        case .anime: BrewPalette(0x15365B, 0xFFF4D9, 0xFFFFF7, 0xE6EAFB, 0xE5675B)
        case .artDeco: BrewPalette(0xE4C993, 0x102425, 0x193536, 0x142B2C, 0x799E95, dark: true)
        case .bauhaus: BrewPalette(0xC52E24, 0xF4F1E8, 0xFAF8F0, 0xEAE7DE, 0x2045A6)
        case .porcelain: BrewPalette(0x234E7A, 0xF1F5F0, 0xF7F9F3, 0xE5EDE8, 0x607C91)
        case .western: BrewPalette(0x704124, 0xE9D8B8, 0xFFF4E1, 0xE2CDAA, 0x93633B)
        case .cubism: BrewPalette(0x69392C, 0xD5C6AD, 0xFFF8E6, 0xE5DCC6, 0x53624D)
        case .persian: BrewPalette(0xE9C779, 0x0B2A45, 0x133B57, 0x0A263C, 0x3ABFBA, dark: true)
        }
    }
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
    func path(in rect: CGRect) -> Path {
        let r = min(radius, min(rect.width, rect.height) / 2)
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        switch style {
        case .cyberpunk:
            let c = min(8, r)
            return polygon([CGPoint(x: x + c, y: y), CGPoint(x: x + w, y: y), CGPoint(x: x + w, y: y + h - c),
                CGPoint(x: x + w - c, y: y + h), CGPoint(x: x, y: y + h), CGPoint(x: x, y: y + c)])
        case .gothic:
            return BrewGothicControlShape().path(in: rect)
        case .artDeco:
            let c = min(7, r, w / 8, h / 4)
            return polygon([CGPoint(x: x + c, y: y), CGPoint(x: x + w - c, y: y), CGPoint(x: x + w - c, y: y + c),
                CGPoint(x: x + w, y: y + c), CGPoint(x: x + w, y: y + h - c), CGPoint(x: x + w - c, y: y + h - c),
                CGPoint(x: x + w - c, y: y + h), CGPoint(x: x + c, y: y + h), CGPoint(x: x + c, y: y + h - c),
                CGPoint(x: x, y: y + h - c), CGPoint(x: x, y: y + c), CGPoint(x: x + c, y: y + c)])
        case .anime:
            return RoundedRectangle(cornerRadius: min(4, r), style: .continuous).path(in: rect)
        case .bauhaus: return Path(rect)
        case .ink:
            return RoundedRectangle(cornerRadius: min(2, r), style: .continuous).path(in: rect)
        case .ukiyoe:
            let c = min(4, r)
            var p = Path(); p.move(to: CGPoint(x: x + c, y: y))
            p.addLine(to: CGPoint(x: x + w - c, y: y))
            p.addQuadCurve(to: CGPoint(x: x + w, y: y + c), control: CGPoint(x: x + w - c, y: y + c))
            p.addLine(to: CGPoint(x: x + w, y: y + h - c))
            p.addQuadCurve(to: CGPoint(x: x + w - c, y: y + h), control: CGPoint(x: x + w - c, y: y + h - c))
            p.addLine(to: CGPoint(x: x + c, y: y + h))
            p.addQuadCurve(to: CGPoint(x: x, y: y + h - c), control: CGPoint(x: x + c, y: y + h - c))
            p.addLine(to: CGPoint(x: x, y: y + c))
            p.addQuadCurve(to: CGPoint(x: x + c, y: y), control: CGPoint(x: x + c, y: y + c))
            p.closeSubpath(); return p
        case .postImpressionism:
            return UnevenRoundedRectangle(topLeadingRadius: r * 1.45, bottomLeadingRadius: r * 0.9,
                bottomTrailingRadius: r * 1.3, topTrailingRadius: r).path(in: rect)
        case .porcelain: return RoundedRectangle(cornerRadius: min(r * 1.8, h * 0.43), style: .continuous).path(in: rect)
        case .western: return BrewWesternControlShape(radius: r).path(in: rect)
        case .cubism:
            let c = min(11, h * 0.23, w * 0.14)
            return polygon([CGPoint(x: x + c, y: y), CGPoint(x: x + w - c * 0.35, y: y),
                CGPoint(x: x + w, y: y + c * 0.55),
                CGPoint(x: x + w, y: y + h - c), CGPoint(x: x + w - c, y: y + h),
                CGPoint(x: x, y: y + h), CGPoint(x: x, y: y + c)])
        case .persian:
            let c = min(r * 0.8, h * 0.24)
            return polygon([CGPoint(x: x + c, y: y), CGPoint(x: x + w - c, y: y),
                CGPoint(x: x + w, y: y + c), CGPoint(x: x + w, y: y + h - c),
                CGPoint(x: x + w - c, y: y + h), CGPoint(x: x + c, y: y + h),
                CGPoint(x: x, y: y + h - c), CGPoint(x: x, y: y + c)])
        case .custom: return RoundedRectangle(cornerRadius: r).path(in: rect)
        }
    }
    private func polygon(_ points: [CGPoint]) -> Path {
        var p = Path(); guard let first = points.first else { return p }
        p.move(to: first); points.dropFirst().forEach { p.addLine(to: $0) }; p.closeSubpath(); return p
    }
}

struct BrewPanelOutline: Shape {
    var style: BrewVisualStyle
    func path(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        switch style {
        case .gothic: return BrewGothicWindowShape().path(in: rect)
        case .ink:
            return BrewContour(style: .ink, radius: 2).path(in: rect)
        case .postImpressionism:
            return UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 10,
                bottomTrailingRadius: 26, topTrailingRadius: 12).path(in: rect)
        case .ukiyoe:
            return BrewParchmentOutline().path(in: rect)
        case .porcelain: return RoundedRectangle(cornerRadius: 28, style: .continuous).path(in: rect)
        case .western: return BrewWesternWindowShape().path(in: rect)
        case .cubism:
            let c = min(24, w * 0.055, h * 0.055)
            return Path { path in
                path.move(to: CGPoint(x: x + c, y: y))
                path.addLine(to: CGPoint(x: x + w - c * 0.5, y: y))
                path.addLine(to: CGPoint(x: x + w, y: y + c * 0.6))
                path.addLine(to: CGPoint(x: x + w, y: y + h - c * 1.1))
                path.addLine(to: CGPoint(x: x + w - c * 0.85, y: y + h))
                path.addLine(to: CGPoint(x: x, y: y + h))
                path.addLine(to: CGPoint(x: x, y: y + c))
                path.closeSubpath()
            }
        default: return BrewContour(style: style, radius: style == .custom ? 12 : 18).path(in: rect)
        }
    }
}

struct BrewSurface: View {
    @ObservedObject var appearance: AppearanceSettings
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat = 12

    private var surfaceOpacity: Double {
        guard !reduceTransparency else { return 1 }
        switch styleOverride ?? appearance.style {
        case .postImpressionism: return paletteOverride == nil ? 0.90 : 0.82
        case .ink: return 0.64
        case .bauhaus: return 0.92
        case .anime: return 0.28
        case .cubism: return 0.94
        case .western: return 0.42
        case .porcelain: return 0.34
        case .ukiyoe: return 0.88
        default: return styleOverride == nil && appearance.usesBackgroundImage ? 0.78 : 0.94
        }
    }

    var body: some View {
        let style = styleOverride ?? appearance.style, palette = paletteOverride ?? appearance.palette
        let shape = BrewContour(style: style, radius: radius)
        shape.fill(palette.surface.opacity(surfaceOpacity))
            .overlay {
                if style != .custom {
                    if style != .postImpressionism { BrewMaterialTexture(style: style, palette: palette, strength: style == .western ? 0.45 : style == .anime ? 0.16 : 1).clipShape(shape) }
                    shape.stroke(style == .ink ? palette.color.opacity(0.62) : style == .bauhaus ? .black.opacity(0.22) : palette.border, lineWidth: style.borderWidth)
                    if [.gothic, .artDeco, .cubism].contains(style) {
                        Canvas { context, size in
                            BrewArchitecturalOrnaments.surface(style, in: context, size: size, palette: palette)
                        }.clipShape(shape).allowsHitTesting(false)
                    }
                    if [.cyberpunk, .anime, .western].contains(style) {
                        Canvas { context, size in
                            BrewPopOrnaments.surface(style, in: context, size: size, palette: palette)
                        }.clipShape(shape).allowsHitTesting(false)
                    }
                    if [.artDeco, .western].contains(style) {
                        shape.stroke(palette.color.opacity(0.16), lineWidth: 0.6).padding(4)
                    }
                    if style == .ukiyoe {
                        Rectangle().fill(palette.secondary.opacity(0.6)).frame(width: 24, height: 2)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading).padding(9)
                    }
                }
            }
            .shadow(color: style.hasOffsetShadow ? palette.color.opacity(0.17) : .clear, radius: 0, x: 3, y: 3)
            .shadow(color: style == .cubism ? .black.opacity(0.16) : .clear, radius: 1.5, x: 2, y: 3)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewSidebarSurface: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var opacity = 0.92
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var tintOpacity: Double {
        switch style {
        case .custom: opacity
        case .cyberpunk: 0.80
        case .postImpressionism: 0.76
        case .ink: 0.74
        case .gothic, .artDeco, .persian: 0.78
        case .ukiyoe: 0.52
        case .anime: 0.54
        case .bauhaus, .cubism: 0.68
        case .porcelain: 0.72
        case .western: 0.74
        }
    }

    var body: some View {
        palette.sidebar.opacity(reduceTransparency ? 1 : tintOpacity)
            .overlay {
                if ![.anime, .postImpressionism].contains(style) {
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
        Group {
            switch placement {
            case .heading:
                if style == .cubism {
                    BrewContour(style: .cubism, radius: 5).fill(palette.surface.opacity(0.97))
                        .padding(.horizontal, -5).padding(.vertical, -2)
                } else if style == .western {
                    BrewDashboardMaterial(style: style, palette: palette, placement: .heading, reduceTransparency: reduceTransparency)
                        .padding(.horizontal, -5).padding(.vertical, -2)
                }
            case .readout:
                EmptyView()
            case .estimate:
                if style != .custom {
                    BrewDashboardMaterial(style: style, palette: palette, placement: .estimate, reduceTransparency: reduceTransparency)
                        .padding(.vertical, -8)
                }
            case .card:
                if style == .custom {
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
            if style != .custom {
                if style == .porcelain, panel {
                    BrewPanelOutline(style: style).stroke(LinearGradient(stops: [
                        .init(color: .white.opacity(0.96), location: 0),
                        .init(color: .white.opacity(0.48), location: 0.38),
                        .init(color: p.color.opacity(0.22), location: 1),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2).padding(1.2)
                }
                if style == .ukiyoe { BrewParchmentEdge() }
                if style != .ink && style != .gothic && style != .ukiyoe && style != .cubism {
                    if panel {
                        BrewPanelOutline(style: style).stroke(style == .bauhaus ? .black.opacity(0.60) : p.border, lineWidth: style.borderWidth).padding(5)
                    } else {
                        BrewContour(style: style, radius: 18).stroke(style == .bauhaus ? .black.opacity(0.60) : p.border, lineWidth: style.borderWidth).padding(5)
                    }
                }
                Canvas { context, size in
                    var path = Path()
                    let w = size.width, h = size.height
                    switch style {
                    case .postImpressionism:
                        if panel {
                            context.stroke(BrewPanelOutline(style: style).path(in: CGRect(x: 10, y: 10, width: w - 20, height: h - 20)),
                                with: .color(p.secondary.opacity(0.36)), lineWidth: 1.4)
                        }
                    case .ink:
                        if panel {
                            for y in [CGFloat(8), h - 8] {
                                path.move(to: CGPoint(x: 8, y: y)); path.addLine(to: CGPoint(x: w - 8, y: y))
                            }
                        }
                    case .gothic:
                        for x in [CGFloat(13), w - 13] {
                            path.move(to: CGPoint(x: x - 5, y: 32)); path.addLine(to: CGPoint(x: x, y: 9))
                            path.addLine(to: CGPoint(x: x + 5, y: 32)); path.addLine(to: CGPoint(x: x, y: 24)); path.closeSubpath()
                            path.move(to: CGPoint(x: x, y: 38)); path.addLine(to: CGPoint(x: x, y: h - 18))
                        }
                        path.move(to: CGPoint(x: w / 2 - 19, y: 12)); path.addQuadCurve(to: CGPoint(x: w / 2, y: 6), control: CGPoint(x: w / 2 - 6, y: 12))
                        path.addQuadCurve(to: CGPoint(x: w / 2 + 19, y: 12), control: CGPoint(x: w / 2 + 6, y: 12))
                    case .artDeco:
                        for inset in [CGFloat(10), 14] {
                            path.move(to: CGPoint(x: inset, y: 28)); path.addLine(to: CGPoint(x: inset, y: inset))
                            path.addLine(to: CGPoint(x: 52, y: inset))
                            path.move(to: CGPoint(x: w - 52, y: h - inset)); path.addLine(to: CGPoint(x: w - inset, y: h - inset))
                            path.addLine(to: CGPoint(x: w - inset, y: h - 28))
                        }
                        path.move(to: CGPoint(x: w / 2 - 12, y: 9)); path.addLine(to: CGPoint(x: w / 2, y: 14)); path.addLine(to: CGPoint(x: w / 2 + 12, y: 9))
                        path.move(to: CGPoint(x: w / 2 - 12, y: h - 9)); path.addLine(to: CGPoint(x: w / 2, y: h - 14)); path.addLine(to: CGPoint(x: w / 2 + 12, y: h - 9))
                    case .cyberpunk:
                        BrewPopOrnaments.cyberpunkTrim(context: context, size: size, palette: p)
                    case .anime:
                        BrewPopOrnaments.animeTrim(context: context, size: size, palette: p)
                    case .bauhaus:
                        context.fill(Path(CGRect(x: 0, y: 0, width: w * 0.32, height: 5)), with: .color(p.color))
                        context.fill(Path(CGRect(x: w - 5, y: h * 0.74, width: 5, height: h * 0.26)), with: .color(p.secondary))
                    case .western:
                        BrewWesternOrnaments.trim(context: context, size: size, palette: p)
                    case .cubism:
                        BrewArchitecturalOrnaments.cubistFrame(in: context, size: size, palette: p)
                    case .persian:
                        BrewPopOrnaments.persianTrim(context: context, size: size, palette: p)
                    case .porcelain:
                        BrewEasternOrnaments.trim(style, context: &context, size: size, palette: p)
                    default: break
                    }
                    context.stroke(path, with: .color(p.color.opacity(0.58)), lineWidth: 1)
                }.frame(width: proxy.size.width, height: proxy.size.height)
                if style == .gothic { BrewGothicWindowFrame(color: p.color) }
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
        let readingArtwork = (!panel || secondaryLevel > 0)
            && [.postImpressionism, .ukiyoe, .anime, .artDeco, .bauhaus, .western, .cubism, .persian].contains(style)
        let lightTone: BrewArtworkTone = secondaryLevel > 0 ? .lightHelpReading : .lightReading
        let darkTone: BrewArtworkTone = secondaryLevel > 0 ? .darkHelpReading : .darkReading
        let tone: BrewArtworkTone = readingArtwork && !(secondaryLevel == 0 && [.anime, .cubism, .western, .ukiyoe].contains(style))
            ? (palette.isDark ? darkTone : lightTone) : .original
        ZStack {
            switch style {
            case .custom:
                EmptyView()
            case .cyberpunk:
                Canvas { context, size in
                    BrewPopOrnaments.cyberpunk(context: context, size: size, palette: palette)
                }
            case .ink:
                BrewInkScene(inkOpacity: inkOpacity, mountainScene: inkMountainScene, secondaryLevel: secondaryLevel)
                Canvas { context, size in
                    BrewEasternOrnaments.ink(&context, size: size, palette: palette)
                }
            case .postImpressionism:
                BrewStarryNightScene(artwork: artwork ?? (secondaryLevel == 1 ? .rhoneNight
                    : secondaryLevel > 1 ? .countryRoadNight : panel ? .starryNight : .countryRoadNight), tone: tone)
            case .ukiyoe:
                BrewCollectionPainting(name: secondaryLevel == 1 ? "FujiClearMorning"
                    : secondaryLevel > 1 ? "FujiLakeMisaka" : "GreatWave", tone: tone,
                    crop: BackgroundCrop(x: panel ? 0.46 : 0.5, y: 0.5),
                    wash: palette.canvas.opacity(secondaryLevel > 0 ? 0 : panel ? 0.05 : 0.16))
            case .cubism:
                BrewCollectionPainting(name: secondaryLevel > 1 ? "CubistCheckerboard"
                    : panel && secondaryLevel == 0 ? "CubistHarlequin" : "CubistStillLife", tone: tone,
                    wash: .clear)
            case .porcelain:
                BrewPorcelainPatternScene(panel: panel, secondaryLevel: secondaryLevel)
            case .anime:
                BrewCollectionPainting(name: secondaryLevel == 1 ? "AnimeMeadow"
                    : secondaryLevel > 1 ? "AnimeLavender" : (panel ? AnimeArtwork.panel.rawValue : AnimeArtwork.window.rawValue), tone: tone,
                    wash: .white.opacity(secondaryLevel > 0 ? 0 : 0.04))
            case .bauhaus:
                BrewBauhausScene(panel: panel, level: secondaryLevel)
            case .western:
                BrewWesternScene(artwork: secondaryLevel > 1 ? .showdown
                    : secondaryLevel == 1 ? .desertTrail : panel ? .frontierTown : .desertTrail, tone: tone)
            case .persian:
                BrewPersianPatternScene(panel: panel, tone: tone)
            case .gothic:
                BrewCollectionPainting(name: secondaryLevel == 1 ? "GothicLeadlightSecondary"
                    : secondaryLevel > 1 ? "GothicLeadlightTertiary" : "GothicLeadlightPanel",
                    tone: secondaryLevel > 0 ? .darkHelpReading : .original,
                    wash: palette.canvas.opacity(secondaryLevel > 0 ? 0 : 0.16))
            case .artDeco:
                BrewCollectionPainting(name: secondaryLevel == 1 ? "ArtDecoPalmettes"
                    : secondaryLevel > 1 ? "ArtDecoInlays" : panel ? "ArtDecoFans" : "ArtDecoPalmettes", tone: tone,
                    wash: palette.canvas.opacity(secondaryLevel > 0 ? 0 : 0.12))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
