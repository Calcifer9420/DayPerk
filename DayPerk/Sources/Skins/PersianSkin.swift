import AppKit
import SwiftUI

struct PersianSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0xE9C779, 0x0B2A45, 0x133B57, 0x0A263C, 0x3ABFBA, dark: true)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .ornamental }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let c = min(r * 0.8, h * 0.24)
        return Path(polygon: [CGPoint(x: x + c, y: y), CGPoint(x: x + w - c, y: y),
            CGPoint(x: x + w, y: y + c), CGPoint(x: x + w, y: y + h - c),
            CGPoint(x: x + w - c, y: y + h), CGPoint(x: x + c, y: y + h),
            CGPoint(x: x, y: y + h - c), CGPoint(x: x, y: y + c)])
    }

    var sidebarTintOpacity: Double? { 0.78 }

    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        BrewPopOrnaments.persianTrim(context: context, size: size, palette: p)
    }

    var readsArtworkTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        AnyView(BrewPersianPatternScene(panel: backdrop.panel, tone: tone))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief, opacity: 0.16) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 65) { sin(Double($0.x - $0.y) * .pi / 3) * 0.19 + $0.horizontal * 0.12 + $0.vertical * 0.07 + $0.fine * 0.07 }
    var materialGrain: BrewMaterialGrain { .weave(spacing: 3.6, warp: 0.025, weft: 0.035, brushstrokes: false) }

    var buttonInnerStroke: Bool { true }

    var toggleArtwork: BrewToggleArtwork { .oilLamp }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let box = CGRect(x: 2, y: 2, width: size.width - 4, height: size.height - 4)
        context.stroke(fieldShape(in: box), with: .color(palette.secondary.opacity(0.45)), lineWidth: 0.7)
    }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        context.stroke(contourPath(in: box.insetBy(dx: 1.5, dy: 1.5), radius: 2),
            with: .color(palette.secondary.opacity(0.7)), lineWidth: 0.65)
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        for i in 0 ..< 4 {
            let amount = min(1, max(0, phase * 1.8 - Double(i) * 0.24))
            let x = i.isMultiple(of: 2) ? 1.0 : 8.5, y = i < 2 ? 1.0 : 8.5
            context.fill(Path(CGRect(x: x, y: y, width: 7.5 * amount, height: 7.5)), with: .color(color))
        }
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        context.opacity *= phase; return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        for index in 0 ..< 8 {
            var petal = effect
            petal.translateBy(x: 8.5, y: 8.5)
            petal.rotate(by: .radians(Double(index) * .pi / 4))
            let length = 4 + phase * 11
            let leaf = Path { p in
                p.move(to: CGPoint(x: 0, y: -5))
                p.addQuadCurve(to: CGPoint(x: 0, y: -length), control: CGPoint(x: -2, y: -length * 0.7))
                p.addQuadCurve(to: CGPoint(x: 0, y: -5), control: CGPoint(x: 2, y: -length * 0.7))
            }
            petal.fill(leaf, with: .color((index.isMultiple(of: 2) ? accent : palette.secondary).opacity(pulse * 0.85)))
        }
    }

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        let x = w - 6.2, y = 6.2, radius = min(3.4, min(w, h) * 0.12)
        let tile = Path(polygon: [CGPoint(x: x, y: y - radius), CGPoint(x: x + radius, y: y),
            CGPoint(x: x, y: y + radius), CGPoint(x: x - radius, y: y)])
        context.fill(tile, with: .linearGradient(Gradient(colors: [palette.secondary.opacity(0.65), color.opacity(0.24)]),
            startPoint: CGPoint(x: x - radius, y: y - radius), endPoint: CGPoint(x: x + radius, y: y + radius)))
        context.stroke(tile, with: .color(palette.surface.opacity(0.5)), lineWidth: 0.5)
    }

    var goalCorners: Bool { true }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette) {
        for x in [rect.minX + 3, rect.maxX - 3] {
            var facet = Path()
            facet.addLines([CGPoint(x: x, y: rect.midY - 2), CGPoint(x: x + 1.4, y: rect.midY), CGPoint(x: x, y: rect.midY + 2), CGPoint(x: x - 1.4, y: rect.midY)])
            facet.closeSubpath()
            context.fill(facet, with: .color(palette.color.opacity(0.55)))
        }
    }
    var goalTrack: BrewGoalTrackKind { .mosaic }

    var iconLineWidth: CGFloat { 1.15 }
    var iconAccent: BrewIconAccent { .inlay }
    var iconHandle: BrewIconHandle { .arch }

    func prepareProceduralArtwork() -> Bool {
        BrewPersianPatternScene.prepareArtwork(); return true
    }
}
