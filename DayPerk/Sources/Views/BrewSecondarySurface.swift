import SwiftUI

struct BrewSecondarySurface: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat = 12
    var pointer: HelpBubblePointer? = nil
    var level = 1
    var visualStyle: BrewVisualStyle? = nil
    var providedPalette: BrewPalette? = nil

    var body: some View {
        let style = visualStyle ?? styleOverride ?? appearance.style
        let palette = providedPalette ?? paletteOverride ?? style.palette(custom: appearance.theme)
        let shape = BrewHelpBubbleShape(style: style, radius: radius, pointer: pointer)
        let opacity: Double = switch style {
        case .custom: palette.isDark ? 0.40 : 0.34
        case .ink, .porcelain: 0.08
        case .bauhaus: 0

        case .cubism: 0.94
        default: palette.isDark ? 0.24 : 0.18
        }
        ZStack {
            palette.canvas
            if style == .custom, appearance.background.enabled, let image = appearance.backgroundImage {
                CroppedBackgroundImage(image: image, crop: appearance.background.panelCrop)
            } else if style != .custom {
                BrewStyleBackdrop(style: style, palette: palette, panel: true, secondaryLevel: level)
            }
            palette.surface.opacity(reduceTransparency ? 1 : opacity)
        }
        .clipShape(shape)
        .overlay {
            if style == .cubism {
                Canvas { context, size in
                    BrewArchitecturalOrnaments.surface(style, in: context, size: size, palette: palette)
                }.clipShape(shape)
            }
        }
        .overlay(shape.stroke(style == .bauhaus ? .black.opacity(0.55) : palette.border.opacity(0.85), lineWidth: max(0.8, style.borderWidth)))
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
