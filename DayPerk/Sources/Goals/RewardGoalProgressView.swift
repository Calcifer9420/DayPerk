import SwiftUI

struct RewardGoalProgressLayers: Equatable {
    let completeLayers: Double
    let currentLayerFraction: Double
    let hasBaseLayer: Bool
    let baseColorStep: Int
    let currentColorStep: Int

    init(fraction: Double) {
        let absolute = fraction.isFinite ? abs(fraction) : 0
        let whole = absolute.rounded(.down)
        let remainder = absolute - whole
        let exact = remainder < 0.000000001
        completeLayers = whole
        currentLayerFraction = exact ? 0 : remainder
        hasBaseLayer = whole >= 1
        let step = Int(whole.truncatingRemainder(dividingBy: 4))
        baseColorStep = whole >= 1 ? (step + 3) % 4 : 0
        currentColorStep = step
    }
}

struct RewardGoalProgressPresentation {
    var fraction: Double
    var label: String
    var accent: Color
    var isNegative: Bool { fraction < 0 }
    var magnitude: Double { min(1, abs(fraction.isFinite ? fraction : 0)) }
    var layers: RewardGoalProgressLayers { RewardGoalProgressLayers(fraction: fraction) }
    var percentage: String { (fraction.isFinite ? fraction : 0).formatted(.percent.precision(.fractionLength(0))) }
}

struct RewardGoalProgressRenderer {
    var render: (RewardGoalProgressPresentation) -> AnyView
}

struct RewardGoalCheckboxRenderer {
    var render: (ToggleStyleConfiguration) -> AnyView
}

private struct RewardGoalCheckboxRendererKey: EnvironmentKey {
    static let defaultValue: RewardGoalCheckboxRenderer? = nil
}

private struct RewardGoalProgressRendererKey: EnvironmentKey {
    static let defaultValue: RewardGoalProgressRenderer? = nil
}

private struct RewardGoalReducedMotionKey: EnvironmentKey {
    static let defaultValue: Bool? = nil
}

private struct RewardGoalProgressAccentKey: EnvironmentKey {
    static let defaultValue = Color.accentColor
}

extension EnvironmentValues {
    var rewardGoalProgressAccent: Color {
        get { self[RewardGoalProgressAccentKey.self] }
        set { self[RewardGoalProgressAccentKey.self] = newValue }
    }
    var rewardGoalReducedMotionOverride: Bool? {
        get { self[RewardGoalReducedMotionKey.self] }
        set { self[RewardGoalReducedMotionKey.self] = newValue }
    }
    var rewardGoalCheckboxRenderer: RewardGoalCheckboxRenderer? {
        get { self[RewardGoalCheckboxRendererKey.self] }
        set { self[RewardGoalCheckboxRendererKey.self] = newValue }
    }
    var rewardGoalProgressRenderer: RewardGoalProgressRenderer? {
        get { self[RewardGoalProgressRendererKey.self] }
        set { self[RewardGoalProgressRendererKey.self] = newValue }
    }
}

struct RewardGoalCheckboxStyle: ToggleStyle {
    @Environment(\.rewardGoalCheckboxRenderer) private var renderer
    func makeBody(configuration: Configuration) -> some View {
        Group {
            if let renderer { renderer.render(configuration) }
            else { Toggle(configuration).toggleStyle(.checkbox) }
        }
    }
}

struct RewardGoalProgressView: View {
    var fraction: Double
    var label: String
    var accent: Color?
    @Environment(\.rewardGoalProgressAccent) private var themeAccent
    @Environment(\.rewardGoalProgressRenderer) private var renderer
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.rewardGoalReducedMotionOverride) private var reducedMotionOverride
    private var reduceMotion: Bool { reducedMotionOverride ?? systemReduceMotion }

    @Environment(\.rewardGoalDangerColor) private var danger

    var body: some View {
        let resolvedAccent = accent ?? themeAccent
        let presentation = RewardGoalProgressPresentation(fraction: fraction, label: label, accent: resolvedAccent)
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(label).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Text(presentation.percentage).monospacedDigit().fontWeight(.semibold)
                    .foregroundStyle(presentation.isNegative ? danger : resolvedAccent)
                    .fixedSize(horizontal: true, vertical: false).layoutPriority(1)
            }.font(.caption)
            Group {
                if let renderer { renderer.render(presentation) }
                else { RewardGoalDefaultTrack(presentation: presentation) }
            }.frame(height: 28)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: fraction)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel(label).accessibilityValue(presentation.percentage)
    }
}

struct RewardGoalDefaultTrack: View {
    var presentation: RewardGoalProgressPresentation
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.rewardGoalReducedMotionOverride) private var reducedMotionOverride
    private var reduceMotion: Bool { reducedMotionOverride ?? systemReduceMotion }
    @State private var hovered = false
    @State private var flowing = false
    @Environment(\.rewardGoalDangerColor) private var danger
    private var color: Color { presentation.isNegative ? danger : presentation.accent }
    private var layers: RewardGoalProgressLayers { presentation.layers }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: presentation.isNegative ? .trailing : .leading) {
                Capsule().fill(color.opacity(0.13))
                Capsule().strokeBorder(color.opacity(0.42), lineWidth: 1)
                if layers.hasBaseLayer {
                    layer(layers.baseColorStep).frame(width: geometry.size.width)
                        .opacity(layers.currentLayerFraction > 0 ? 0.3 : 1)
                }
                if layers.currentLayerFraction > 0 {
                    layer(layers.currentColorStep).frame(width: geometry.size.width * layers.currentLayerFraction)
                }
                if hovered {
                    Capsule().strokeBorder(color.opacity(0.6), lineWidth: 1)
                }
            }.frame(height: 12).frame(maxHeight: .infinity)
        }.onHover { hovered = $0 }
            .onAppear { updateMotion() }.onChange(of: reduceMotion) { _, _ in updateMotion() }
            .help(L10n.text(presentation.isNegative ? "goals.progress.loss" : "goals.progress.gain"))
    }

    private func layer(_ step: Int) -> some View {
        let shade: Color = presentation.isNegative
            ? [Color(red: 0.93, green: 0.27, blue: 0.34), Color(red: 1, green: 0.43, blue: 0.38),
               Color(red: 0.96, green: 0.35, blue: 0.58), Color(red: 1, green: 0.46, blue: 0.49)][step]
            : presentation.accent
        return Capsule().fill(LinearGradient(colors: [shade.opacity(0.75), shade], startPoint: .top, endPoint: .bottom))
            .overlay {
                Capsule().strokeBorder(.white.opacity(flowing ? 0.26 : 0.12), lineWidth: 1)
            }
    }

    private func updateMotion() {
        flowing = false
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { flowing = true }
    }
}

struct RewardGoalProgressSummary: View {
    let goal: RewardGoal
    let progress: RewardGoalProgress?
    var masked = false
    var accent: Color?

    var body: some View {
        RewardGoalProgressView(fraction: masked ? 0 : (progress?.fraction ?? 0), label: amountLabel, accent: accent)
    }

    private var amountLabel: String {
        guard !masked else { return "•••• / ••••" }
        let amount = progress?.amount ?? 0
        let locale = LocalizationManager.shared.currentLocale
        return amount.formatted(.currency(code: goal.currencyCode).locale(locale)) + " / "
            + goal.targetAmount.formatted(.currency(code: goal.currencyCode).locale(locale))
    }
}
