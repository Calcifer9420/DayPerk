import AppKit
import SwiftUI

struct BauhausSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0xC52E24, 0xF4F1E8, 0xFAF8F0, 0xEAE7DE, 0x2045A6)
    }
    var borderWidth: CGFloat { 1.2 }
    var chartTreatment: WorkStatusChartTreatment { .geometric }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        Path(rect)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.92
    }
    func surfaceStroke(_ palette: BrewPalette) -> Color {
        .black.opacity(0.22)
    }

    var sidebarTintOpacity: Double? { 0.68 }

    var dashboardAccentBar: Bool { true }
    func dashboardCardStroke(_ palette: BrewPalette) -> Color {
        .black.opacity(0.20)
    }

    func trimStroke(_ palette: BrewPalette) -> Color {
        .black.opacity(0.60)
    }
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        let w = size.width, h = size.height
        context.fill(Path(CGRect(x: 0, y: 0, width: w * 0.32, height: 5)), with: .color(p.color))
        context.fill(Path(CGRect(x: w - 5, y: h * 0.74, width: 5, height: h * 0.26)), with: .color(p.secondary))
    }

    var readsArtworkTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        AnyView(BrewBauhausScene(panel: backdrop.panel, level: backdrop.secondaryLevel))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 40) { $0.fine * 0.48 + $0.rough * 0.22 }
    var materialGrain: BrewMaterialGrain { .fibers(BrewFiberGrain(opacity: 0.13, lineWidth: 0.6, fixedLength: 0.8)) }

    var usesSecondaryTint: Bool { true }
    func controlFillOpacity(_ palette: BrewPalette) -> Double {
        0.96
    }
    var buttonRestTint: Double { 0.025 }
    func buttonStrokeOpacity(prominent: Bool, hovered: Bool) -> Double {
        prominent ? 0.6 : hovered ? 0.85 : 0.75
    }

    func fieldOpacity(_ palette: BrewPalette, focused: Bool) -> Double {
        0.96
    }
    func fieldStrokeOpacity(focused: Bool, hovered: Bool) -> Double {
        focused ? 0.90 : hovered ? 0.48 : 0.55
    }

    var toggleArtwork: BrewToggleArtwork { .geometricSlider }

    var backgroundSheen: Bool { false }
    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        nil
    }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        context.fill(Path(CGRect(x: 1.5, y: 3, width: 3, height: size.height - 6)), with: .color(palette.color.opacity(0.8)))
    }

    var checkboxStrokeWidth: CGFloat { 1.3 }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        let radius = 23 * phase
        context.fill(Path(ellipseIn: CGRect(x: 1 - radius, y: 1 - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }
    var checkMarkWidth: CGFloat { 2.1 }
    var checkMarkCap: CGLineCap { .square }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        let travel = (1 - phase) * 6
        effect.fill(Path(ellipseIn: CGRect(x: -2 + travel, y: -2, width: 5, height: 5)), with: .color(palette.secondary.opacity(pulse)))
        effect.fill(Path(CGRect(x: 15, y: 15 - travel, width: 4, height: 4)), with: .color(accent.opacity(pulse)))
        let triangle = Path { p in
            p.move(to: CGPoint(x: 18 - travel, y: -1)); p.addLine(to: CGPoint(x: 12 - travel, y: -1))
            p.addLine(to: CGPoint(x: 18 - travel, y: 5)); p.closeSubpath()
        }
        effect.fill(triangle, with: .color(palette.secondary.opacity(pulse * 0.8)))
    }

    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {
        let w = size.width, h = size.height
        context.fill(Path(CGRect(x: 2, y: h - 7, width: 6, height: 5)), with: .color(palette.secondary.opacity(0.78)))
        context.fill(Path(ellipseIn: CGRect(x: w - 6, y: 2, width: 3.5, height: 3.5)), with: .color(color.opacity(0.74)))
    }

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double {
        0
    }
    func secondaryStroke(_ palette: BrewPalette) -> Color {
        .black.opacity(0.55)
    }

    var goalTrack: BrewGoalTrackKind { .geometry }

    var iconLineJoin: CGLineJoin { .miter }
    var solidIcons: Bool { true }
    var iconGripWidth: CGFloat { 2 }
}
