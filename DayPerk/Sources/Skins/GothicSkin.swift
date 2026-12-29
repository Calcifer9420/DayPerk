import AppKit
import SwiftUI

struct GothicSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0xE7C58D, 0x141828, 0x20283A, 0x181E2D, 0x8CAED5, dark: true)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .stainedGlass }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        BrewGothicControlShape().path(in: rect)
    }
    func panelOutline(in rect: CGRect) -> Path {
        BrewGothicWindowShape().path(in: rect)
    }

    var surfaceOrnament: Bool { true }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        BrewArchitecturalOrnaments.gothicSurface(in: context, size: size, palette: palette)
    }

    var sidebarTintOpacity: Double? { 0.78 }

    var dashboardSheen: Double { 0.10 }

    var panelTrimOutline: Bool { false }
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        let w = size.width, h = size.height
        var path = Path()
        for x in [CGFloat(13), w - 13] {
            path.move(to: CGPoint(x: x - 5, y: 32)); path.addLine(to: CGPoint(x: x, y: 9))
            path.addLine(to: CGPoint(x: x + 5, y: 32)); path.addLine(to: CGPoint(x: x, y: 24)); path.closeSubpath()
            path.move(to: CGPoint(x: x, y: 38)); path.addLine(to: CGPoint(x: x, y: h - 18))
        }
        path.move(to: CGPoint(x: w / 2 - 19, y: 12)); path.addQuadCurve(to: CGPoint(x: w / 2, y: 6), control: CGPoint(x: w / 2 - 6, y: 12))
        path.addQuadCurve(to: CGPoint(x: w / 2 + 19, y: 12), control: CGPoint(x: w / 2 + 6, y: 12))
        context.stroke(path, with: .color(p.color.opacity(0.58)), lineWidth: 1)
    }
    func panelTrimFrame(_ palette: BrewPalette) -> AnyView? {
        AnyView(BrewGothicWindowFrame(color: palette.color))
    }

    var keepsOriginalWindowTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel
        return AnyView(BrewCollectionPainting(name: level == 1 ? "GothicLeadlightSecondary"
            : level > 1 ? "GothicLeadlightTertiary" : "GothicLeadlightPanel",
            tone: level > 0 ? .darkHelpReading : .original,
            wash: backdrop.palette.canvas.opacity(level > 0 ? 0 : 0.16)))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief, opacity: 0.42, framed: true) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 28) { $0.noise(12, 12, 173) * 0.55 + $0.noise(6, 6, 191) * 0.04 }
    var materialGrain: BrewMaterialGrain { .glassSpecks }

    var controlsOnArtwork: Bool { false }
    var stainedGlassControls: Bool { true }
    var buttonInnerStroke: Bool { true }

    var toggleArtwork: BrewToggleArtwork { .gothicWindows }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        panel ? AnyView(palette.canvas.opacity(palette.isDark ? 0.10 : 0.08)) : nil
    }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let box = CGRect(x: 2, y: 2, width: size.width - 4, height: size.height - 4)
        context.stroke(fieldShape(in: box), with: .color(palette.secondary.opacity(0.4)), lineWidth: 0.7)
    }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        let inner = contourPath(in: box.insetBy(dx: 1.6, dy: 1.6), radius: 2)
        context.stroke(inner, with: .color(palette.secondary.opacity(0.42 * (1 - active))), lineWidth: 0.5)
        context.stroke(inner, with: .color(palette.onAccent.opacity(0.42 * active)), lineWidth: 0.5)
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        for i in 0 ..< 4 {
            let amount = min(1, max(0, phase * 1.6 - Double(i) * 0.18))
            let x = 1 + Double(i) * 3.75
            context.fill(Path(CGRect(x: x, y: 16 - 15 * amount, width: 3.8, height: 15 * amount)), with: .color(color))
        }
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        context.clip(to: Path(CGRect(x: 0, y: 0, width: 17, height: 17 * phase)))
        return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        let window = Path { p in
            p.move(to: CGPoint(x: -0.5, y: 18)); p.addLine(to: CGPoint(x: -0.5, y: 7))
            p.addQuadCurve(to: CGPoint(x: 8.5, y: -2), control: CGPoint(x: 0, y: 1))
            p.addQuadCurve(to: CGPoint(x: 17.5, y: 7), control: CGPoint(x: 17, y: 1))
            p.addLine(to: CGPoint(x: 17.5, y: 18))
        }
        effect.stroke(window.trimmedPath(from: 0, to: phase), with: .color(accent.opacity(pulse * 0.9)), lineWidth: 1.1)
        var illumination = effect
        illumination.clip(to: contourPath(in: CGRect(x: 1, y: 1, width: 15, height: 15), radius: 3))
        illumination.fill(Path(CGRect(x: 1, y: 1, width: 15, height: 15)),
            with: .radialGradient(Gradient(colors: [Color.white.opacity(pulse * 0.85),
                palette.secondary.opacity(pulse * 0.5), .clear]), center: CGPoint(x: 8.5, y: 16 - phase * 15), startRadius: 0, endRadius: 8))
    }

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        let rim = contourPath(in: CGRect(x: 2.2, y: 2.2, width: w - 4.4, height: h - 4.4))
        context.stroke(rim, with: .color(palette.secondary.opacity(pressed ? 0.45 : 0.26)), lineWidth: 0.8)
    }

    var goalSheen: Bool { true }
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
    var goalDeletionEffect: RewardGoalDeletionEffect? { .glass }
    var goalTrack: BrewGoalTrackKind { .glass }

    var iconLineWidth: CGFloat { 1.15 }
    var iconAccent: BrewIconAccent { .inlay }
    var iconHandle: BrewIconHandle { .arch }

    var collectionPaintings: (window: String, panel: String)? { ("GothicLeadlightPanel", "GothicLeadlightPanel") }
    var helpPaintings: [String] { ["GothicLeadlightSecondary", "GothicLeadlightTertiary"] }

    var panelTopInset: CGFloat { 34 }
}
