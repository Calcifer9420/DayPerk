import AppKit
import SwiftUI

struct UkiyoeSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x294F6D, 0xF2EBDD, 0xFFF8E9, 0xE4DCCB, 0x407C9B)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .woodblock }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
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
    }
    func panelOutline(in rect: CGRect) -> Path {
        BrewParchmentOutline().path(in: rect)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.88
    }
    var surfaceSeal: Bool { true }

    var sidebarTintOpacity: Double? { 0.52 }

    var usesParchment: Bool { true }
    var panelTrimOutline: Bool { false }

    var readsArtworkTone: Bool { true }
    var keepsOriginalWindowTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel, panel = backdrop.panel
        return AnyView(BrewCollectionPainting(name: level == 1 ? "FujiClearMorning"
            : level > 1 ? "FujiLakeMisaka" : "GreatWave", tone: tone,
            crop: BackgroundCrop(x: panel ? 0.46 : 0.5, y: 0.5),
            wash: backdrop.palette.canvas.opacity(level > 0 ? 0 : panel ? 0.05 : 0.16)))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 32, washi: true) { $0.noise(24, 24, 79) * 0.72 + $0.fine * 0.08 + $0.rough * 0.30 }
    var materialGrain: BrewMaterialGrain { .fibers(BrewFiberGrain(opacity: 0.10, tint: Color(red: 0.48, green: 0.35, blue: 0.18))) }

    var toggleArtwork: BrewToggleArtwork { .fan }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let h = size.height
        let fold = Path { p in
            p.move(to: CGPoint(x: 2, y: h - 7)); p.addLine(to: CGPoint(x: 7, y: h - 2))
            p.addLine(to: CGPoint(x: 2, y: h - 2)); p.closeSubpath()
        }
        context.fill(fold, with: .color(palette.color.opacity(0.28)))
    }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        let edge = contourPath(in: box.insetBy(dx: 1.3, dy: 1.3), radius: 2)
        context.stroke(edge, with: .color(palette.surface.opacity(0.5)), lineWidth: 0.45)
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        let wave = Path { p in
            p.move(to: CGPoint(x: 0, y: 18)); p.addLine(to: CGPoint(x: 0, y: 18 - phase * 20))
            p.addCurve(to: CGPoint(x: 18, y: 18 - phase * 20), control1: CGPoint(x: 6, y: 14 - phase * 20), control2: CGPoint(x: 12, y: 22 - phase * 20))
            p.addLine(to: CGPoint(x: 18, y: 18)); p.closeSubpath()
        }
        context.fill(wave, with: .color(color))
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        context.opacity *= phase; return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        let spread = 0.14 + phase * 1.20
        let center = CGPoint(x: 8.5, y: 16.5)
        var fan = Path()
        fan.move(to: center)
        fan.addArc(center: center, radius: 18,
            startAngle: .radians(-.pi / 2 - spread), endAngle: .radians(-.pi / 2 + spread), clockwise: false)
        fan.closeSubpath()
        effect.fill(fan, with: .color(palette.secondary.opacity(pulse * 0.5)))
        for index in -3 ... 3 {
            let angle = -.pi / 2 + Double(index) * spread / 3
            var rib = Path()
            rib.move(to: center)
            rib.addLine(to: CGPoint(x: center.x + cos(angle) * 18, y: center.y + sin(angle) * 18))
            effect.stroke(rib, with: .color(accent.opacity(pulse * 0.85)), lineWidth: 0.75)
        }
    }

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        let side = min(7, min(w, h) * 0.23), x = w - 3, y = h - 3
        let fold = Path(polygon: [CGPoint(x: x - side, y: y), CGPoint(x: x, y: y - side), CGPoint(x: x, y: y)])
        var paper = context
        paper.addFilter(.shadow(color: palette.color.opacity(0.16), radius: 0.5, x: -0.4, y: -0.3))
        paper.fill(fold, with: .color(palette.surface.opacity(pressed ? 0.62 : 0.94)))
        context.stroke(fold, with: .color(color.opacity(0.24)), lineWidth: 0.45)
    }

    var goalTrack: BrewGoalTrackKind { .woodblock }

    var iconLineWidth: CGFloat { 1.5 }

    var collectionPaintings: (window: String, panel: String)? { ("GreatWave", "GreatWave") }
    var helpPaintings: [String] { ["FujiClearMorning", "FujiLakeMisaka"] }

    var labelHalo: Bool { true }
    var legibility: BrewLegibility { .halo }
}
