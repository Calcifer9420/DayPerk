import SwiftUI

final class BrewRewardGoalPreviewPreferences: UserDataPreferences {
    private var values: [String: Any]

    init(values: [String: Any] = [:]) { self.values = values }
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values.removeValue(forKey: key) }
    func dictionaryRepresentation() -> [String: Any] { values }
    func persistentDomain(forName: String) -> [String: Any]? { values }
    func setPersistentDomain(_ domain: [String: Any], forName: String) { values = domain }
    @discardableResult func synchronize() -> Bool { true }
}

final class BrewRewardGoalPreviewNotifications: RewardGoalNotificationService {
    private(set) var simulatedAuthorizationRequests = 0
    private(set) var simulatedDeliveries: [RewardGoalCompletion] = []

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        simulatedAuthorizationRequests += 1
        completion(true)
    }

    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) {
        simulatedDeliveries.append(event)
        completion(nil)
    }

    func remove(_ id: UUID) {
        simulatedDeliveries.removeAll { $0.id == id }
    }
}

final class BrewRewardGoalPreviewSession: ObservableObject {
    private struct SeedText {
        var nameKey: String
        var rewardKey: String
        var name: String
        var reward: String
        var customizedName = false
        var customizedReward = false
    }

    let controller: RewardGoalsController
    let preferences: BrewRewardGoalPreviewPreferences
    let notifications: BrewRewardGoalPreviewNotifications
    private var seedTexts: [UUID: SeedText] = [:]
    private var isRelocalizing = false
    static let currencyCode = "CNY"
    static let businessDay = "2026-12-06"
    static let referenceDate = BrewStylePreviewSession.calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 18))!
    static let seedTextKeys = [
        (name: "goals.preview.clothes", reward: "goals.preview.clothing_reward"),
        (name: "goals.preview.game", reward: "goals.preview.gaming_reward"),
        (name: "goals.preview.dinner", reward: "goals.preview.dining_reward"),
        (name: "goals.preview.headphones", reward: "goals.preview.headphone_reward"),
        (name: "goals.preview.deadline_dinner", reward: "goals.preview.deadline_dining_reward"),
        (name: "goals.preview.cancelled_book", reward: "goals.preview.cancelled_book_reward")
    ]

    init() {
        let preferences = BrewRewardGoalPreviewPreferences()
        do {
            let data = Self.initialData()
            try data.validate()
            preferences.set(try JSONEncoder().encode(data), forKey: RewardGoalsController.storageKey)
        } catch {
            assertionFailure("奖励目标预览数据无效：\(error)")
        }
        self.preferences = preferences
        let notifications = BrewRewardGoalPreviewNotifications()
        self.notifications = notifications
        controller = RewardGoalsController(defaults: preferences, notifications: notifications, now: { Self.referenceDate })
        controller.updateSettlementContext(businessDay: Self.businessDay, isSettled: true, calendar: BrewStylePreviewSession.calendar)
        for (goal, keys) in zip(controller.goals, Self.seedTextKeys) {
            seedTexts[goal.id] = SeedText(nameKey: keys.name, rewardKey: keys.reward, name: goal.name, reward: goal.reward)
        }
        controller.configurationDidChange = { [weak self] in self?.configurationDidChange() }
    }

    var goalsView: some View {
        RewardGoalsView(controller: controller, currencyCode: Self.currencyCode,
            calendar: BrewStylePreviewSession.calendar, businessDay: Self.businessDay,
            compact: true, isTodaySettled: true)
            .environment(\.isRewardGoalPreview, true)
    }

    func relocalize(using localize: (String) -> String = L10n.text) {
        isRelocalizing = true
        defer { isRelocalizing = false }
        for id in controller.goals.map(\.id) {
            guard var goal = controller.goals.first(where: { $0.id == id }), var seed = seedTexts[id] else { continue }
            let previous = goal
            let name = localize(seed.nameKey), reward = localize(seed.rewardKey)
            if !seed.customizedName && goal.name == seed.name { goal.name = name }
            if !seed.customizedReward && goal.reward == seed.reward { goal.reward = reward }
            seed.name = name; seed.reward = reward
            seedTexts[id] = seed
            if goal != previous {
                do { try controller.save(goal) }
                catch { assertionFailure("奖励目标预览本地化失败：\(error)") }
            }
        }
    }

    private func configurationDidChange() {
        if !isRelocalizing {
            for goal in controller.goals {
                guard var seed = seedTexts[goal.id] else { continue }
                seed.customizedName = seed.customizedName || goal.name != seed.name
                seed.customizedReward = seed.customizedReward || goal.reward != seed.reward
                seedTexts[goal.id] = seed
            }
        }
        refresh()
    }

    private func refresh() {
        let settled = Self.referenceDate
        let previousSettlement = BrewStylePreviewSession.calendar.date(byAdding: .day, value: -1, to: settled)!
        controller.refresh(samples: [
            .init(day: "2026-12-05", currencyCode: Self.currencyCode, amount: 520, settledAt: previousSettlement),
            .init(day: Self.businessDay, currencyCode: Self.currencyCode, amount: -204, settledAt: settled)
        ],
            businessDay: Self.businessDay, calendar: BrewStylePreviewSession.calendar,
            at: settled, clockOut: true)
    }

    private static func initialData() -> RewardGoalsData {
        let first = RewardGoal(name: L10n.text(seedTextKeys[0].name), reward: L10n.text(seedTextKeys[0].reward),
            targetAmount: 300, currencyCode: currencyCode, startDay: "2026-12-01", deadlineDay: "2026-12-31", checkMode: .daily, weight: 34)
        let second = RewardGoal(name: L10n.text(seedTextKeys[1].name), reward: L10n.text(seedTextKeys[1].reward),
            targetAmount: 600, currencyCode: currencyCode, startDay: "2026-12-01", checkMode: .weekly, allowsNegative: true, weight: 33)
        let third = RewardGoal(name: L10n.text(seedTextKeys[2].name), reward: L10n.text(seedTextKeys[2].reward),
            targetAmount: 200, currencyCode: currencyCode, startDay: "2026-12-01", checkMode: .monthly, allowsNegative: true, weight: 33)
        let completed = RewardGoal(name: L10n.text(seedTextKeys[3].name), reward: L10n.text(seedTextKeys[3].reward),
            targetAmount: 400, currencyCode: currencyCode, startDay: "2026-12-01", checkMode: .daily,
            state: .completed,
            completedAt: BrewStylePreviewSession.calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 18)),
            completedAmount: 400)
        var expired = RewardGoal(name: L10n.text(seedTextKeys[4].name), reward: L10n.text(seedTextKeys[4].reward),
            targetAmount: 500, currencyCode: currencyCode, startDay: "2026-12-01", deadlineDay: "2026-12-05",
            checkMode: .daily, state: .failed)
        expired.failedAt = BrewStylePreviewSession.calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 18))
        expired.failedAmount = 120
        var cancelled = RewardGoal(name: L10n.text(seedTextKeys[5].name), reward: L10n.text(seedTextKeys[5].reward),
            targetAmount: 600, currencyCode: currencyCode, startDay: "2026-12-01", checkMode: .daily, state: .cancelled)
        cancelled.failedAt = referenceDate
        cancelled.failedAmount = 80
        cancelled.cancellationDisposition = .sevenDays
        cancelled.cancellationExpiresAt = BrewStylePreviewSession.calendar.date(byAdding: .day, value: 7, to: referenceDate)
        var data = RewardGoalsData(version: 4, goals: [first, second, third, completed, expired, cancelled], observations: [
            RewardGoalObservation(day: "2026-12-05", currencyCode: currencyCode, observedCents: 52000,
                allocations: [completed.runID.uuidString: 40000, expired.runID.uuidString: 12000]),
            RewardGoalObservation(day: businessDay, currencyCode: currencyCode, observedCents: -20400,
                allocations: [first.runID.uuidString: 18600, second.runID.uuidString: -12000, third.runID.uuidString: -27000])
        ], deliveredRunIDs: [completed.runID], scheduleTimeZoneID: BrewStylePreviewSession.calendar.timeZone.identifier)
        data.anonymousAdjustments = [.init(day: "2026-12-05", currencyCode: currencyCode, runID: cancelled.runID, cents: 8000)]
        data.anonymousConsumedCents = [currencyCode: -8000]
        let active = RewardGoalAllocationPolicy.snapshot(data)
        data.allocationPlans = [.init(effectiveDay: "2026-12-01", snapshot: active)]
        data.observations[0].allocationSnapshot = .init(mode: .weighted, shares: [
            .init(runID: completed.runID, currencyCode: currencyCode, startDay: completed.startDay, deadlineDay: completed.deadlineDay, weight: 77),
            .init(runID: expired.runID, currencyCode: currencyCode, startDay: expired.startDay, deadlineDay: expired.deadlineDay, weight: 23)
        ])
        data.observations[1].allocationSnapshot = active
        return data
    }
}

struct BrewRewardGoalPreview: View {
    @StateObject private var session = BrewRewardGoalPreviewSession()
    @ObservedObject private var language = LocalizationManager.shared

    var body: some View {
        session.goalsView
            .onChange(of: language.currentLanguage) { _, _ in session.relocalize() }
    }
}
