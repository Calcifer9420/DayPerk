import AppKit
import SwiftUI

struct PostImpressionismSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(0xB8B4EE, 0x141D42, 0x222D56, 0x182345, 0x8DA8C8, dark: true)
    }
    var fontDesign: Font.Design { .serif }
    var chartTreatment: WorkStatusChartTreatment { .impasto }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: r * 1.45, bottomLeadingRadius: r * 0.9,
            bottomTrailingRadius: r * 1.3, topTrailingRadius: r).path(in: rect)
    }
    func panelOutline(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: 30, bottomLeadingRadius: 10,
            bottomTrailingRadius: 26, topTrailingRadius: 12).path(in: rect)
    }

    func surfaceOpacity(paletteOverridden: Bool) -> Double {
        paletteOverridden ? 0.82 : 0.90
    }
    var surfaceTextureStrength: Double? { nil }

    var sidebarTintOpacity: Double? { 0.76 }
    var sidebarTexture: Bool { false }

    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        guard panel else { return }
        context.stroke(panelOutline(in: CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 20)),
            with: .color(p.secondary.opacity(0.36)), lineWidth: 1.4)
    }

    var readsArtworkTone: Bool { true }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        let level = backdrop.secondaryLevel
        return AnyView(BrewStarryNightScene(artwork: backdrop.artwork ?? (level == 1 ? .rhoneNight
            : level > 1 ? .countryRoadNight : backdrop.panel ? .starryNight : .countryRoadNight), tone: tone))
    }

    var materialGrain: BrewMaterialGrain { .weave(spacing: 4.5, warp: 0.045, weft: 0.085, brushstrokes: true) }

    var fieldTextureStrength: Double { 0 }

    var toggleArtwork: BrewToggleArtwork { .starryCloud }

    func drawCheckboxSelection(in context: inout GraphicsContext, color: Color, phase: Double) {
        for i in 0 ..< 5 {
            let amount = min(1, max(0, phase * 1.8 - Double(i) * 0.2))
            let x = 1 + Double(i) * 3
            var dab = Path(); dab.move(to: CGPoint(x: x, y: 17))
            dab.addLine(to: CGPoint(x: x + 4, y: 17 - 19 * amount))
            context.stroke(dab, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
    }
    var paintedCheckMark: Bool { true }
    func drawCheckboxTransition(in effect: inout GraphicsContext, palette: BrewPalette, phase: Double, pulse: Double) {
        let accent = palette.color
        for index in 0 ..< 5 {
            let amount = min(1, max(0, phase * 2 - Double(index) * 0.18))
            let x = -1 + Double(index) * 4.3
            let dab = Path { p in
                p.move(to: CGPoint(x: x - 0.8, y: 17.8))
                p.addQuadCurve(to: CGPoint(x: x + 2.2, y: -0.5), control: CGPoint(x: x - 0.2, y: 8))
            }
            effect.stroke(dab.trimmedPath(from: 0, to: amount),
                with: .color((index.isMultiple(of: 2) ? palette.secondary : accent).opacity(pulse * 0.8)),
                style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
    }

    var buttonAccent: BrewButtonAccentKind { .none }

    var goalTrack: BrewGoalTrackKind { .paint }

    var iconLineWidth: CGFloat { 1.5 }
    var iconStroke: BrewIconStroke { .painted }
    var iconAccent: BrewIconAccent { .grain }
    var iconCurvedSlots: Bool { true }

    var collectionPaintings: (window: String, panel: String)? { ("CountryRoadNight", "StarryNight") }
    var helpPaintings: [String] { [PostImpressionistArtwork.rhoneNight.rawValue, PostImpressionistArtwork.countryRoadNight.rawValue] }

    var windowArtworkVeil: Double? { 0.30 }

    var previewChromeTexture: Double? { nil }
}
