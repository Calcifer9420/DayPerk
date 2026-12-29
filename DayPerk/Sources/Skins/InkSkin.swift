import AppKit
import SwiftUI

struct InkSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x272923, 0xFAFAF7, 0xFFFFFF, 0xF2F3F0, 0xA34332)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .ink }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        RoundedRectangle(cornerRadius: min(2, r), style: .continuous).path(in: rect)
    }
    func panelOutline(in rect: CGRect) -> Path {
        contourPath(in: rect, radius: 2)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.64
    }
    func surfaceStroke(_ palette: BrewPalette) -> Color {
        palette.color.opacity(0.62)
    }

    var sidebarTintOpacity: Double? { 0.74 }

    func dashboardOpacity(_ palette: BrewPalette) -> Double {
        0.30
    }

    var panelTrimOutline: Bool { false }
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        guard panel else { return }
        let w = size.width, h = size.height
        var path = Path()
        for y in [CGFloat(8), h - 8] {
            path.move(to: CGPoint(x: 8, y: y)); path.addLine(to: CGPoint(x: w - 8, y: y))
        }
        context.stroke(path, with: .color(p.color.opacity(0.58)), lineWidth: 1)
    }

    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        AnyView(ZStack {
            BrewInkScene(inkOpacity: backdrop.inkOpacity, mountainScene: backdrop.inkMountainScene, secondaryLevel: backdrop.secondaryLevel)
            Canvas { context, size in
                BrewEasternOrnaments.ink(&context, size: size, palette: backdrop.palette)
            }
        })
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 38) { $0.noise(12, 2, 61) * 0.54 + $0.fine * 0.30 + $0.rough * 0.16 }
    var materialGrain: BrewMaterialGrain { .fibers(BrewFiberGrain(opacity: 0.14, brush: true)) }

    var inkWash: Bool { true }
    var clickFeedback: BrewClickFeedbackKind? { .inkRipple }

    func fieldOpacity(_ palette: BrewPalette, focused: Bool) -> Double {
        0.92
    }
    func fieldStrokeOpacity(focused: Bool, hovered: Bool) -> Double {
        focused ? 0.80 : hovered ? 0.76 : 0.66
    }
    var fieldStrokeWidth: CGFloat { 1.1 }

    var toggleArtwork: BrewToggleArtwork { .inkstone }
    var toggleAnimationDuration: Double? { nil }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        panel ? AnyView(palette.canvas.opacity(palette.isDark ? 0.10 : 0.08)) : nil
    }

    func fieldShape(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        return Path { p in
            p.move(to: CGPoint(x: x + 1.5, y: y + 0.7))
            p.addCurve(to: CGPoint(x: x + w - 1.5, y: y + 0.7),
                control1: CGPoint(x: x + w * 0.3, y: y + 0.2), control2: CGPoint(x: x + w * 0.7, y: y + 1))
            p.addQuadCurve(to: CGPoint(x: x + w - 0.6, y: y + 2), control: CGPoint(x: x + w - 0.5, y: y + 0.7))
            p.addLine(to: CGPoint(x: x + w - 0.6, y: y + h - 2))
            p.addQuadCurve(to: CGPoint(x: x + w - 1.5, y: y + h - 0.7), control: CGPoint(x: x + w - 0.5, y: y + h - 0.7))
            p.addCurve(to: CGPoint(x: x + 1.5, y: y + h - 0.7),
                control1: CGPoint(x: x + w * 0.7, y: y + h - 0.2), control2: CGPoint(x: x + w * 0.3, y: y + h - 1))
            p.addQuadCurve(to: CGPoint(x: x + 0.6, y: y + h - 2), control: CGPoint(x: x + 0.5, y: y + h - 0.7))
            p.addLine(to: CGPoint(x: x + 0.6, y: y + 2))
            p.addQuadCurve(to: CGPoint(x: x + 1.5, y: y + 0.7), control: CGPoint(x: x + 0.5, y: y + 0.7))
            p.closeSubpath()
        }
    }

    var checkboxBaseOpacity: Double { 0.8 }
    var checkboxFillStrength: Double { 0.035 }
    func checkboxStrokeOpacity(active: Double) -> Double {
        0.68 + active * 0.12
    }
    var checkboxStrokeWidth: CGFloat { 1.1 }
    func drawCheckmark(in check: inout GraphicsContext, palette: BrewPalette, phase: Double, opacity: Double) {
        check.opacity = opacity * 1
        let stroke = BrewCheckboxArtwork.inkStroke.trimmedPath(from: 0, to: phase)
            .strokedPath(StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
        check.clip(to: stroke)
        check.fill(BrewCheckboxArtwork.inkMark, with: .color(palette.color))
        var bristle = Path()
        bristle.move(to: CGPoint(x: 7.5, y: 10)); bristle.addQuadCurve(to: CGPoint(x: 18.1, y: -1.4),
            control: CGPoint(x: 13, y: 3))
        check.stroke(bristle, with: .color(palette.color.opacity(0.35)), lineWidth: 0.35)
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {}

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        let paper = fieldShape(in: CGRect(x: 1.1, y: 1.1, width: w - 2.2, height: h - 2.2))
        context.fill(paper, with: .color(color.opacity(pressed ? 0.09 : 0.06)))
    }

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double {
        0.08
    }

    func goalCardOpacity(_ palette: BrewPalette) -> Double {
        palette.isDark ? 0.78 : 0.48
    }
    var goalStrokeWidth: CGFloat { 0.65 }
    var goalDeletionEffect: RewardGoalDeletionEffect? { .wash }
    var goalTrack: BrewGoalTrackKind { .ink }

    var iconLineWidth: CGFloat { 1.7 }
    var iconStroke: BrewIconStroke { .brush }
    var iconAccent: BrewIconAccent { .grain }
    var iconCurvedSlots: Bool { true }

    func prepareProceduralArtwork() -> Bool {
        BrewInkScene.prepareArtwork(); return true
    }

    var sectionSurfaces: Bool { true }
}
