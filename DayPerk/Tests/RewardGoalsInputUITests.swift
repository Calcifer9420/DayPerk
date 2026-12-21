import SwiftUI
import Testing
@testable import DayPerk

struct RewardGoalsInputUITests {
    @Test func realGoalProgressHasAOneHundredPercentCeilingAndRetainsUnboundedLossesAndOriginalMoney() {
        let legacy = RewardGoalProgress(rawAmount: 450, amount: 450, targetAmount: 300, currencyCode: "CNY", isComplete: true)
        #expect(legacy.fraction == 1 && legacy.rawAmount == 450)
        let debt = RewardGoalProgress(rawAmount: -450, amount: -450, targetAmount: 300, currencyCode: "CNY", isComplete: false)
        #expect(debt.fraction == -1.5 && debt.rawAmount == -450)
    }

    @Test func percentageInputRequiresWholePercentagesAndAnExactTotal() {
        let first = UUID(), second = UUID()
        let ids = [first, second]
        #expect(RewardGoalAllocationInput.weights([first: "50", second: "50"], activeIDs: ids, locale: Locale(identifier: "en")) == [first: 50, second: 50])
        #expect(RewardGoalAllocationInput.weights([first: "1", second: "99"], activeIDs: ids, locale: Locale(identifier: "de")) == [first: 1, second: 99])
        for values in [[first: "0", second: "100"], [first: "-20", second: "120"], [first: "50", second: "40"],
            [first: "NaN", second: "50"], [first: "50"], [first: "12,5", second: "87,5"],
            [first: "33.3", second: "66.7"], [first: "50.0", second: "50"]] {
            #expect(RewardGoalAllocationInput.weights(values, activeIDs: ids, locale: Locale(identifier: "en")) == nil)
            #expect(RewardGoalAllocationInput.weights(values, activeIDs: ids, locale: Locale(identifier: "de")) == nil)
        }
        let third = UUID()
        #expect(RewardGoalAllocationInput.weights([first: "34", second: "33", third: "33"],
            activeIDs: [first, second, third], locale: Locale(identifier: "en")) == [first: 34, second: 33, third: 33])
    }

    @Test func signedProgressKeepsTheRealPercentageBeyondOneFullTrack() {
        let debt = RewardGoalProgressPresentation(fraction: -1.25, label: "−125 / 100", accent: .cyan)
        #expect(debt.isNegative && debt.magnitude == 1 && debt.percentage.contains("125"))
        let gain = RewardGoalProgressPresentation(fraction: 1.4, label: "140 / 100", accent: .cyan)
        #expect(!gain.isNegative && gain.magnitude == 1 && gain.percentage.contains("140"))
        let invalid = RewardGoalProgressPresentation(fraction: .nan, label: "0", accent: .cyan)
        #expect(invalid.magnitude == 0 && invalid.percentage.contains("0"))
    }

    @Test @MainActor func goalsFollowDataLockAndThePreviewUsesNoExtraWindowSize() {
        #expect(PreferencePage.goals.containsSalaryData)
        #expect(PreferencePage.goals.blocksContent(dataLocked: true, salaryUnlocked: true))
        #expect(!PreferencePage.goals.blocksContent(dataLocked: false, salaryUnlocked: false))
        #expect(PreferencesWindowLayout.sidebarWidth == 164)
    }

    @Test func everyGoalLabelIsTranslatedInEverySupportedLanguage() throws {
        let keys = ["goals.title", "goals.help", "goals.introduction", "goals.add", "goals.name", "goals.reward", "goals.target",
            "goals.check.help", "goals.error.percent", "goals.error.invalid", "goals.error.notification_denied", "goals.notification.body",
            "goals.allocation.weighted.help", "goals.allocation.priority.help", "goals.deadline.explanation", "goals.panel.show",
            "goals.panel.toggle", "goals.period.title", "goals.period.ongoing", "goals.period.fixed", "goals.period.range", "goals.period.from",
            "goals.period.range_label", "goals.period.start_label", "goals.card.more", "goals.check.title", "goals.negative", "goals.negative.help", "goals.notifications.help", "goals.allocation.share"]
            + RewardGoalCheckMode.allCases.map { "goals.check." + $0.rawValue }
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let value = bundle.localizedString(forKey: key, value: nil, table: nil)
                #expect(value != key && !value.isEmpty, Comment(rawValue: language.rawValue + ":" + key))
            }
        }
    }

    @Test @MainActor func celebrationProviderFallsBackToNativeConfettiAndSupportsInjection() {
        var called: [String] = []
        let catalog = RewardGoalCelebrationCatalog(providers: [
            "confetti": .init { _ in called.append("default"); return AnyView(EmptyView()) },
            "alternative": .init(duration: 8, reducedMotionDuration: 0.8) { _ in called.append("alternative"); return AnyView(EmptyView()) }
        ])
        _ = catalog.provider(for: "not-configured").render(Date())
        _ = catalog.provider(for: "alternative").render(Date())
        #expect(called == ["default", "alternative"])
        #expect(catalog.provider(for: "not-configured").displayDuration(reducedMotion: false) == ClockOutConfetti.duration)
        #expect(catalog.provider(for: "alternative").displayDuration(reducedMotion: false) == 8)
        #expect(catalog.provider(for: "alternative").displayDuration(reducedMotion: true) == 0.8)
        let invalid = RewardGoalCelebrationProvider(duration: .infinity, reducedMotionDuration: -1) { _ in AnyView(EmptyView()) }
        #expect(invalid.displayDuration(reducedMotion: false) == 0 && invalid.displayDuration(reducedMotion: true) == 0)
    }

    @Test @MainActor func disabledPanelGoalDoesNotAddSpacingOrChangeTheExistingPanelHeight() throws {
        let domain = "app.dayperk.tests.goal-panel-size." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = RewardGoalsController(defaults: defaults, notifications: GoalSizingNotifications())
        try controller.save(RewardGoal(name: "奖励", reward: "咖啡", targetAmount: 100, currencyCode: "CNY", startDay: "2026-12-01"))
        func height(includeSummary: Bool) throws -> Int {
            let content = VStack(spacing: 20) {
                Text("header")
                if includeSummary { RewardGoalsDashboardSummary(controller: controller, masked: false, open: {}) }
                Text("toolbar")
            }.frame(width: 430)
            let renderer = ImageRenderer(content: content)
            return try #require(renderer.cgImage).height
        }
        let original = try height(includeSummary: false)
        #expect(try height(includeSummary: true) == original)
        try controller.setShowsInPanel(true)
        #expect(try height(includeSummary: true) > original)
    }
}

private struct GoalSizingNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}
