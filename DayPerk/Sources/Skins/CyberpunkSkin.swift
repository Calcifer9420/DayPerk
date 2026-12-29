import AppKit
import SwiftUI

struct CyberpunkSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x59E4D8, 0x08141F, 0x102432, 0x0A1B2A, 0xE778BD, dark: true)
    }
    var fontDesign: Font.Design { .monospaced }
    var chartTreatment: WorkStatusChartTreatment { .neon }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let c = min(8, r)
        return Path(polygon: [CGPoint(x: x + c, y: y), CGPoint(x: x + w, y: y), CGPoint(x: x + w, y: y + h - c),
            CGPoint(x: x + w - c, y: y + h), CGPoint(x: x, y: y + h), CGPoint(x: x, y: y + c)])
    }

    var surfaceOrnament: Bool { true }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        guard size.width >= 36, size.height >= 22 else { return }
        BrewPopOrnaments.cyberpunkSurface(context: context, size: size, palette: palette)
    }

    var sidebarTintOpacity: Double? { 0.80 }

    var dashboardOrnament: BrewDashboardOrnament { .card }

    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        BrewPopOrnaments.cyberpunkTrim(context: context, size: size, palette: p)
    }

    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        AnyView(Canvas { context, size in
            BrewPopOrnaments.cyberpunk(context: context, size: size, palette: backdrop.palette)
        })
    }

    var controlsOnArtwork: Bool { false }
    var neonGlow: Bool { true }
    var clickFeedback: BrewClickFeedbackKind? { .circuit }

    var toggleArtwork: BrewToggleArtwork { .circuit }
    var toggleAnimationDuration: Double? { 0.16 }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        panel ? AnyView(palette.canvas.opacity(palette.isDark ? 0.10 : 0.08)) : nil
    }

    var fieldAccentUsesButtonAccent: Bool { true }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        let corner = Path { p in
            p.move(to: CGPoint(x: 3, y: 6)); p.addLine(to: CGPoint(x: 6, y: 3)); p.addLine(to: CGPoint(x: 10, y: 3))
        }
        context.stroke(corner, with: .color(palette.color.opacity(0.38 + active * 0.4)), lineWidth: 0.65)
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        context.fill(Path(CGRect(x: 1, y: 1, width: 15, height: 15 * phase)), with: .color(color))
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        context.clip(to: Path(CGRect(x: 0, y: 0, width: 17, height: 17 * phase)))
        return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        let circuit = Path { p in
            p.move(to: CGPoint(x: 0, y: 10)); p.addLine(to: CGPoint(x: 0, y: 3))
            p.addLine(to: CGPoint(x: 4, y: -1)); p.addLine(to: CGPoint(x: 14, y: -1))
            p.addLine(to: CGPoint(x: 18, y: 3)); p.addLine(to: CGPoint(x: 18, y: 14))
            p.addLine(to: CGPoint(x: 14, y: 18)); p.addLine(to: CGPoint(x: 3, y: 18))
        }
        let trail = circuit.trimmedPath(from: max(0, phase - 0.32), to: phase)
        effect.stroke(trail, with: .color(accent.opacity(pulse * 0.4)), lineWidth: 3.2)
        effect.stroke(trail, with: .color(accent.opacity(pulse)), lineWidth: 1)
        let packet = Path { p in
            p.move(to: CGPoint(x: 13, y: 5)); p.addLine(to: CGPoint(x: 17, y: 1))
            p.addLine(to: CGPoint(x: 20, y: 1))
        }
        effect.stroke(packet.trimmedPath(from: max(0, phase * 1.5 - 0.35), to: min(1, phase * 1.5)),
            with: .color(palette.secondary.opacity(pulse)), lineWidth: 1.2)
    }

    var buttonAccent: BrewButtonAccentKind { .treatment }

    var goalCorners: Bool { true }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette) {
        for x in [rect.minX + 1, rect.maxX - 3] {
            context.fill(Path(CGRect(x: x, y: rect.midY - 2.5, width: 2, height: 5)), with: .color(palette.color.opacity(0.82)))
        }
    }
    var goalDeletionEffect: RewardGoalDeletionEffect? { .beam }
    var goalTrack: BrewGoalTrackKind { .energy }

    var iconLineJoin: CGLineJoin { .miter }

    var previewChromeTexture: Double? { nil }
}
