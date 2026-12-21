import Foundation

#if DAYPERK_LOCAL_PREVIEW
enum LocalPreviewScenarios {
    static let storageKey = "localPreviewScenariosV1"

    struct Label: Codable {
        var id: UUID
        var nameKey: String
        var rewardKey: String
        var name: String
        var reward: String
    }

    static func install(defaults: any UserDataPreferences = UserDataStore.shared,
                        bundleID: String? = Bundle.main.bundleIdentifier,
                        localTestingEnabled: Bool = LocalPreviewMode.enabled,
                        currencyCode: String, calendar: Calendar, now: Date = Date(),
                        localize: (String) -> String = L10n.text) throws {
        guard localTestingEnabled, LocalPreviewMode.isLocalTestBundle(bundleID), defaults.object(forKey: storageKey) == nil else { return }
        var data = RewardGoalsData()
        if let existing = defaults.object(forKey: RewardGoalsController.storageKey) {
            guard let bytes = existing as? Data else { throw CocoaError(.propertyListReadCorrupt) }
            data = try JSONDecoder().decode(RewardGoalsData.self, from: bytes)
        }
        try data.validate()
        try RewardGoalAllocationPolicy.migrate(&data)
        guard data.goals.count <= 9994, data.goals.filter({ $0.state == .active }).count <= 97 else { return }
        let previous = data
        let today = WorkPlan().businessDayStart(for: now, calendar: calendar)
        func day(_ offset: Int) -> String {
            WorkPlan.dayKey(calendar.date(byAdding: .day, value: offset, to: today)!, calendar: calendar)
        }
        let ended = calendar.date(byAdding: .day, value: -1, to: today)!
        let keys = [
            ("goals.preview.clothes", "goals.preview.clothing_reward"),
            ("goals.preview.game", "goals.preview.gaming_reward"),
            ("goals.preview.dinner", "goals.preview.dining_reward"),
            ("goals.preview.headphones", "goals.preview.headphone_reward"),
            ("goals.preview.deadline_dinner", "goals.preview.deadline_dining_reward"),
            ("goals.preview.cancelled_book", "goals.preview.cancelled_book_reward")
        ]
        var goals = keys.enumerated().map { index, key in
            RewardGoal(name: localize(key.0), reward: localize(key.1),
                targetAmount: [300.0, 600, 200, 400, 500, 600][index], currencyCode: currencyCode,
                startDay: day(index < 3 ? 0 : -7), checkMode: [.daily, .weekly, .monthly, .daily, .daily, .daily][index],
                allowsNegative: index == 1 || index == 2, weight: index == 0 ? 34 : 33)
        }
        goals[0].deadlineDay = day(24)
        goals[3].state = .completed; goals[3].completedAt = ended; goals[3].completedAmount = 400
        goals[4].state = .failed; goals[4].deadlineDay = day(-1); goals[4].failedAt = ended; goals[4].failedAmount = 120
        goals[5].state = .cancelled; goals[5].failedAt = now; goals[5].failedAmount = 80
        goals[5].cancellationDisposition = .sevenDays
        goals[5].cancellationExpiresAt = calendar.date(byAdding: .day, value: 7, to: now)
        data.goals.insert(contentsOf: goals, at: 0)
        data.deliveredRunIDs.insert(goals[3].runID)
        let amounts: [Int64] = [18600, -12000, -27000, 40000, 12000, 8000]
        var adjustments = data.anonymousAdjustments ?? []
        adjustments += zip(goals, amounts).map { goal, cents in
            RewardGoalAnonymousAdjustment(day: goal.state == .active ? day(0) : day(-1), currencyCode: currencyCode, runID: goal.runID, cents: cents)
        }
        data.anonymousAdjustments = adjustments
        var consumed = data.anonymousConsumedCents ?? [:]
        consumed[currencyCode, default: 0] -= amounts.reduce(0, +)
        data.anonymousConsumedCents = consumed
        if previous.goals.isEmpty { data.scheduleTimeZoneID = calendar.timeZone.identifier }
        let baselineDay = day(-730)
        if !(data.allocationPlans ?? []).contains(where: { $0.effectiveDay <= baselineDay }) {
            data.allocationPlans = [.init(effectiveDay: baselineDay, snapshot: RewardGoalAllocationPolicy.snapshot(on: baselineDay, in: previous))]
                + (data.allocationPlans ?? [])
        }
        RewardGoalAllocationPolicy.recordStructure(previous: previous, next: &data, day: day(0))
        try data.validate()
        let labels = zip(goals, keys).map { goal, key in
            Label(id: goal.id, nameKey: key.0, rewardKey: key.1, name: goal.name, reward: goal.reward)
        }
        try defaults.persist([
            RewardGoalsController.storageKey: try JSONEncoder().encode(data),
            storageKey: try JSONEncoder().encode(labels)
        ])
    }

    static func relocalize(controller: RewardGoalsController, defaults: any UserDataPreferences = UserDataStore.shared,
                           bundleID: String? = Bundle.main.bundleIdentifier,
                           localTestingEnabled: Bool = LocalPreviewMode.enabled,
                           localize: (String) -> String = L10n.text) throws {
        guard localTestingEnabled, LocalPreviewMode.isLocalTestBundle(bundleID),
              let bytes = defaults.data(forKey: storageKey) else { return }
        var labels = try JSONDecoder().decode([Label].self, from: bytes)
        for index in labels.indices {
            guard var goal = controller.goals.first(where: { $0.id == labels[index].id }) else { continue }
            let previous = goal
            let name = localize(labels[index].nameKey), reward = localize(labels[index].rewardKey)
            if goal.name == labels[index].name { goal.name = name; labels[index].name = name }
            if goal.reward == labels[index].reward { goal.reward = reward; labels[index].reward = reward }
            if previous != goal { try controller.save(goal) }
        }
        try defaults.persist([storageKey: try JSONEncoder().encode(labels)])
    }
}
#endif
