import Foundation
import Testing
@testable import DayPerk

#if DAYPERK_LOCAL_PREVIEW
struct LocalPreviewScenariosTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }

    @Test func formalAndUnrecognizedBundlesAreNeverSeeded() throws {
        for identifier in ["com.mini.Paytick.Paytick", "app.dayperk.mac", "app.dayperk.local-pay.clone", nil] {
            let defaults = try #require(UserDefaults(suiteName: "scenarios-" + UUID().uuidString))
            defaults.set("真实名称", forKey: "sentinel")
            try LocalPreviewScenarios.install(defaults: defaults, bundleID: identifier, localTestingEnabled: true, currencyCode: "CNY", calendar: calendar)
            #expect(defaults.data(forKey: RewardGoalsController.storageKey) == nil)
            #expect(defaults.data(forKey: LocalPreviewScenarios.storageKey) == nil)
            #expect(defaults.string(forKey: "sentinel") == "真实名称")
        }
        let defaults = try #require(UserDefaults(suiteName: "scenarios-disabled-" + UUID().uuidString))
        try LocalPreviewScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier, localTestingEnabled: false, currencyCode: "USD", calendar: calendar)
        #expect(defaults.data(forKey: RewardGoalsController.storageKey) == nil)
    }

    @Test func bothTestBundlesAddSixUsableStatesWithoutOverwritingExistingDataOrRepeating() throws {
        for identifier in [LocalPreviewMode.bundleIdentifier, LocalPreviewMode.paidBundleIdentifier] {
            let defaults = try #require(UserDefaults(suiteName: "scenarios-data-" + UUID().uuidString))
            let existing = RewardGoal(name: "用户已有目标", reward: "保留内容", targetAmount: 123.45, currencyCode: "USD", startDay: "2026-01-01")
            let before = RewardGoalsData(goals: [existing])
            defaults.set(try JSONEncoder().encode(before), forKey: RewardGoalsController.storageKey)
            defaults.set("de", forKey: "appLanguage")
            defaults.set(Data([1, 2, 3]), forKey: "manualWorkTrackingV1")
            let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 12))!
            try LocalPreviewScenarios.install(defaults: defaults, bundleID: identifier, localTestingEnabled: true,
                currencyCode: "USD", calendar: calendar, now: now, localize: { "de:" + $0 })
            let data = try JSONDecoder().decode(RewardGoalsData.self, from: #require(defaults.data(forKey: RewardGoalsController.storageKey)))
            try data.validate()
            #expect(data.goals.count == 7 && data.goals.last == existing)
            #expect(data.goals.prefix(6).map(\.state) == [.active, .active, .active, .completed, .failed, .cancelled])
            #expect(data.goals.prefix(6).allSatisfy { $0.name.hasPrefix("de:") && $0.currencyCode == "USD" })
            #expect(Array(data.goals.prefix(3)).map { Double(RewardGoalAllocation.amount($0, in: data)) / 100 / $0.targetAmount } == [0.62, -0.2, -1.35])
            #expect(data.goals[4].deadlineDay == "2026-12-05" && data.goals[0].deadlineDay == "2026-12-30")
            #expect(data.goals[5].cancellationDisposition == .sevenDays && data.goals[5].failedAt == now)
            #expect(data.goals[5].cancellationExpiresAt == calendar.date(byAdding: .day, value: 7, to: now))
            #expect(defaults.string(forKey: "appLanguage") == "de")
            #expect(defaults.data(forKey: "manualWorkTrackingV1") == Data([1, 2, 3]))
            let bytes = defaults.data(forKey: RewardGoalsController.storageKey)
            try LocalPreviewScenarios.install(defaults: defaults, bundleID: identifier, localTestingEnabled: true,
                currencyCode: "CNY", calendar: calendar, now: now.addingTimeInterval(86400))
            #expect(defaults.data(forKey: RewardGoalsController.storageKey) == bytes)
            let controller = RewardGoalsController(defaults: defaults, notifications: ScenarioNotifications(), now: { now })
            controller.refresh(samples: [
                .init(day: "2026-12-03", currencyCode: "USD", amount: 12_345, settledAt: now.addingTimeInterval(-3 * 86400)),
                .init(day: "2026-12-05", currencyCode: "USD", amount: -9_876, settledAt: now.addingTimeInterval(-86400)),
                .init(day: "2026-12-06", currencyCode: "USD", amount: 0)
            ], businessDay: "2026-12-06", calendar: calendar, at: now)
            #expect(controller.goals.prefix(6).map(\.state) == data.goals.prefix(6).map(\.state))
            #expect(controller.progress[data.goals[0].id]?.fraction == 0.62)
            #expect(controller.progress[data.goals[1].id]?.fraction == -0.2)
            #expect(controller.progress[data.goals[2].id]?.fraction == -1.35)
            #expect(controller.progress[data.goals[3].id]?.amount == 400)
            try controller.remove(data.goals[0].id)
            try controller.data.validate()
            try LocalPreviewScenarios.install(defaults: defaults, bundleID: identifier, localTestingEnabled: true,
                currencyCode: "USD", calendar: calendar, now: now)
            #expect(!controller.goals.contains { $0.id == data.goals[0].id })
        }
    }

    @Test func oldUnallocatedLossDoesNotAbsorbTheNewSampleGoalsNextSettlement() throws {
        let defaults = try #require(UserDefaults(suiteName: "scenarios-old-loss-" + UUID().uuidString))
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 12))!
        try LocalPreviewScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier, localTestingEnabled: true,
            currencyCode: "USD", calendar: calendar, now: now)
        let controller = RewardGoalsController(defaults: defaults, notifications: ScenarioNotifications(), now: { now })
        let old = RewardGoalSample(day: "2026-12-05", currencyCode: "USD", amount: -9_876, settledAt: now.addingTimeInterval(-86400))
        controller.refresh(samples: [old], businessDay: "2026-12-06", calendar: calendar, at: now)
        let active = Array(controller.goals.prefix(3))
        #expect(active.map { controller.progress[$0.id]?.amount } == [186, -120, -270])
        let settled = RewardGoalSample(day: "2026-12-06", currencyCode: "USD", amount: 100, settledAt: now)
        controller.refresh(samples: [old, settled], businessDay: "2026-12-06", calendar: calendar, at: now, clockOut: true)
        #expect(active.map { controller.progress[$0.id]?.amount } == [220, -87, -237])
        #expect(controller.data.observations.first { $0.day == old.day }?.availableCents == -987600)
        try controller.data.validate()
    }

    @Test func languageChangesTranslateOnlyUneditedSampleLabelsAndKeepUserInputAndProgress() throws {
        let defaults = try #require(UserDefaults(suiteName: "scenarios-language-" + UUID().uuidString))
        try LocalPreviewScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier, localTestingEnabled: true,
            currencyCode: "CNY", calendar: calendar, localize: { "en:" + $0 })
        let controller = RewardGoalsController(defaults: defaults, notifications: ScenarioNotifications())
        var edited = controller.goals[0]
        edited.name = "我自己写的名称"
        try controller.save(edited)
        let amounts = RewardGoalAllocation.balances(in: controller.data)
        try LocalPreviewScenarios.relocalize(controller: controller, defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier,
            localTestingEnabled: true, localize: { "de:" + $0 })
        #expect(controller.goals[0].name == edited.name && controller.goals[0].reward.hasPrefix("de:"))
        #expect(controller.goals.dropFirst().allSatisfy { $0.name.hasPrefix("de:") && $0.reward.hasPrefix("de:") })
        #expect(RewardGoalAllocation.balances(in: controller.data) == amounts)
        try LocalPreviewScenarios.relocalize(controller: controller, defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier,
            localTestingEnabled: true, localize: { "ja:" + $0 })
        #expect(controller.goals[0].name == edited.name && controller.goals[0].reward.hasPrefix("ja:"))
        #expect(controller.goals.dropFirst().allSatisfy { $0.name.hasPrefix("ja:") && $0.reward.hasPrefix("ja:") })
    }

    @Test func corruptExistingGoalsRemainUntouched() throws {
        for invalid: Any in [Data([1, 2, 3]), "损坏的原始内容", ["保留": "原值"]] {
            let defaults = try #require(UserDefaults(suiteName: "scenarios-corrupt-" + UUID().uuidString))
            defaults.set(invalid, forKey: RewardGoalsController.storageKey)
            #expect(throws: Error.self) {
                try LocalPreviewScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.paidBundleIdentifier,
                    localTestingEnabled: true, currencyCode: "CNY", calendar: calendar)
            }
            #expect(NSDictionary(dictionary: ["value": defaults.object(forKey: RewardGoalsController.storageKey)!])
                .isEqual(to: ["value": invalid]))
            #expect(defaults.object(forKey: LocalPreviewScenarios.storageKey) == nil)
        }
    }
}

private struct ScenarioNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}
#endif
