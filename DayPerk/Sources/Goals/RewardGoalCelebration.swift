import SwiftUI

struct RewardGoalCelebrationProvider {
    var duration: TimeInterval = ClockOutConfetti.duration
    var reducedMotionDuration: TimeInterval = 1.2
    var render: (Date) -> AnyView

    func displayDuration(reducedMotion: Bool) -> TimeInterval {
        let value = reducedMotion ? reducedMotionDuration : duration
        return value.isFinite ? max(0, value) : 0
    }
}

struct RewardGoalCelebrationCatalog {
    var providers: [String: RewardGoalCelebrationProvider] = [
        "confetti": .init { AnyView(RewardGoalConfettiCelebration(started: $0)) }
    ]

    func provider(for styleID: String) -> RewardGoalCelebrationProvider {
        providers[styleID] ?? providers["confetti"] ?? .init { AnyView(RewardGoalConfettiCelebration(started: $0)) }
    }
}

struct RewardGoalConfettiCelebration: View {
    var started: Date
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.rewardGoalReducedMotionOverride) private var reducedMotionOverride
    var body: some View {
        Group {
            if reducedMotionOverride ?? systemReduceMotion {
                Canvas { context, size in ClockOutConfetti.draw(in: context, size: size, elapsed: 0.8) }
            } else { ClockOutCelebration(started: started) }
        }
    }
}

private struct RewardGoalCelebrationStyleKey: EnvironmentKey {
    static let defaultValue = "confetti"
}

private struct RewardGoalCelebrationCatalogKey: EnvironmentKey {
    static let defaultValue = RewardGoalCelebrationCatalog()
}

extension EnvironmentValues {
    var rewardGoalCelebrationStyleID: String {
        get { self[RewardGoalCelebrationStyleKey.self] }
        set { self[RewardGoalCelebrationStyleKey.self] = newValue }
    }
    var rewardGoalCelebrationCatalog: RewardGoalCelebrationCatalog {
        get { self[RewardGoalCelebrationCatalogKey.self] }
        set { self[RewardGoalCelebrationCatalogKey.self] = newValue }
    }
}

struct RewardGoalCelebration: View {
    var started: Date
    @Environment(\.rewardGoalCelebrationStyleID) private var styleID
    @Environment(\.rewardGoalCelebrationCatalog) private var catalog
    var body: some View { catalog.provider(for: styleID).render(started).allowsHitTesting(false).accessibilityHidden(true) }
}

struct RewardGoalsCelebrationOverlay: ViewModifier {
    @ObservedObject var controller: RewardGoalsController
    var enabled = true
    @Environment(\.rewardGoalCelebrationStyleID) private var styleID
    @Environment(\.rewardGoalCelebrationCatalog) private var catalog
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.rewardGoalReducedMotionOverride) private var reducedMotionOverride
    @State private var visible: Date?
    @State private var dismissal: Task<Void, Never>?
    private var displayDuration: TimeInterval {
        catalog.provider(for: styleID).displayDuration(reducedMotion: reducedMotionOverride ?? systemReduceMotion)
    }

    func body(content: Content) -> some View {
        content.overlay {
            if enabled, let visible { RewardGoalCelebration(started: visible).clipped() }
        }.onChange(of: controller.completionCelebration) { _, date in
            dismissal?.cancel()
            guard enabled, let date else { visible = nil; return }
            visible = date
            scheduleDismissal(started: date)
        }.onChange(of: enabled) { _, enabled in if !enabled { visible = nil; dismissal?.cancel() } }
            .onChange(of: displayDuration) { _, _ in if let visible { scheduleDismissal(started: visible) } }
            .onDisappear { dismissal?.cancel(); visible = nil }
    }

    private func scheduleDismissal(started: Date) {
        dismissal?.cancel()
        let elapsed = max(0, Date().timeIntervalSince(started))
        let remaining = max(0, displayDuration - elapsed)
        dismissal = Task { @MainActor in
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            visible = nil
            controller.clearCompletionCelebration()
        }
    }
}
