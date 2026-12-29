import SwiftUI

struct BrewSurface: View {
    @ObservedObject var appearance: AppearanceSettings
    var radius: CGFloat = 12
    var body: some View { appearance.palette.surface.opacity(0.88).clipShape(RoundedRectangle(cornerRadius: radius)) }
}

struct BrewFieldSurface: View {
    var focused = false
    var hovered = false
    @ObservedObject private var appearance = AppearanceSettings.shared
    var body: some View {
        RoundedRectangle(cornerRadius: 7).fill(appearance.palette.surface)
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(appearance.palette.color.opacity(focused ? 0.85 : 0.25), lineWidth: focused ? 1.5 : 0.8))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View { configuration.textFieldStyle(.roundedBorder) }
}

struct BrewDashboardSurface: View {
    enum Placement { case card, readout, estimate, heading }
    @ObservedObject var appearance: AppearanceSettings
    var placement: Placement = .card
    var body: some View {
        Group {
            if placement == .card { BrewSurface(appearance: appearance) }
            else if placement == .estimate { BrewSurface(appearance: appearance).padding(.vertical, -8) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewSecondarySurface: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    var radius: CGFloat = 12
    var pointer: HelpBubblePointer? = nil
    var level = 1
    var providedPalette: AppearancePalette? = nil
    var body: some View {
        let palette = providedPalette ?? paletteOverride ?? appearance.palette
        let shape = BrewHelpBubbleShape(radius: radius, pointer: pointer)
        ZStack {
            palette.canvas
            if appearance.background.enabled, let image = appearance.backgroundImage {
                CroppedBackgroundImage(image: image, crop: appearance.background.panelCrop)
            }
            palette.surface.opacity(0.40)
        }.clipShape(shape).overlay(shape.stroke(palette.border, lineWidth: 0.8))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
