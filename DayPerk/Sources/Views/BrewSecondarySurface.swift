import SwiftUI

struct BrewSecondarySurface: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var radius: CGFloat = 12
    var pointer: HelpBubblePointer? = nil
    var level = 1

    var body: some View {
        let palette = paletteOverride ?? appearance.palette
        let shape = BrewHelpBubbleShape(style: appearance.style, radius: radius, pointer: pointer)
        let opacity: Double = switch appearance.style {
        case .custom: palette.isDark ? 0.40 : 0.34
        case .ink, .porcelain: 0.08
        case .bauhaus: 0

        case .cubism: 0.46
        default: palette.isDark ? 0.24 : 0.18
        }
        ZStack {
            palette.canvas
            if appearance.usesBackgroundImage, let image = appearance.backgroundImage {
                CroppedBackgroundImage(image: image, crop: appearance.background.panelCrop)
            } else if appearance.style != .custom {
                BrewStyleBackdrop(style: appearance.style, palette: palette, panel: true, secondaryLevel: level)
            }
            palette.surface.opacity(reduceTransparency ? 1 : opacity)
        }
        .clipShape(shape)
        .overlay(shape.stroke(appearance.style == .bauhaus ? .black.opacity(0.55) : palette.border.opacity(0.85), lineWidth: max(0.8, appearance.style.borderWidth)))
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
