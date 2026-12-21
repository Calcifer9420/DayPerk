import Foundation
import Testing
@testable import DayPerk

@MainActor struct RewardGoalSettlementRulesTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        value.firstWeekday = 2
        return value
    }

    private func goal(_ name: String, target: Double = 1000, mode: RewardGoalCheckMode = .monthly, currency: String = "CNY") -> RewardGoal {
        RewardGoal(name: name, reward: "Reward", targetAmount: target, currencyCode: currency, startDay: "2026-12-01", checkMode: mode)
    }

    private func sample(_ day: String, _ amount: Double, settled: Bool = true) -> RewardGoalSample {
        RewardGoalSample(day: day, currencyCode: "CNY", amount: amount, settledAt: settled ? Date(timeIntervalSince1970: 1_800_000_000) : nil)
    }

    @Test func unclosedCurrentDayCannotCreateProgressAndDailyAchievementLocksAtClockOut() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A", target: 100, mode: .daily)
        try controller.save(a)
        controller.refresh(samples: [sample("2026-12-01", 800, settled: false)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 0 && controller.data.observations.isEmpty)
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.goals[0].state == .completed && controller.progress[a.id]?.amount == 100)
        controller.refresh(samples: [sample("2026-12-01", 20), sample("2026-12-02", -500)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.goals[0].state == .completed && controller.progress[a.id]?.amount == 100)
        try controller.data.validate()
    }

    @Test func reopenedCurrentDayAndLegacyHistoricalRecordsKeepTheirRecordedProgress() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A")
        try controller.save(a)
        controller.refresh(samples: [sample("2026-12-01", 60)], businessDay: "2026-12-01", calendar: calendar)
        let before = controller.data
        controller.refresh(samples: [sample("2026-12-01", 800, settled: false)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.data == before && controller.progress[a.id]?.rawAmount == 60)
        controller.refresh(samples: [sample("2026-12-01", 60, settled: false)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 60)
        controller.refresh(samples: [sample("2026-12-01", 40)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 40)
        try controller.data.validate()
    }

    @Test func weeklyAndMonthlyCanCompleteOnTheirSettledLastDayWithoutWaitingUntilTomorrow() throws {
        for (mode, lastDay) in [(RewardGoalCheckMode.weekly, "2026-12-06"), (.monthly, "2026-12-31")] {
            let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
            let a = goal("A", target: 100, mode: mode)
            try controller.save(a)
            controller.refresh(samples: [sample("2026-12-01", 60), sample(lastDay, 40, settled: false)], businessDay: lastDay, calendar: calendar)
            #expect(controller.goals[0].state == .active && controller.progress[a.id]?.rawAmount == 60)
            controller.refresh(samples: [sample("2026-12-01", 60), sample(lastDay, 40)], businessDay: lastDay, calendar: calendar)
            #expect(controller.goals[0].state == .completed && controller.progress[a.id]?.rawAmount == 100)
        }
    }

    @Test func aFixedDeadlineCompletesAtClockOutEvenOutsideItsWeeklyOrMonthlyBoundary() throws {
        for mode in [RewardGoalCheckMode.weekly, .monthly] {
            let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
            var a = goal("A", target: 100, mode: mode)
            a.deadlineDay = "2026-12-02"
            try controller.save(a)
            controller.refresh(samples: [sample("2026-12-01", 60), sample("2026-12-02", 40, settled: false)], businessDay: "2026-12-02", calendar: calendar)
            #expect(controller.goals[0].state == .active && controller.progress[a.id]?.rawAmount == 60)
            controller.refresh(samples: [sample("2026-12-01", 60), sample("2026-12-02", 40)], businessDay: "2026-12-02", calendar: calendar)
            #expect(controller.goals[0].state == .completed && controller.progress[a.id]?.rawAmount == 100)
            controller.refresh(samples: [sample("2026-12-01", 60), sample("2026-12-02", -500, settled: false)], businessDay: "2026-12-02", calendar: calendar)
            #expect(controller.goals[0].state == .completed && controller.progress[a.id]?.rawAmount == 100)
        }
    }

    @Test func aFixedDeadlineWaitsForTheUsersDecisionImmediatelyAfterAnUnsuccessfulClockOut() throws {
        for mode in [RewardGoalCheckMode.weekly, .monthly] {
            let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
            var a = goal("A", target: 100, mode: mode)
            a.deadlineDay = "2026-12-02"
            try controller.save(a)
            controller.refresh(samples: [sample("2026-12-01", 60), sample("2026-12-02", 20, settled: false)], businessDay: "2026-12-02", calendar: calendar)
            #expect(controller.goals[0].state == .active)
            controller.refresh(samples: [sample("2026-12-01", 60), sample("2026-12-02", 20)], businessDay: "2026-12-02", calendar: calendar)
            #expect(controller.goals[0].state == .failed && controller.progress[a.id]?.rawAmount == 80)
            let continuation = try controller.extend(a.id, deadlineDay: "2026-12-04")
            #expect(controller.goals[0].state == .failed && controller.goals[0].failedAmount == 80)
            #expect(controller.progress[a.id]?.rawAmount == 0 && controller.progress[continuation.id]?.rawAmount == 80)
        }
    }

    @Test func onlyDailyWeeklyAndMonthlyAreSelectableAndLegacyModesMigrateWithoutErasingTheLedger() throws {
        #expect(RewardGoalCheckMode.allCases == [.daily, .weekly, .monthly])
        for legacy in [RewardGoalCheckMode.continuous, .clockOut, .deadline] {
            let store = SettlementRulePreferences()
            var a = goal("A", mode: legacy)
            if legacy == .deadline { a.deadlineDay = "2026-12-31" }
            let observation = RewardGoalObservation(day: "2026-12-01", currencyCode: "CNY", observedCents: 6000, allocations: [a.runID.uuidString: 6000])
            var data = RewardGoalsData(goals: [a], observations: [observation])
            data.version = 1
            try store.persist([RewardGoalsController.storageKey: JSONEncoder().encode(data)])
            let controller = RewardGoalsController(defaults: store, notifications: SettlementRuleNotifications())
            let restored = controller.data.observations[0]
            #expect(controller.goals[0].checkMode == .daily && restored.observedCents == observation.observedCents)
            #expect(restored.allocations == observation.allocations && restored.availableCents == observation.availableCents)
            #expect(controller.progress[a.id]?.rawAmount == 60)
        }
    }

    @Test func newGoalsAndChangedWeightsOnlyAffectNewSettlementDeltas() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A"), b = goal("B")
        try controller.save(a)
        let first = sample("2026-12-01", 150)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        try controller.save(b)
        try controller.setAllocation(.weighted, weights: [a.id: 1, b.id: 3])
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 150 && controller.progress[b.id]?.rawAmount == 0)
        controller.refresh(samples: [first, sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 175 && controller.progress[b.id]?.rawAmount == 75)
        try controller.data.validate()
    }

    @Test func unassignedPastSurplusDoesNotGetAssignedWhenAnotherGoalIsAdded() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A", target: 100), b = goal("B")
        try controller.save(a)
        let first = sample("2026-12-01", 150)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        try controller.save(b)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[b.id]?.rawAmount == 0 && controller.data.observations[0].availableCents == 5000)
        controller.refresh(samples: [sample("2026-12-01", 170)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[b.id]?.rawAmount == 0 && controller.data.observations[0].availableCents == 7000)
        try controller.data.validate()
    }

    @Test func explicitPositiveTransferCompletesImmediatelyAndCannotBeSpentTwice() throws {
        let store = SettlementRulePreferences(), notifications = SettlementRuleNotifications()
        let controller = RewardGoalsController(defaults: store, notifications: notifications)
        let a = goal("A", target: 100), b = goal("B", target: 120)
        try controller.save(a); try controller.save(b)
        let first = sample("2026-12-01", 120)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.transferTargets(for: a.id).map(\.id) == [b.id])
        var completions = 0
        controller.didComplete = { _ in completions += 1 }
        let writes = store.writes
        try controller.remove(a.id, transferringTo: b.id)
        #expect(store.writes == writes + 1 && completions == 1)
        #expect(controller.goals.count == 1 && controller.goals[0].state == .completed)
        #expect(controller.progress[b.id]?.rawAmount == 120)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[b.id]?.rawAmount == 120 && completions == 1)
        #expect(throws: DayPerkInputError.self) { try controller.remove(a.id, transferringTo: b.id) }
        try controller.data.validate()
    }

    @Test func negativeTransferPreservesDebtEvenWhenTheDestinationClampsItsDisplayAtZero() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A"), b = goal("B")
        try controller.save(a); try controller.save(b)
        controller.refresh(samples: [sample("2026-12-01", -120)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.transferTargets(for: a.id).map(\.id) == [b.id])
        try controller.remove(a.id, transferringTo: b.id)
        #expect(controller.progress[b.id]?.rawAmount == -120 && controller.progress[b.id]?.amount == 0)
        #expect(controller.goals[0].state == .active)
        try controller.data.validate()
    }

    @Test func aCompletedSourceCanExplicitlyTransferItsConsumedBalanceToAnActiveGoal() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A", target: 100, mode: .daily), b = goal("B")
        try controller.save(a); try controller.save(b)
        controller.refresh(samples: [sample("2026-12-01", 200)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.goals.first(where: { $0.id == a.id })?.state == .completed)
        #expect(controller.transferTargets(for: a.id).map(\.id) == [b.id])
        try controller.remove(a.id, transferringTo: b.id)
        #expect(controller.progress[b.id]?.rawAmount == 200 && controller.goals[0].state == .active)
        try controller.data.validate()
    }

    @Test func transferCompletionRespectsPrivacyAndDeliversOnceAfterUnlock() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A", target: 100), b = goal("B", target: 120)
        try controller.save(a); try controller.save(b)
        let first = sample("2026-12-01", 120)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar, allowsPresentation: false)
        var completions = 0
        controller.didComplete = { _ in completions += 1 }
        try controller.remove(a.id, transferringTo: b.id)
        #expect(controller.goals[0].state == .completed && completions == 0 && controller.data.deliveredRunIDs.isEmpty)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        #expect(completions == 1 && controller.data.deliveredRunIDs == [b.runID])
    }

    @Test func deletingWithoutTransferConsumesBothPositiveAndNegativeAllocations() throws {
        for amount in [60.0, -60.0] {
            let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
            let a = goal("A"), b = goal("B")
            try controller.save(a)
            let first = sample("2026-12-01", amount)
            controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
            try controller.remove(a.id)
            try controller.save(b)
            controller.refresh(samples: [first, sample("2026-12-02", 60)], businessDay: "2026-12-02", calendar: calendar)
            #expect(controller.progress[b.id]?.rawAmount == 60)
            #expect(controller.data.observations[0].allocations[a.runID.uuidString] == nil && controller.data.observations[0].consumedCents == Int64(amount * 100) && controller.data.observations[0].availableCents == 0)
            try controller.data.validate()
        }
    }

    @Test func completedGoalCanBeRenamedWithoutReopeningItsLockedBalance() throws {
        let controller = RewardGoalsController(defaults: SettlementRulePreferences(), notifications: SettlementRuleNotifications())
        let a = goal("A", target: 100, mode: .daily)
        try controller.save(a)
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        let completed = controller.goals[0]
        var renamed = completed
        renamed.name = "Renamed"; renamed.reward = "Updated reward"
        try controller.save(renamed)
        #expect(controller.goals[0].name == "Renamed" && controller.goals[0].reward == "Updated reward")
        #expect(controller.goals[0].completedAt == completed.completedAt && controller.progress[a.id]?.amount == 100)
        renamed.targetAmount = 200
        #expect(throws: DayPerkInputError.self) { try controller.save(renamed) }
    }

    @Test func invalidOrFailedTransfersLeaveBothGoalsAndTheirAllocationsUntouched() throws {
        let store = SettlementRulePreferences()
        let controller = RewardGoalsController(defaults: store, notifications: SettlementRuleNotifications())
        let a = goal("A"), b = goal("B"), foreign = goal("USD", currency: "USD")
        try controller.save(a); try controller.save(b); try controller.save(foreign)
        controller.refresh(samples: [sample("2026-12-01", 120)], businessDay: "2026-12-01", calendar: calendar)
        let before = controller.data
        #expect(throws: DayPerkInputError.self) { try controller.remove(a.id, transferringTo: foreign.id) }
        #expect(controller.data == before)
        store.succeeds = false
        #expect(throws: (any Error).self) { try controller.remove(a.id, transferringTo: b.id) }
        #expect(controller.data == before)
    }
}

private struct SettlementRuleNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}

private final class SettlementRulePreferences: UserDataPreferences {
    var values: [String: Any] = [:]
    var succeeds = true
    var writes = 0
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value; writes += 1 }
    func removeObject(forKey key: String) { values[key] = nil }
    func dictionaryRepresentation() -> [String: Any] { values }
    func persistentDomain(forName: String) -> [String: Any]? { values }
    func setPersistentDomain(_ domain: [String: Any], forName: String) { values = domain }
    func synchronize() -> Bool { succeeds }
}
