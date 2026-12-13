import AppKit
import SwiftUI

struct ArtDecoSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0xE4C993, 0x102425, 0x193536, 0x142B2C, 0x799E95, dark: true)
    }
    var chartTreatment: WorkStatusChartTreatment { .deco }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let c = min(7, r, w / 8, h / 4)
        return Path(polygon: [CGPoint(x: x + c, y: y), CGPoint(x: x + w - c, y: y), CGPoint(x: x + w - c, y: y + c),
            CGPoint(x: x + w, y: y + c), CGPoint(x: x + w, y: y + h - c), CGPoint(x: x + w - c, y: y + h - c),
            CGPoint(x: x + w - c, y: y + h), CGPoint(x: x + c, y: y + h), CGPoint(x: x + c, y: y + h - c),
            CGPoint(x: x, y: y + h - c), CGPoint(x: x, y: y + c), CGPoint(x: x + c, y: y + c)])
    }

    var surfaceOrnament: Bool { true }
    var surfaceInnerStroke: Bool { true }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        BrewArchitecturalOrnaments.decoSurface(in: context, size: size, palette: palette)
    }

    var sidebarTintOpacity: Double? { 0.78 }

    var dashboardSheen: Double { 0.10 }
    var dashboardOrnament: BrewDashboardOrnament { .card }

    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        let w = size.width, h = size.height
        var path = Path()
        for inset in [CGFloat(10), 14] {
            path.move(to: CGPoint(x: inset, y: 28)); path.addLine(to: CGPoint(x: inset, y: inset))
            path.addLine(to: CGPoint(x: 52, y: inset))
            path.move(to: CGPoint(x: w - 52, y: h - inset)); path.addLine(to: CGPoint(x: w - inset, y: h - inset))
            path.addLine(to: CGPoint(x: w - inset, y: h - 28))
        }
        path.move(to: CGPoint(x: w / 2 - 12, y: 9)); path.addLine(to: CGPoint(x: w / 2, y: 14)); path.addLine(to: CGPoint(x: w / 2 + 12, y: 9))
        path.move(to: CGPoint(x: w / 2 - 12, y: h - 9)); path.addLine(to: CGPoint(x: w / 2, y: h - 14)); path.addLine(to: CGPoint(x: w / 2 + 12, y: h - 9))
        context.stroke(path, with: .color(p.color.opacity(0.58)), lineWidth: 1)
    }

    var readsArtworkTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel
        return AnyView(BrewCollectionPainting(name: level == 1 ? "ArtDecoPalmettes"
            : level > 1 ? "ArtDecoInlays" : backdrop.panel ? "ArtDecoFans" : "ArtDecoPalmettes", tone: tone,
            wash: backdrop.palette.canvas.opacity(level > 0 ? 0 : 0.12)))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 65) { $0.noise(2, 24, 151) * 0.38 + $0.vertical * 0.07 + $0.fine * 0.025 }
    var materialGrain: BrewMaterialGrain { .pinstripe }

    var buttonInnerStroke: Bool { true }

    var toggleArtwork: BrewToggleArtwork { .steppedRocker }

    var fieldAccentUsesButtonAccent: Bool { true }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        let inner = contourPath(in: box.insetBy(dx: 1.5, dy: 1.5), radius: 2)
        context.stroke(inner, with: .color(palette.color.opacity(0.55 * (1 - active))), lineWidth: 0.5)
        context.stroke(inner, with: .color(palette.onAccent.opacity(0.55 * active)), lineWidth: 0.5)
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        context.fill(Path(CGRect(x: 8.5 - phase * 7.5, y: 1, width: phase * 15, height: 15)), with: .color(color))
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        for index in -3 ... 3 {
            let angle = -.pi / 2 + Double(index) * 0.30
            let length = 5 + phase * 17
            var ray = Path()
            ray.move(to: CGPoint(x: 8.5 + cos(angle) * 8, y: 17 + sin(angle) * 8))
            ray.addLine(to: CGPoint(x: 8.5 + cos(angle) * length, y: 17 + sin(angle) * length))
            effect.stroke(ray, with: .color(accent.opacity(pulse * (index.isMultiple(of: 2) ? 0.9 : 0.65))), lineWidth: 0.9)
        }
        let frame = contourPath(in: CGRect(x: -1, y: -1, width: 19, height: 19), radius: 2)
        effect.stroke(frame.trimmedPath(from: 0, to: phase), with: .color(accent.opacity(pulse * 0.8)), lineWidth: 0.6)
    }

    var buttonAccent: BrewButtonAccentKind { .treatment }

    var goalCorners: Bool { true }
    var goalDoubleCorners: Bool { true }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette) {
        for x in [rect.minX + 3, rect.maxX - 3] {
            var facet = Path()
            facet.addLines([CGPoint(x: x, y: rect.midY - 2), CGPoint(x: x + 1.4, y: rect.midY), CGPoint(x: x, y: rect.midY + 2), CGPoint(x: x - 1.4, y: rect.midY)])
            facet.closeSubpath()
            context.fill(facet, with: .color(palette.color.opacity(0.55)))
        }
    }
    var goalTrack: BrewGoalTrackKind { .deco }

    var iconLineJoin: CGLineJoin { .miter }
    var iconAccent: BrewIconAccent { .inlay }
    var iconHandle: BrewIconHandle { .stepped }

    var collectionPaintings: (window: String, panel: String)? { ("ArtDecoPalmettes", "ArtDecoFans") }
    var helpPaintings: [String] { ["ArtDecoPalmettes", "ArtDecoInlays"] }
}
