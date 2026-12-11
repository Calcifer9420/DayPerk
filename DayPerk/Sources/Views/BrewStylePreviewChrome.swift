import SwiftUI

struct BrewStylePreviewChrome: View {
    let style: BrewVisualStyle
    let palette: BrewPalette
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            if style == .anime {
                LinearGradient(colors: [Color(red: 0.67, green: 0.84, blue: 0.94),
                    Color(red: 0.84, green: 0.92, blue: 0.97), Color(red: 0.74, green: 0.88, blue: 0.94)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [.white.opacity(0.34), .clear], center: .topTrailing,
                    startRadius: 0, endRadius: 680)
            } else {
                palette.canvas
                LinearGradient(colors: [palette.surface.opacity(0.16), .clear, palette.secondary.opacity(0.035)],
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                if !reduceTransparency, ![.custom, .cyberpunk, .postImpressionism].contains(style) {
                    BrewMaterialTexture(style: style, palette: palette, strength: style == .western ? 0.22 : 0.16)
                }
            }
        }
        .overlay {
            if style != .ukiyoe {
                BrewContour(style: style, radius: 16)
                    .stroke(palette.color.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 0.75).padding(5)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
