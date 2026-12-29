import AppKit
import SwiftUI

struct WesternSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x704124, 0xE9D8B8, 0xFFF4E1, 0xE2CDAA, 0x93633B)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .leather }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        BrewWesternControlShape(radius: r).path(in: rect)
    }
    func panelOutline(in rect: CGRect) -> Path {
        BrewWesternWindowShape().path(in: rect)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.42
    }
    var surfaceTextureStrength: Double? { 0.45 }
    var surfaceOrnament: Bool { true }
    var surfaceInnerStroke: Bool { true }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        guard size.width >= 36, size.height >= 22 else { return }
        BrewWesternOrnaments.surface(context: context, size: size, palette: palette)
    }

    var sidebarTintOpacity: Double? { 0.74 }

    var dashboardHeading: BrewDashboardHeading { .material }
    func dashboardBase(_ palette: BrewPalette) -> Color {
        Color(nsColor: palette.surfaceNSColor.blended(withFraction: 0.14, of: NSColor(palette.secondary)) ?? palette.surfaceNSColor)
    }
    func dashboardOpacity(_ palette: BrewPalette) -> Double {
        0.42
    }
    var dashboardOrnament: BrewDashboardOrnament { .card }

    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        BrewWesternOrnaments.trim(context: context, size: size, palette: p)
    }

    var readsArtworkTone: Bool { true }
    var keepsOriginalWindowTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel
        return AnyView(BrewWesternScene(artwork: level > 1 ? .showdown
            : level == 1 ? .desertTrail : backdrop.panel ? .frontierTown : .desertTrail, tone: tone))
    }

    var materialRelief: BrewMaterialRelief? { .leather(Self.relief) }
    private static let relief = BrewMaterialRelief.leatherImage()
    var materialGrain: BrewMaterialGrain { .leather }

    func controlFillOpacity(_ palette: BrewPalette) -> Double {
        0.38
    }
    var buttonInnerStroke: Bool { true }

    var toggleArtwork: BrewToggleArtwork { .saloon }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        nil
    }
    func backgroundTextureStrength(panel: Bool) -> Double? {
        0.30
    }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let h = size.height
        let box = CGRect(x: 2, y: 2, width: size.width - 4, height: h - 4)
        context.stroke(fieldShape(in: box),
            with: .linearGradient(Gradient(colors: [.black.opacity(0.2), palette.surface.opacity(0.5)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)), lineWidth: 1)
    }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        context.stroke(contour.offsetBy(dx: 0, dy: 0.7), with: .color(.black.opacity(0.14)), lineWidth: 0.7)
        let inner = contourPath(in: box.insetBy(dx: 1.6, dy: 1.6), radius: 2)
        context.stroke(inner, with: .color(palette.color.opacity(0.35 * (1 - active))), lineWidth: 0.55)
        context.stroke(inner, with: .color(palette.surface.opacity(0.35 * active)), lineWidth: 0.55)
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        let box = CGRect(x: 1, y: 1, width: 15, height: 15)
        context.opacity *= min(1, phase * 2)
        context.fill(Path(box.insetBy(dx: (1 - phase) * 3, dy: (1 - phase) * 3)), with: .color(color))
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        let scale = 1 + (1 - phase) * 0.35
        context.translateBy(x: 8.5, y: 8.5); context.scaleBy(x: scale, y: scale); context.translateBy(x: -8.5, y: -8.5)
        context.opacity *= min(1, phase * 2); return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        let inset = -2 + phase * 3
        let stamp = contourPath(in: CGRect(x: inset, y: inset, width: 17 - inset * 2, height: 17 - inset * 2), radius: 2)
        effect.stroke(stamp.offsetBy(dx: 0, dy: 0.6), with: .color(.black.opacity(pulse * 0.3)), lineWidth: 1.4)
        effect.stroke(stamp, with: .color(accent.opacity(pulse * 0.9)), lineWidth: 0.8)
    }

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        let outer = contourPath(in: CGRect(x: 1.5, y: 1.5, width: w - 3, height: h - 3))
        let inner = contourPath(in: CGRect(x: 3.2, y: 3.2, width: w - 6.4, height: h - 6.4))
        var edge = Path(); edge.addPath(outer); edge.addPath(inner)
        context.fill(edge, with: .linearGradient(Gradient(colors: [Color.black.opacity(pressed ? 0.20 : 0.11),
            palette.surface.opacity(pressed ? 0.05 : 0.18)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)),
            style: FillStyle(eoFill: true))
    }

    var goalCorners: Bool { true }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette) {
        let inset = rect.insetBy(dx: 2, dy: 2)
        context.stroke(Path(roundedRect: inset, cornerRadius: 3), with: .color(palette.color.opacity(0.38)), style: StrokeStyle(lineWidth: 0.6, dash: [1.5, 2.5]))
    }
    var goalTrack: BrewGoalTrackKind { .leather }

    var iconLineWidth: CGFloat { 1.5 }
    var iconAccent: BrewIconAccent { .rivets }

    var collectionPaintings: (window: String, panel: String)? { ("WesternDesertTrail", "WesternFrontierTown") }
    var helpPaintings: [String] { [WesternArtwork.desertTrail.rawValue, WesternArtwork.showdown.rawValue] }

    var labelHalo: Bool { true }
    var legibility: BrewLegibility { .halo }
    var trackingBacking: BrewTrackingBacking { .material }

    var previewChromeTexture: Double? { 0.22 }
}
