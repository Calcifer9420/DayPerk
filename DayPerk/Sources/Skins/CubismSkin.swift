import AppKit
import SwiftUI

struct CubismSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0x69392C, 0xD5C6AD, 0xFFF8E6, 0xE5DCC6, 0x53624D)
    }
    var hasDropShadow: Bool { true }
    var chartTreatment: WorkStatusChartTreatment { .collage }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let c = min(11, h * 0.23, w * 0.14)
        return Path(polygon: [CGPoint(x: x + c, y: y), CGPoint(x: x + w - c * 0.35, y: y),
            CGPoint(x: x + w, y: y + c * 0.55),
            CGPoint(x: x + w, y: y + h - c), CGPoint(x: x + w - c, y: y + h),
            CGPoint(x: x, y: y + h), CGPoint(x: x, y: y + c)])
    }
    func panelOutline(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let c = min(24, w * 0.055, h * 0.055)
        return Path { path in
            path.move(to: CGPoint(x: x + c, y: y))
            path.addLine(to: CGPoint(x: x + w - c * 0.5, y: y))
            path.addLine(to: CGPoint(x: x + w, y: y + c * 0.6))
            path.addLine(to: CGPoint(x: x + w, y: y + h - c * 1.1))
            path.addLine(to: CGPoint(x: x + w - c * 0.85, y: y + h))
            path.addLine(to: CGPoint(x: x, y: y + h))
            path.addLine(to: CGPoint(x: x, y: y + c))
            path.closeSubpath()
        }
    }

    var surfaceOrnament: Bool { true }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        BrewArchitecturalOrnaments.cubistSurface(in: context, size: size, palette: palette)
    }
    var ornamentsControls: Bool { true }

    var sidebarTintOpacity: Double? { 0.68 }

    var dashboardHeading: BrewDashboardHeading { .plate }
    func dashboardOpacity(_ palette: BrewPalette) -> Double {
        0.26
    }
    var dashboardOrnament: BrewDashboardOrnament { .base }

    var panelTrimOutline: Bool { false }
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        BrewArchitecturalOrnaments.cubistFrame(in: context, size: size, palette: p)
    }

    var readsArtworkTone: Bool { true }
    var keepsOriginalWindowTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel
        return AnyView(BrewCollectionPainting(name: level > 1 ? "CubistCheckerboard"
            : backdrop.panel && level == 0 ? "CubistHarlequin" : "CubistStillLife", tone: tone,
            wash: .clear))
    }

    var materialRelief: BrewMaterialRelief? { .embossed(Self.relief) }
    private static let relief = BrewMaterialRelief.emboss(amplitude: 45) { sin(Double($0.y) * .pi / 3) * 0.20 + $0.fine * 0.29 + $0.rough * 0.27 }
    var materialGrain: BrewMaterialGrain { .fibers(BrewFiberGrain(opacity: 0.10, verticalColumns: true)) }
    var materialOpacity: Double { 0.55 }

    func controlFillOpacity(_ palette: BrewPalette) -> Double {
        0.96
    }

    func fieldOpacity(_ palette: BrewPalette, focused: Bool) -> Double {
        0.96
    }

    var toggleArtwork: BrewToggleArtwork { .paperBoat }

    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        nil
    }

    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let h = size.height
        let plane = Path { p in
            p.move(to: CGPoint(x: 1, y: h * 0.3)); p.addLine(to: CGPoint(x: 5, y: 2))
            p.addLine(to: CGPoint(x: 3, y: h - 3)); p.addLine(to: CGPoint(x: 1, y: h - 1)); p.closeSubpath()
        }
        context.fill(plane, with: .color(palette.secondary.opacity(0.42)))
    }

    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {
        let plane = Path { p in
            p.move(to: CGPoint(x: 1, y: 4)); p.addLine(to: CGPoint(x: 5, y: 1))
            p.addLine(to: CGPoint(x: 3, y: 10)); p.closeSubpath()
        }
        context.fill(plane, with: .color(palette.secondary.opacity(0.4)))
    }
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        for i in 0 ..< 3 {
            let x = Double(i) * 6 - (1 - phase) * 8
            let plane = Path { p in
                p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + 10, y: 0))
                p.addLine(to: CGPoint(x: x + 3, y: 18)); p.addLine(to: CGPoint(x: x - 7, y: 18)); p.closeSubpath()
            }
            context.fill(plane, with: .color(color.opacity(phase)))
        }
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        context.translateBy(x: (1 - phase) * 3, y: -(1 - phase) * 2)
        context.opacity *= phase; return 1
    }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        for index in 0 ..< 3 {
            let shift = (1 - phase) * Double(4 - index)
            let x = -1 + Double(index) * 6
            let plane = Path { p in
                p.move(to: CGPoint(x: x + shift, y: -1)); p.addLine(to: CGPoint(x: x + 6 + shift, y: 3))
                p.addLine(to: CGPoint(x: x + 2 - shift, y: 18)); p.closeSubpath()
            }
            effect.fill(plane, with: .color((index == 1 ? palette.secondary : accent).opacity(pulse * 0.65)))
        }
    }

    var buttonAccent: BrewButtonAccentKind { .cubist }

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double {
        0.94
    }

    var goalTrack: BrewGoalTrackKind { .collage }

    var iconLineJoin: CGLineJoin { .miter }
    var iconAccent: BrewIconAccent { .facet }

    var collectionPaintings: (window: String, panel: String)? { ("CubistStillLife", "CubistHarlequin") }
    var helpPaintings: [String] { ["CubistStillLife", "CubistCheckerboard"] }

    var labelHalo: Bool { true }
    var legibility: BrewLegibility { .plate }
    var sectionSurfaces: Bool { true }
    var titleUsesPrimary: Bool { true }
    var trackingBacking: BrewTrackingBacking { .blur }
    var datePickerSurfaceLevel: Int { 2 }
}
