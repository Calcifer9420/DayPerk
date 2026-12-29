import AppKit
import SwiftUI

protocol BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette
    var isCustomizable: Bool { get }
    var isPlain: Bool { get }
    var fontDesign: Font.Design { get }
    var borderWidth: CGFloat { get }
    var hasOffsetShadow: Bool { get }
    var hasDropShadow: Bool { get }
    var chartTreatment: WorkStatusChartTreatment { get }
    var celebration: BrewCelebrationConfiguration { get }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path
    func panelOutline(in rect: CGRect) -> Path

    func surfaceOpacity(paletteOverridden: Bool) -> Double
    var surfaceTextureStrength: Double? { get }
    func surfaceStroke(_ palette: BrewPalette) -> Color
    var surfaceOrnament: Bool { get }
    var surfaceInnerStroke: Bool { get }
    var surfaceSeal: Bool { get }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette)
    var ornamentsControls: Bool { get }

    var sidebarTintOpacity: Double? { get }
    var sidebarTexture: Bool { get }

    var dashboardHeading: BrewDashboardHeading { get }
    var dashboardUsesPlainContour: Bool { get }
    func dashboardBase(_ palette: BrewPalette) -> Color
    func dashboardOpacity(_ palette: BrewPalette) -> Double
    var dashboardSheen: Double { get }
    var dashboardAccentBar: Bool { get }
    var dashboardOrnament: BrewDashboardOrnament { get }
    func dashboardCardStroke(_ palette: BrewPalette) -> Color

    var usesParchment: Bool { get }
    var panelGlazeRim: Bool { get }
    var panelTrimOutline: Bool { get }
    func trimStroke(_ palette: BrewPalette) -> Color
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool)
    func panelTrimFrame(_ palette: BrewPalette) -> AnyView?

    var readsArtworkTone: Bool { get }
    var keepsOriginalWindowTone: Bool { get }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView

    var materialRelief: BrewMaterialRelief? { get }
    var materialGrain: BrewMaterialGrain { get }
    var materialOpacity: Double { get }

    var controlsOnArtwork: Bool { get }
    var usesSecondaryTint: Bool { get }
    func controlFillOpacity(_ palette: BrewPalette) -> Double
    var inkWash: Bool { get }
    var glazedControls: Bool { get }
    var stainedGlassControls: Bool { get }
    var buttonRestTint: Double { get }
    func buttonStrokeOpacity(prominent: Bool, hovered: Bool) -> Double
    var buttonInnerStroke: Bool { get }
    var neonGlow: Bool { get }
    var springyControls: Bool { get }
    var clickFeedback: BrewClickFeedbackKind? { get }

    func fieldOpacity(_ palette: BrewPalette, focused: Bool) -> Double
    var fieldTextureStrength: Double { get }
    func fieldStrokeOpacity(focused: Bool, hovered: Bool) -> Double
    var fieldStrokeWidth: CGFloat { get }

    var toggleArtwork: BrewToggleArtwork { get }
    var toggleAnimationDuration: Double? { get }

    var backgroundSheen: Bool { get }
    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView?
    func backgroundTextureStrength(panel: Bool) -> Double?

    func fieldShape(in rect: CGRect) -> Path
    var fieldAccentUsesButtonAccent: Bool { get }
    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette)

    var checkboxRadius: CGFloat { get }
    var checkboxBaseOpacity: Double { get }
    var checkboxFillStrength: Double { get }
    func checkboxStrokeOpacity(active: Double) -> Double
    var checkboxStrokeWidth: CGFloat { get }
    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double)
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double)
    func drawCheckmark(in check: inout GraphicsContext, palette: BrewPalette, phase: Double, opacity: Double)
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double
    var checkMarkWidth: CGFloat { get }
    var checkMarkCap: CGLineCap { get }
    var paintedCheckMark: Bool { get }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double)

    var buttonAccent: BrewButtonAccentKind { get }
    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool)

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double
    func secondaryStroke(_ palette: BrewPalette) -> Color

    func goalCardOpacity(_ palette: BrewPalette) -> Double
    var goalSheen: Bool { get }
    var goalStrokeWidth: CGFloat { get }
    var goalCorners: Bool { get }
    var goalDoubleCorners: Bool { get }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette)
    var goalTrack: BrewGoalTrackKind { get }
    var goalDeletionEffect: RewardGoalDeletionEffect? { get }

    var iconLineWidth: CGFloat { get }
    var iconLineJoin: CGLineJoin { get }
    var solidIcons: Bool { get }
    var iconStroke: BrewIconStroke { get }
    var iconGripWidth: CGFloat { get }
    var iconGripCap: CGLineCap { get }
    var iconAccent: BrewIconAccent { get }
    var iconHandle: BrewIconHandle { get }
    var iconTrashRadius: CGFloat { get }
    var iconCurvedSlots: Bool { get }

    func prepareProceduralArtwork() -> Bool
    var collectionPaintings: (window: String, panel: String)? { get }
    var helpPaintings: [String] { get }
    var helpPaintingTone: BrewArtworkTone? { get }

    var labelHalo: Bool { get }
    var legibility: BrewLegibility { get }
    var sectionSurfaces: Bool { get }
    var titleUsesPrimary: Bool { get }
    var statusHalo: Bool { get }
    var trackingBacking: BrewTrackingBacking { get }
    var panelTopInset: CGFloat { get }
    var datePickerSurfaceLevel: Int { get }
    var windowArtworkVeil: Double? { get }

    var previewChromeSky: Bool { get }
    var previewChromeTexture: Double? { get }
}

extension BrewSkin {
    func contourPath(in rect: CGRect, radius: CGFloat = 8) -> Path {
        contour(in: rect, radius: min(radius, min(rect.width, rect.height) / 2))
    }

    var isCustomizable: Bool { false }
    var isPlain: Bool { false }
    var fontDesign: Font.Design { .default }
    var borderWidth: CGFloat { 1 }
    var hasOffsetShadow: Bool { false }
    var hasDropShadow: Bool { false }
    var celebration: BrewCelebrationConfiguration { BrewCelebrationConfiguration() }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        RoundedRectangle(cornerRadius: r).path(in: rect)
    }
    func panelOutline(in rect: CGRect) -> Path {
        contourPath(in: rect, radius: 18)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        0.94
    }
    var surfaceTextureStrength: Double? { 1 }
    func surfaceStroke(_ palette: BrewPalette) -> Color {
        palette.border
    }
    var surfaceOrnament: Bool { false }
    var surfaceInnerStroke: Bool { false }
    var surfaceSeal: Bool { false }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {}
    var ornamentsControls: Bool { false }

    var sidebarTintOpacity: Double? { nil }
    var sidebarTexture: Bool { true }

    var dashboardHeading: BrewDashboardHeading { .none }
    var dashboardUsesPlainContour: Bool { false }
    func dashboardBase(_ palette: BrewPalette) -> Color {
        palette.surface
    }
    func dashboardOpacity(_ palette: BrewPalette) -> Double {
        palette.isDark ? 0.64 : 0.54
    }
    var dashboardSheen: Double { 0.035 }
    var dashboardAccentBar: Bool { false }
    var dashboardOrnament: BrewDashboardOrnament { .none }
    func dashboardCardStroke(_ palette: BrewPalette) -> Color {
        palette.border.opacity(0.6)
    }

    var usesParchment: Bool { false }
    var panelGlazeRim: Bool { false }
    var panelTrimOutline: Bool { true }
    func trimStroke(_ palette: BrewPalette) -> Color {
        palette.border
    }
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {}
    func panelTrimFrame(_ palette: BrewPalette) -> AnyView? {
        nil
    }

    var readsArtworkTone: Bool { false }
    var keepsOriginalWindowTone: Bool { false }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        AnyView(EmptyView())
    }

    var materialRelief: BrewMaterialRelief? { nil }
    var materialGrain: BrewMaterialGrain { .none }
    var materialOpacity: Double { 1 }

    var controlsOnArtwork: Bool { true }
    var usesSecondaryTint: Bool { false }
    func controlFillOpacity(_ palette: BrewPalette) -> Double {
        palette.fieldOpacity
    }
    var inkWash: Bool { false }
    var glazedControls: Bool { false }
    var stainedGlassControls: Bool { false }
    var buttonRestTint: Double { 0.08 }
    func buttonStrokeOpacity(prominent: Bool, hovered: Bool) -> Double {
        prominent ? 0.6 : hovered ? 0.65 : 0.3
    }
    var buttonInnerStroke: Bool { false }
    var neonGlow: Bool { false }
    var springyControls: Bool { false }
    var clickFeedback: BrewClickFeedbackKind? { nil }

    func fieldOpacity(_ palette: BrewPalette, focused: Bool) -> Double {
        min(1, controlFillOpacity(palette) + (focused ? 0.12 : 0))
    }
    var fieldTextureStrength: Double { 0.18 }
    func fieldStrokeOpacity(focused: Bool, hovered: Bool) -> Double {
        focused ? 0.80 : hovered ? 0.48 : 0.23
    }
    var fieldStrokeWidth: CGFloat { 0.65 }

    var toggleAnimationDuration: Double? { 0.28 }

    var backgroundSheen: Bool { true }
    func backgroundVeil(_ palette: BrewPalette, panel: Bool) -> AnyView? {
        panel ? AnyView(palette.canvas.opacity(palette.isDark ? 0.10 : 0.08))
            : AnyView(palette.surface.opacity(palette.isDark ? 0.12 : 0.14))
    }
    func backgroundTextureStrength(panel: Bool) -> Double? {
        panel ? 0.60 : 0.75
    }

    func fieldShape(in rect: CGRect) -> Path {
        contourPath(in: rect, radius: 5)
    }
    var fieldAccentUsesButtonAccent: Bool { false }
    func drawFieldAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {}

    var checkboxRadius: CGFloat { 3 }
    var checkboxBaseOpacity: Double { 0.72 }
    var checkboxFillStrength: Double { 1 }
    func checkboxStrokeOpacity(active: Double) -> Double {
        0.52 + active * 0.28
    }
    var checkboxStrokeWidth: CGFloat { 0.85 }
    func drawCheckboxDecoration(in context: inout GraphicsContext, box: CGRect, contour: Path, palette: BrewPalette, active: Double) {}
    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        context.fill(Path(CGRect(x: 1, y: 1, width: 15, height: 15)), with: .color(color.opacity(phase)))
    }
    func drawCheckmark(in check: inout GraphicsContext, palette: BrewPalette, phase: Double, opacity: Double) {
        check.opacity = opacity * min(1, phase * 3)
        let mark = Path { p in
            p.move(to: CGPoint(x: 4.1, y: 8.5)); p.addLine(to: CGPoint(x: 7.2, y: 11.3))
            p.addLine(to: CGPoint(x: 12.8, y: 5.5))
        }
        BrewCheckboxArtwork.drawMark(in: &check, path: mark, skin: self, color: palette.onAccent, phase: phase)
    }
    func revealCheckMark(in context: inout GraphicsContext, phase: Double) -> Double {
        phase
    }
    var checkMarkWidth: CGFloat { 1.8 }
    var checkMarkCap: CGLineCap { .round }
    var paintedCheckMark: Bool { false }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let radius = 3 + phase * 10
        effect.stroke(Path(ellipseIn: CGRect(x: 8.5 - radius, y: 8.5 - radius, width: radius * 2, height: radius * 2)),
            with: .color(palette.color.opacity(pulse * 0.7)), lineWidth: 1.4 - phase * 0.6)
    }

    var buttonAccent: BrewButtonAccentKind { .material }
    func drawButtonAccent(in context: GraphicsContext, size: CGSize, palette: BrewPalette, color: Color, pressed: Bool) {}

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double {
        palette.isDark ? 0.24 : 0.18
    }
    func secondaryStroke(_ palette: BrewPalette) -> Color {
        palette.border.opacity(0.85)
    }

    func goalCardOpacity(_ palette: BrewPalette) -> Double {
        palette.isDark ? 0.78 : 0.58
    }
    var goalSheen: Bool { false }
    var goalDeletionEffect: RewardGoalDeletionEffect? { nil }
    var goalStrokeWidth: CGFloat { 0.85 }
    var goalCorners: Bool { false }
    var goalDoubleCorners: Bool { false }
    func drawGoalBadge(in context: GraphicsContext, rect: CGRect, palette: BrewPalette) {}

    var iconLineWidth: CGFloat { 1.35 }
    var iconLineJoin: CGLineJoin { .round }
    var solidIcons: Bool { false }
    var iconStroke: BrewIconStroke { .line }
    var iconGripWidth: CGFloat { 1.6 }
    var iconGripCap: CGLineCap { .square }
    var iconAccent: BrewIconAccent { .none }
    var iconHandle: BrewIconHandle { .rounded }
    var iconTrashRadius: CGFloat { 2 }
    var iconCurvedSlots: Bool { false }

    func prepareProceduralArtwork() -> Bool {
        false
    }
    var collectionPaintings: (window: String, panel: String)? { nil }
    var helpPaintings: [String] { [] }
    var helpPaintingTone: BrewArtworkTone? { nil }

    var labelHalo: Bool { false }
    var legibility: BrewLegibility { .none }
    var sectionSurfaces: Bool { false }
    var titleUsesPrimary: Bool { false }
    var statusHalo: Bool { false }
    var trackingBacking: BrewTrackingBacking { .none }
    var panelTopInset: CGFloat { 0 }
    var datePickerSurfaceLevel: Int { 1 }
    var windowArtworkVeil: Double? { nil }

    var previewChromeSky: Bool { false }
    var previewChromeTexture: Double? { 0.16 }
}

extension Path {
    init(polygon points: [CGPoint]) {
        self.init()
        guard let first = points.first else { return }
        move(to: first)
        points.dropFirst().forEach { addLine(to: $0) }
        closeSubpath()
    }
}

enum BrewDashboardHeading {
    case none, plate, material
}

enum BrewDashboardOrnament {
    case none, base, card
}

enum BrewClickFeedbackKind {
    case glazeCrack, circuit, inkRipple
}

enum BrewToggleArtwork: String, Codable {
    case native, circuit, inkstone, porcelainBowl, saloon, starryCloud, gothicWindows, fan
    case pinwheel, steppedRocker, geometricSlider, paperBoat, oilLamp
}

enum BrewButtonAccentKind: String, Codable {
    case none, treatment, cubist, material
}

enum BrewGoalTrackKind: String, Codable {
    case none, energy, ink, glass, glaze, leather, paint, woodblock, deco, geometry, collage, mosaic, sky
}

enum BrewIconStroke {
    case line, brush, painted
}

enum BrewIconAccent {
    case none, grain, facet, inlay, rivets
}

enum BrewIconHandle {
    case rounded, arch, stepped
}

enum BrewLegibility {
    case none, halo, plate
}

enum BrewTrackingBacking {
    case none, blur, material
}
