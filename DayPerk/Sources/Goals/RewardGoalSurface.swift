import SwiftUI

enum RewardGoalSurfaceRole: CaseIterable {
    case editor, card, badge, metadata, toolbar
}

struct RewardGoalSurfaceRenderer {
    var render: (RewardGoalSurfaceRole) -> AnyView
}

struct RewardGoalControlsRenderer {
    var render: (AnyView) -> AnyView
}

private struct RewardGoalSurfaceRendererKey: EnvironmentKey {
    static let defaultValue: RewardGoalSurfaceRenderer? = nil
}

private struct RewardGoalControlsRendererKey: EnvironmentKey {
    static let defaultValue: RewardGoalControlsRenderer? = nil
}

private struct RewardGoalStatusColorKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    var rewardGoalDangerColor: Color { (brewPaletteOverride ?? AppearanceSettings.shared.palette).danger }
    var rewardGoalStatusColor: Color? {
        get { self[RewardGoalStatusColorKey.self] }
        set { self[RewardGoalStatusColorKey.self] = newValue }
    }
    var rewardGoalSurfaceRenderer: RewardGoalSurfaceRenderer? {
        get { self[RewardGoalSurfaceRendererKey.self] }
        set { self[RewardGoalSurfaceRendererKey.self] = newValue }
    }
    var rewardGoalControlsRenderer: RewardGoalControlsRenderer? {
        get { self[RewardGoalControlsRendererKey.self] }
        set { self[RewardGoalControlsRendererKey.self] = newValue }
    }
}

struct RewardGoalStatusBadge: View {
    var state: RewardGoalState
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride

    var color: Color {
        let palette = paletteOverride ?? appearance.palette
        return switch state {
        case .active, .completed:
            palette.success
        case .failed, .awaitingDecision:
            palette.danger
        case .cancelled:
            palette.isDark ? Color(white: 0.72) : Color(white: 0.38)
        }
    }

    var body: some View {
        Button {} label: { Text(state.title).foregroundStyle(color).frame(height: 20) }
            .tint(color).environment(\.rewardGoalStatusColor, color)
            .allowsHitTesting(false).focusable(false)
            .accessibilityRepresentation { Text(state.title) }
            .accessibilityIdentifier("goals.status." + state.rawValue)
    }
}

extension View {
    func rewardGoalSurface(_ role: RewardGoalSurfaceRole) -> some View { modifier(RewardGoalSurfaceModifier(role: role)) }
    func rewardGoalControls() -> some View { modifier(RewardGoalControlsModifier()) }
}

private struct RewardGoalSurfaceModifier: ViewModifier {
    var role: RewardGoalSurfaceRole
    @Environment(\.rewardGoalSurfaceRenderer) private var renderer
    @Environment(\.rewardGoalProgressAccent) private var accent

    func body(content: Content) -> some View {
        content.background {
            Group {
                if let renderer { renderer.render(role) }
                else {
                    switch role {
                    case .editor: Color(nsColor: .windowBackgroundColor)
                    case .card:
                        RoundedRectangle(cornerRadius: 12).fill(.background.opacity(0.35))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.12), lineWidth: 1))
                    case .badge: Capsule().fill(accent.opacity(0.12))
                    case .metadata: RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.06))
                    case .toolbar: RoundedRectangle(cornerRadius: 10).fill(.background.opacity(0.22))
                    }
                }
            }.allowsHitTesting(false)
        }
    }
}

private struct RewardGoalControlsModifier: ViewModifier {
    @Environment(\.rewardGoalControlsRenderer) private var renderer
    func body(content: Content) -> some View {
        if let renderer { renderer.render(AnyView(content)) }
        else { AnyView(content.buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())) }
    }
}
