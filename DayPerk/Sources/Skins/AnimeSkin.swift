import AppKit
import SwiftUI

struct AnimeSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x15365B, 0xFFF4D9, 0xFFFFF7, 0xE6EAFB, 0xE5675B)
    }
    var fontDesign: Font.Design { .rounded }
    var borderWidth: CGFloat { 1.8 }
    var hasOffsetShadow: Bool { true }
    var chartTreatment: WorkStatusChartTreatment { .cel }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        RoundedRectangle(cornerRadius: min(4, r), style: .continuous).path(in: rect)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.28
    }
    var surfaceTextureStrength: Double? { 0.16 }
    var surfaceOrnament: Bool { true }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        guard size.width >= 36, size.height >= 22 else { return }
        BrewPopOrnaments.animeSurface(context: context, size: size, palette: palette)
    }

    var sidebarTintOpacity: Double? { 0.54 }
    var sidebarTexture: Bool { false }

    var dashboardUsesPlainContour: Bool { true }
    func dashboardOpacity(_ palette: BrewPalette) -> Double {
        0.28
    }

    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        BrewPopOrnaments.animeTrim(context: context, size: size, palette: p)
    }

    var readsArtworkTone: Bool { true }
    var keepsOriginalWindowTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel
        return AnyView(BrewCollectionPainting(name: level == 1 ? "AnimeMeadow"
            : level > 1 ? "AnimeLavender" : (backdrop.panel ? AnimeArtwork.panel.rawValue : AnimeArtwork.window.rawValue), tone: tone,
            wash: .white.opacity(level > 0 ? 0 : 0.04)))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 65) { $0.horizontal * 0.12 + $0.vertical * 0.12 + $0.fine * 0.15 + $0.noise(4, 4, 43) * 0.32 }
    var materialGrain: BrewMaterialGrain { .fibers(BrewFiberGrain(opacity: 0.12, lineWidth: 0.45)) }
    var materialOpacity: Double { 0.55 }

    func controlFillOpacity(_ palette: BrewPalette) -> Double {
        0.30
    }
    var springyControls: Bool { true }

    var toggleArtwork: BrewToggleArtwork { .pinwheel }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        panel ? AnyView(palette.canvas.opacity(0.025)) : AnyView(palette.surface.opacity(0.035))
    }
    func backgroundTextureStrength(panel: Bool) -> Double? {
        nil
    }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        var edge = Path()
        edge.move(to: CGPoint(x: 2, y: h - 3)); edge.addQuadCurve(to: CGPoint(x: w - 2, y: h - 3),
            control: CGPoint(x: w * 0.5, y: h - 1))
        context.stroke(edge, with: .color(palette.color.opacity(0.28)), lineWidth: 1.5)
    }

    var checkboxStrokeWidth: CGFloat { 1.3 }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        let scale = 0.65 + min(1, phase * 1.5) * 0.35
        context.translateBy(x: 8.5, y: 8.5); context.scaleBy(x: scale, y: scale); context.translateBy(x: -8.5, y: -8.5)
        context.opacity *= min(1, phase * 2); return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        for (center, delay) in [(CGPoint(x: 16, y: 1), 0.0), (CGPoint(x: 0, y: 16), 0.22)] {
            let strength = sin(min(1, max(0, (phase - delay) / (1 - delay))) * .pi)
            let radius = strength * 3
            let star = Path { p in
                p.move(to: CGPoint(x: center.x, y: center.y - radius))
                p.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: center)
                p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: center)
                p.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: center)
                p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: center)
            }
            effect.fill(star, with: .color(accent.opacity(strength)))
            effect.stroke(star, with: .color(palette.secondary.opacity(strength * 0.9)), lineWidth: 0.6)
        }
        effect.stroke(Path(ellipseIn: CGRect(x: -0.5, y: -0.5, width: 18, height: 18)),
            with: .color(palette.secondary.opacity(pulse * 0.4)), lineWidth: 1)
    }

    var buttonAccent: BrewButtonAccentKind { .none }

    var goalTrack: BrewGoalTrackKind { .sky }

    var iconLineWidth: CGFloat { 1.7 }
    var iconGripWidth: CGFloat { 2 }
    var iconGripCap: CGLineCap { .round }

    var collectionPaintings: (window: String, panel: String)? { (AnimeArtwork.window.rawValue, AnimeArtwork.panel.rawValue) }
    var helpPaintings: [String] { ["AnimeMeadow", "AnimeLavender"] }

    var statusHalo: Bool { true }

    var previewChromeSky: Bool { true }
}
