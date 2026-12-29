import AppKit
import SwiftUI

struct PorcelainSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x234E7A, 0xF1F5F0, 0xF7F9F3, 0xE5EDE8, 0x607C91)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .porcelain }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        RoundedRectangle(cornerRadius: min(r * 1.8, rect.height * 0.43), style: .continuous).path(in: rect)
    }
    func panelOutline(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: 28, style: .continuous).path(in: rect)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.34
    }

    var sidebarTintOpacity: Double? { 0.72 }

    func dashboardOpacity(_ palette: BrewPalette) -> Double {
        0.34
    }
    var dashboardSheen: Double { 0.10 }

    var panelGlazeRim: Bool { true }

    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        AnyView(BrewPorcelainPatternScene(panel: backdrop.panel, secondaryLevel: backdrop.secondaryLevel))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 45) { $0.noise(6, 6, 211) * 0.40 + $0.fine * 0.09 }
    var materialGrain: BrewMaterialGrain { .glaze }

    func controlFillOpacity(_ palette: BrewPalette) -> Double {
        0.38
    }
    var glazedControls: Bool { true }
    var clickFeedback: BrewClickFeedbackKind? { .glazeCrack }

    var toggleArtwork: BrewToggleArtwork { .porcelainBowl }
    var toggleAnimationDuration: Double? { 0.38 }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        guard !panel else { return AnyView(palette.canvas.opacity(0.025)) }
        return AnyView(ZStack {
            palette.surface.opacity(0.035)
            LinearGradient(stops: [
                .init(color: palette.surface.opacity(0.20), location: 0.20),
                .init(color: palette.surface.opacity(0.08), location: 0.43),
                .init(color: .clear, location: 0.62),
            ], startPoint: .leading, endPoint: .trailing)
        })
    }

    func fieldShape(in rect: CGRect) -> Path {
        contourPath(in: rect, radius: 8)
    }
    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        context.fill(Path(ellipseIn: CGRect(x: 2, y: 1, width: min(25, w * 0.3), height: h * 0.6)),
            with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .clear]),
                center: CGPoint(x: 9, y: 3), startRadius: 0, endRadius: 16))
    }

    var checkboxRadius: CGFloat { 5 }
    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        context.fill(Path(ellipseIn: CGRect(x: 2, y: 1.5, width: 10, height: 7)),
            with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .clear]),
                center: CGPoint(x: 5, y: 3), startRadius: 0, endRadius: 8))
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        let radius = phase * 12
        context.fill(Path(ellipseIn: CGRect(x: 8.5 - radius, y: 8.5 - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        context.opacity *= phase; return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        let center = CGPoint(x: -2 + phase * 21, y: 3 + phase * 7)
        var glaze = effect
        glaze.clip(to: contourPath(in: CGRect(x: 1, y: 1, width: 15, height: 15), radius: 5))
        glaze.fill(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 11, width: 12, height: 22)),
            with: .radialGradient(Gradient(colors: [.white.opacity(pulse * 0.95), .white.opacity(pulse * 0.35), .clear]),
                center: center, startRadius: 0, endRadius: 9))
        for index in 0 ..< 4 {
            var petal = effect
            petal.translateBy(x: 16, y: 1)
            petal.rotate(by: .radians(Double(index) * .pi / 2 + phase * 0.3))
            let length = 1 + pulse * 3.5
            let leaf = Path { p in
                p.move(to: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: -length), control: CGPoint(x: -length * 0.65, y: -length * 0.6))
                p.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.65, y: -length * 0.6))
            }
            petal.stroke(leaf, with: .color(accent.opacity(pulse * 0.8)), lineWidth: 0.8)
        }
    }

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        let center = CGPoint(x: w * 0.3, y: h * 0.26)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            Gradient(colors: [.white.opacity(pressed ? 0.22 : 0.58), palette.secondary.opacity(0.06), .clear]),
            center: center, startRadius: 0, endRadius: max(18, min(w, h) * 0.85)))
        var glaze = Path()
        glaze.move(to: CGPoint(x: 3, y: h * 0.60))
        glaze.addQuadCurve(to: CGPoint(x: w * 0.26, y: 2), control: CGPoint(x: 1, y: 2))
        context.stroke(glaze, with: .color(.white.opacity(pressed ? 0.36 : 0.78)),
            style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        var reflected = Path()
        reflected.move(to: CGPoint(x: w - 3, y: h * 0.4))
        reflected.addQuadCurve(to: CGPoint(x: w * 0.75, y: h - 2), control: CGPoint(x: w - 1, y: h - 2))
        context.stroke(reflected, with: .color(palette.secondary.opacity(0.26)),
            style: StrokeStyle(lineWidth: 0.6, lineCap: .round))
    }

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double {
        0.08
    }

    var goalSheen: Bool { true }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette) {
        let highlight = CGRect(x: rect.minX + 5, y: rect.minY + 1.5, width: max(0, rect.width - 10), height: 1)
        context.fill(Path(roundedRect: highlight, cornerRadius: 1), with: .color(.white.opacity(0.72)))
    }
    var goalTrack: BrewGoalTrackKind { .glaze }

    var iconLineWidth: CGFloat { 1.15 }
    var iconGripCap: CGLineCap { .round }
    var iconTrashRadius: CGFloat { 3.3 }
    var iconCurvedSlots: Bool { true }

    func prepareProceduralArtwork() -> Bool {
        BrewPorcelainPatternScene.prepareArtwork(); return true
    }
    var helpPaintings: [String] { ["ChinesePorcelainRiver"] }
    var helpPaintingTone: BrewArtworkTone? { .original }
}
