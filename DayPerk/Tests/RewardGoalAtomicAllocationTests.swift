import Foundation
import Testing
@testable import DayPerk

@MainActor struct RewardGoalAtomicAllocationTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        value.firstWeekday = 2
        return value
    }
    private func goal(_ name: String, target: Double = 1000, start: String = "2026-12-01", currency: String = "CNY") -> RewardGoal {
        RewardGoal(name: name, reward: "Reward", targetAmount: target, currencyCode: currency, startDay: start, checkMode: .monthly)
    }
    private func sample(_ day: String, _ amount: Double, settled: Bool = true) -> RewardGoalSample {
        .init(day: day, currencyCode: "CNY", amount: amount, settledAt: settled ? Date(timeIntervalSince1970: 1_800_000_000) : nil)
    }
    private func seeded(_ goals: [RewardGoal], allocations: [String: Int64]) throws -> (RewardGoalsController, AtomicAllocationPreferences) {
        let store = AtomicAllocationPreferences()
        let observed = allocations.values.reduce(0, +)
        var data = RewardGoalsData(goals: goals, observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: observed, allocations: allocations)])
        data.version = 1
        try data.validate()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        return (RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications()), store)
    }
    private func fresh(_ goals: [RewardGoal]) throws -> RewardGoalsController {
        let controller = RewardGoalsController(defaults: AtomicAllocationPreferences(), notifications: AtomicAllocationNotifications())
        for goal in goals { try controller.save(goal) }
        return controller
    }

    @Test func multipleSignedSourcesAreImportedWithTheEditedFieldsInOneAtomicSave() throws {
        var a = goal("A", target: 100)
        let b = goal("B"), c = goal("C")
        let (controller, store) = try seeded([a, b, c], allocations: [b.runID.uuidString: 12000, c.runID.uuidString: -7000])
        let originalEntries = controller.data.observations
        #expect(controller.importSources(for: a.id).map(\.id) == [b.id, c.id])
        var completions = 0
        controller.didComplete = { _ in completions += 1 }
        a.name = "Edited A"; a.reward = "Edited reward"
        try controller.save(a, importingFrom: [b.id, c.id])
        #expect(store.writes == 1 && completions == 0)
        #expect(controller.goals.count == 3 && controller.goals[0].name == "Edited A")
        #expect(controller.progress[a.id]?.rawAmount == 50 && controller.goals[0].state == .active)
        #expect(controller.progress[b.id]?.rawAmount == 0 && controller.progress[c.id]?.rawAmount == 0)
        #expect(controller.data.observations == originalEntries && controller.data.manualTransfers?.count == 2)
        #expect(throws: DayPerkInputError.self) { try controller.save(controller.goals[0], importingFrom: [b.id]) }
        #expect(store.writes == 1)
        let restored = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
        #expect(restored.progress == controller.progress)
        try restored.data.validate()
    }

    @Test func failedOrInvalidMultiSourceSaveNeverPartiallyImportsOrChangesTheTarget() throws {
        let a = goal("A", target: 100), b = goal("B"), c = goal("C")
        let (controller, store) = try seeded([a, b, c], allocations: [b.runID.uuidString: 12000, c.runID.uuidString: -7000])
        let before = controller.data
        var edited = a; edited.name = "Unsaved"
        #expect(throws: DayPerkInputError.self) { try controller.save(edited, importingFrom: [b.id, UUID()]) }
        #expect(throws: DayPerkInputError.self) { try controller.save(edited, importingFrom: [b.id, b.id]) }
        #expect(throws: DayPerkInputError.self) { try controller.save(edited, importingFrom: [a.id]) }
        #expect(controller.data == before && store.writes == 0)
        let savedBytes = store.values[RewardGoalsController.storageKey] as? Data
        store.succeeds = false
        #expect(throws: (any Error).self) { try controller.save(edited, importingFrom: [b.id, c.id]) }
        #expect(controller.data == before && store.values[RewardGoalsController.storageKey] as? Data == savedBytes)
    }

    @Test func awaitingSourcesRemainPresentAndAnImportCanCompleteTheTargetExactlyOnce() throws {
        let a = goal("A", target: 110)
        var b = goal("B")
        b.state = .awaitingDecision; b.deadlineDay = "2026-12-01"
        let (controller, store) = try seeded([a, b], allocations: [b.runID.uuidString: 11000])
        #expect(controller.importSources(for: a.id).map(\.id) == [b.id])
        var completions = 0
        controller.didComplete = { _ in completions += 1 }
        try controller.save(a, importingFrom: [b.id])
        #expect(completions == 1 && controller.goals[0].state == .completed)
        #expect(controller.progress[a.id]?.rawAmount == 110 && controller.progress[b.id]?.rawAmount == 0)
        #expect(controller.goals[1].state == .failed && store.writes == 1)
        let restored = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
        restored.didComplete = { _ in completions += 1 }
        restored.refresh(samples: [sample("2026-12-01", 110)], businessDay: "2026-12-02", calendar: calendar)
        #expect(completions == 1 && restored.progress[a.id]?.rawAmount == 110)
    }

    @Test func completedForeignAndZeroSourcesRemainInvalidWhileFutureActiveTargetsCanImport() throws {
        let a = goal("A"), zero = goal("Zero"), foreign = goal("USD", currency: "USD")
        var completed = goal("Completed", target: 100)
        completed.state = .completed; completed.completedAt = Date(); completed.completedAmount = 100
        let (controller, _) = try seeded([a, zero, foreign, completed], allocations: [completed.runID.uuidString: 10000])
        #expect(controller.importSources(for: a.id).isEmpty)
        for source in [zero.id, foreign.id, completed.id] {
            #expect(throws: DayPerkInputError.self) { try controller.save(a, importingFrom: [source]) }
        }
        let b = goal("B")
        var future = goal("Future", start: "2026-12-05")
        let (futureController, _) = try seeded([future, b], allocations: [b.runID.uuidString: 10000])
        #expect(futureController.importSources(for: future.id).map(\.id) == [b.id])
        future.reward = "Imported"
        try futureController.save(future, importingFrom: [b.id])
        #expect(futureController.progress[future.id]?.rawAmount == 100 && futureController.progress[b.id]?.rawAmount == 0)
    }

    @Test func tomorrowKeepsTodaysSnapshotAndLaterHistoricalCorrectionsUseTheOriginalPolicy() throws {
        let a = goal("A"), b = goal("B")
        let controller = try fresh([a, b])
        try controller.setAllocation(.weighted, weights: [a.id: 60, b.id: 40], businessDay: "2026-12-01", timing: .today)
        let first = sample("2026-12-01", 100)
        controller.refresh(samples: [first, sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar)
        let todaySnapshot = controller.data.observations[1].allocationSnapshot
        try controller.setAllocation(.weighted, weights: [a.id: 20, b.id: 80], businessDay: "2026-12-02", timing: .tomorrow)
        controller.refresh(samples: [first, sample("2026-12-02", 800, settled: false)], businessDay: "2026-12-02", calendar: calendar)
        controller.refresh(samples: [first, sample("2026-12-02", 120)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 132 && controller.progress[b.id]?.rawAmount == 88)
        #expect(controller.data.observations[1].allocationSnapshot == todaySnapshot)
        controller.refresh(samples: [first, sample("2026-12-02", 120), sample("2026-12-03", 100)], businessDay: "2026-12-03", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 152 && controller.progress[b.id]?.rawAmount == 168)
        controller.refresh(samples: [sample("2026-12-01", 200), sample("2026-12-02", 120), sample("2026-12-03", 100)], businessDay: "2026-12-03", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 212 && controller.progress[b.id]?.rawAmount == 208)
        try controller.data.validate()
    }

    @Test func reallocationOnlyChangesTodaysSettlementAndPreservesEveryManualTransfer() throws {
        let a = goal("A"), b = goal("B"), c = goal("C")
        let controller = try fresh([a, b, c])
        controller.refresh(samples: [sample("2026-12-01", 300)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 102 && controller.progress[b.id]?.rawAmount == 99)
        try controller.save(controller.goals[0], importingFrom: [b.id])
        let transfers = controller.data.manualTransfers
        try controller.setAllocation(.weighted, weights: [a.id: 10, b.id: 20, c.id: 70], businessDay: "2026-12-01", timing: .today)
        #expect(controller.data.manualTransfers == transfers)
        #expect(controller.progress[a.id]?.rawAmount == 129 && controller.progress[b.id]?.rawAmount == -39 && controller.progress[c.id]?.rawAmount == 210)
        #expect(controller.progress[b.id]?.amount == 0)
        try controller.data.validate()
    }

    @Test func explicitTodayPolicyLeavesEarlierDaysUntouchedAndIsReusedForTodaysNextDelta() throws {
        let a = goal("A"), b = goal("B")
        let controller = try fresh([a, b])
        try controller.setAllocation(.weighted, weights: [a.id: 60, b.id: 40], businessDay: "2026-12-01", timing: .today)
        let first = sample("2026-12-01", 100)
        controller.refresh(samples: [first, sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar)
        let history = controller.data.observations[0]
        try controller.setAllocation(.weighted, weights: [a.id: 20, b.id: 80], businessDay: "2026-12-02", timing: .today)
        #expect(controller.data.observations[0] == history)
        #expect(controller.progress[a.id]?.rawAmount == 80 && controller.progress[b.id]?.rawAmount == 120)
        controller.refresh(samples: [first, sample("2026-12-02", 150)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 90 && controller.progress[b.id]?.rawAmount == 160)
    }

    @Test func completedAndDeletedAllocationsDoNotReappearInTodaysRedistribution() throws {
        var a = goal("A", target: 100)
        a.checkMode = .daily
        let b = goal("B"), c = goal("C"), d = goal("D")
        let controller = try fresh([a, b, c])
        controller.refresh(samples: [sample("2026-12-01", 300)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.goals[0].state == .completed)
        try controller.remove(b.id)
        try controller.save(d)
        #expect(controller.progress[d.id]?.rawAmount == 0)
        try controller.setAllocation(.weighted, weights: [c.id: 50, d.id: 50], businessDay: "2026-12-01", timing: .today)
        #expect(controller.progress[a.id]?.rawAmount == 100 && controller.progress[c.id]?.rawAmount == 50 && controller.progress[d.id]?.rawAmount == 50)
        #expect(controller.data.observations[0].allocations[b.runID.uuidString] == nil && controller.data.observations[0].consumedCents == 10000)
        try controller.data.validate()
    }

    @Test func addingTheFifthDayGoalDoesNotRedistributeTheFirstFourDays() throws {
        let a = goal("A"), b = goal("B", start: "2026-12-05")
        let controller = try fresh([a])
        let old = (1 ... 4).map { sample("2026-12-0" + String($0), 100) }
        controller.refresh(samples: old, businessDay: "2026-12-04", calendar: calendar)
        let history = controller.data.observations
        try controller.save(b)
        try controller.setAllocation(.weighted, weights: [a.id: 50, b.id: 50], businessDay: "2026-12-05", timing: .today)
        controller.refresh(samples: old + [sample("2026-12-05", 100)], businessDay: "2026-12-05", calendar: calendar)
        #expect(Array(controller.data.observations.prefix(4)) == history)
        #expect(controller.progress[a.id]?.rawAmount == 450 && controller.progress[b.id]?.rawAmount == 50)
    }

    @Test func integerPercentagesAndSingleCentProfitsAndLossesRemainConservative() throws {
        let goals = [goal("A"), goal("B"), goal("C")]
        let weights = RewardGoalAllocationPercentages.weights(for: goals)
        #expect(goals.map { weights[$0.id]! } == [34, 33, 33])
        let controller = try fresh(goals)
        #expect(throws: DayPerkInputError.self) { try controller.setAllocation(.weighted, weights: [goals[0].id: 33.5, goals[1].id: 33.5, goals[2].id: 33], businessDay: "2026-12-01", timing: .today) }
        controller.refresh(samples: [sample("2026-12-01", 0.01)], businessDay: "2026-12-01", calendar: calendar)
        #expect(goals.reduce(0) { $0 + RewardGoalAllocation.amount($1, in: controller.data) } == 1)
        try controller.setAllocation(.weighted, weights: [goals[0].id: 1, goals[1].id: 1, goals[2].id: 98], businessDay: "2026-12-01", timing: .today)
        controller.refresh(samples: [sample("2026-12-01", 0.01), sample("2026-12-02", -0.01)], businessDay: "2026-12-02", calendar: calendar)
        #expect(goals.reduce(0) { $0 + RewardGoalAllocation.amount($1, in: controller.data) } == 0)
        try controller.data.validate()
    }

    @Test func legacyTodayBaselineIsPreservedWhileOnlyItsNewSettlementLayerIsReallocated() throws {
        let a = goal("A"), b = goal("B")
        let (controller, _) = try seeded([a, b], allocations: [a.runID.uuidString: 8000, b.runID.uuidString: 2000])
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.hasFrozenAllocationBaseline(on: "2026-12-01"))
        try controller.setAllocation(.weighted, weights: [a.id: 20, b.id: 80], businessDay: "2026-12-01", timing: .today)
        #expect(controller.progress[a.id]?.rawAmount == 80 && controller.progress[b.id]?.rawAmount == 20)
        controller.refresh(samples: [sample("2026-12-01", 150)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 90 && controller.progress[b.id]?.rawAmount == 60)
        try controller.data.validate()
    }

    @Test func todaysReallocationCannotSpendMoneyAlreadyUsedToRepayHistoricalDebt() throws {
        var a = goal("Completed", target: 100)
        a.checkMode = .daily
        let b = goal("B", start: "2026-12-03")
        let controller = try fresh([a])
        let first = sample("2026-12-01", 100), corrected = sample("2026-12-01", 0), payment = sample("2026-12-03", 50)
        controller.refresh(samples: [first], businessDay: "2026-12-01", calendar: calendar)
        controller.refresh(samples: [corrected], businessDay: "2026-12-02", calendar: calendar)
        try controller.save(b)
        controller.refresh(samples: [corrected, payment], businessDay: "2026-12-03", calendar: calendar)
        #expect(controller.progress[b.id]?.rawAmount == 0)
        let history = controller.data.observations.filter { $0.day < "2026-12-03" }
        try controller.setAllocation(.weighted, weights: [b.id: 100], businessDay: "2026-12-03", timing: .today)
        #expect(controller.progress[b.id]?.rawAmount == 0 && controller.data.observations.filter { $0.day < "2026-12-03" } == history)
        try controller.data.validate()

        let store = AtomicAllocationPreferences()
        var legacy = RewardGoalsData(goals: [goal("Legacy")], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: -10000, availableCents: -10000)])
        legacy.version = 1
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(legacy)
        let migrated = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
        migrated.refresh(samples: [sample("2026-12-01", -50)], businessDay: "2026-12-01", calendar: calendar)
        try migrated.setAllocation(.weighted, weights: [legacy.goals[0].id: 100], businessDay: "2026-12-01", timing: .today)
        #expect(migrated.progress[legacy.goals[0].id]?.rawAmount == 0 && migrated.data.observations[0].availableCents == -5000)
        try migrated.data.validate()
    }

    @Test func eachCurrencyUsesItsOwnIntegerHundredPercentPolicy() throws {
        let a = goal("CNY"), b = goal("USD", currency: "USD")
        let controller = try fresh([a, b])
        #expect(throws: DayPerkInputError.self) { try controller.setAllocation(.weighted, weights: [a.id: 50, b.id: 50], businessDay: "2026-12-01", timing: .today) }
        try controller.setAllocation(.weighted, weights: [a.id: 100, b.id: 100], businessDay: "2026-12-01", timing: .today)
        #expect(controller.data.allocationPlans?.last?.snapshot.shares.map(\.weight) == [100, 100])
    }

    @Test func reopeningThenChangingThePolicyOnlyAppliesToTheNextClockOutDelta() throws {
        var a = goal("A", target: 90)
        a.checkMode = .daily
        let b = goal("B")
        let controller = try fresh([a, b])
        try controller.setAllocation(.weighted, weights: [a.id: 60, b.id: 40], businessDay: "2026-12-01", timing: .today)
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        var events = 0
        controller.didComplete = { _ in events += 1 }
        let before = controller.data
        controller.updateSettlementContext(businessDay: "2026-12-01", isSettled: false, calendar: calendar)
        #expect(controller.data == before)
        try controller.setAllocation(.weighted, weights: [a.id: 90, b.id: 10], businessDay: "2026-12-01", timing: .today)
        #expect(controller.progress[a.id]?.rawAmount == 60 && controller.progress[b.id]?.rawAmount == 40)
        #expect(controller.goals[0].state == .active && events == 0)
        controller.refresh(samples: [sample("2026-12-01", 800, settled: false)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.goals[0].state == .active && events == 0)
        controller.refresh(samples: [sample("2026-12-01", 140)], businessDay: "2026-12-01", calendar: calendar, clockOut: true)
        #expect(controller.progress[a.id]?.rawAmount == 90 && controller.progress[b.id]?.rawAmount == 50)
        #expect(controller.goals[0].state == .completed && events == 1)
        controller.refresh(samples: [sample("2026-12-01", 140)], businessDay: "2026-12-01", calendar: calendar, clockOut: true)
        #expect(events == 1)
    }

    @Test func configurationAndBusinessDayContextChangesCannotAccrueUnsettledIncome() throws {
        let a = goal("A"), b = goal("B")
        let controller = try fresh([a, b])
        try controller.setAllocation(.weighted, weights: [a.id: 60, b.id: 40], businessDay: "2026-12-01", timing: .today)
        let old = sample("2026-12-01", 100)
        controller.refresh(samples: [old], businessDay: "2026-12-01", calendar: calendar)
        let before = controller.data
        controller.updateSettlementContext(businessDay: "2026-12-02", isSettled: false, calendar: calendar)
        #expect(controller.data == before)
        var edited = controller.goals[0]; edited.name = "Renamed"
        try controller.save(edited)
        #expect(controller.data.observations == before.observations && controller.data.allocationPlans == before.allocationPlans)
        try controller.setAllocation(.weighted, weights: [a.id: 1, b.id: 99], businessDay: "2026-12-02", timing: .today)
        controller.refresh(samples: [old, sample("2026-12-02", 800, settled: false)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 60 && controller.progress[b.id]?.rawAmount == 40)
        controller.refresh(samples: [old, sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar, clockOut: true)
        #expect(controller.progress[a.id]?.rawAmount == 61 && controller.progress[b.id]?.rawAmount == 139)
    }

    @Test func historicalFractionalPolicyIsNotRewrittenByANewIntegerPolicy() throws {
        var a = goal("A"), b = goal("B")
        a.weight = 33.5; b.weight = 66.5
        let snapshot = RewardGoalAllocationSnapshot(mode: .weighted, shares: [a, b].map {
            .init(runID: $0.runID, currencyCode: "CNY", startDay: $0.startDay, deadlineDay: nil, weight: $0.weight)
        })
        let store = AtomicAllocationPreferences()
        let data = RewardGoalsData(goals: [a, b], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 10000,
            allocations: [a.runID.uuidString: 3350, b.runID.uuidString: 6650], allocationSnapshot: snapshot)],
            allocationPlans: [.init(effectiveDay: "2026-12-01", snapshot: snapshot)])
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        let controller = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-02", calendar: calendar)
        try controller.setAllocation(.weighted, weights: [a.id: 40, b.id: 60], businessDay: "2026-12-02", timing: .today)
        controller.refresh(samples: [sample("2026-12-01", 200), sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar)
        #expect(controller.data.observations[0].allocationSnapshot == snapshot)
        #expect(controller.progress[a.id]?.rawAmount == 107 && controller.progress[b.id]?.rawAmount == 193)
    }

    @Test func addingAndReorderingGoalsDuringAReopenedDayOnlyChangesSubsequentDeltas() throws {
        let a = goal("A"), b = goal("B")
        let controller = try fresh([a])
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        controller.updateSettlementContext(businessDay: "2026-12-01", isSettled: false, calendar: calendar)
        try controller.save(b)
        #expect(controller.progress[a.id]?.rawAmount == 100 && controller.progress[b.id]?.rawAmount == 0)
        controller.refresh(samples: [sample("2026-12-01", 120)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 110 && controller.progress[b.id]?.rawAmount == 10)
        controller.updateSettlementContext(businessDay: "2026-12-01", isSettled: false, calendar: calendar)
        try controller.setAllocation(.priority, weights: [:], businessDay: "2026-12-01", timing: .today)
        try controller.move(b.id, offset: -1)
        controller.refresh(samples: [sample("2026-12-01", 150)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 110 && controller.progress[b.id]?.rawAmount == 40)
    }

    @Test func mathematicallyBalancedButUnsafeIntegerAmountsAreRejectedAtTheStorageBoundary() throws {
        let a = goal("A")
        for version in [1, 2] {
            var data = RewardGoalsData(goals: [a], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: -1,
                allocations: [a.runID.uuidString: .min], availableCents: .max)])
            data.version = version
            #expect(throws: DayPerkInputError.self) { try data.validate() }
            let store = AtomicAllocationPreferences()
            store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
            let controller = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
            #expect(controller.goals.isEmpty && controller.lastError != nil)
            #expect(throws: DayPerkInputError.self) { try controller.save(a) }
            #expect(store.writes == 1 && store.values.keys.contains { $0.hasPrefix(RewardGoalsController.storageKey + StorageKeys.unreadableMarker) })
        }
        var data = RewardGoalsData(goals: [a], observations: [
            .init(day: "2026-12-01", currencyCode: "CNY", observedCents: 100_000_000_000_000, allocations: [a.runID.uuidString: 100_000_000_000_000]),
            .init(day: "2026-12-02", currencyCode: "CNY", observedCents: 100_000_000_000_000, allocations: [a.runID.uuidString: 100_000_000_000_000])
        ])
        #expect(throws: DayPerkInputError.self) { try data.validate() }
        data = RewardGoalsData(goals: [a], manualTransfers: [.init(day: "2026-12-01", currencyCode: "CNY", sourceRunID: a.runID, targetRunID: UUID(), cents: .min)])
        #expect(throws: DayPerkInputError.self) { try data.validate() }
        data = RewardGoalsData(goals: [a], observations: [.init(day: "2026-12-01", currencyCode: "CNY", baseline: .init(observedCents: -1,
            allocations: [a.runID.uuidString: .min], availableCents: .max))])
        #expect(throws: DayPerkInputError.self) { try data.validate() }
    }

    @Test func afterOneGoalCompletesTheRemainingNewDeltaUsesTheDisplayedIntegerPercentages() throws {
        var a = goal("A", target: 33)
        a.checkMode = .daily
        let b = goal("B"), c = goal("C")
        let controller = try fresh([a, b, c])
        try controller.setAllocation(.weighted, weights: [a.id: 33, b.id: 33, c.id: 34], businessDay: "2026-12-01", timing: .today)
        controller.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.goals[0].state == .completed)
        let displayed = RewardGoalAllocationPercentages.weights(for: controller.goals.filter { $0.state == .active })
        #expect(displayed[b.id] == 49 && displayed[c.id] == 51)
        controller.refresh(samples: [sample("2026-12-01", 200)], businessDay: "2026-12-01", calendar: calendar)
        #expect(controller.progress[a.id]?.rawAmount == 33 && controller.progress[b.id]?.rawAmount == 82 && controller.progress[c.id]?.rawAmount == 85)
        try controller.data.validate()
    }

    @Test func legacyCrossDayDebtMigrationAndCurrentVersionRoundTripPreserveTheLedger() throws {
        let a = goal("A")
        var legacy = RewardGoalsData(goals: [a], observations: [
            .init(day: "2026-12-01", currencyCode: "CNY", observedCents: 10000),
            .init(day: "2026-12-02", currencyCode: "CNY", observedCents: -20000, availableCents: -10000)
        ])
        legacy.version = 1
        try legacy.validate()
        let store = AtomicAllocationPreferences()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(legacy)
        let controller = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
        #expect(controller.data.version == 4 && controller.data.observations.map(\.observedCents) == [10000, -20000])
        #expect(controller.data.observations.map(\.availableCents) == [0, -10000])
        try controller.data.validate()
        var edited = controller.goals[0]; edited.name = "V2"
        try controller.save(edited)
        let encoded = try #require(store.values[RewardGoalsController.storageKey] as? Data)
        let decoded = try JSONDecoder().decode(RewardGoalsData.self, from: encoded)
        #expect(decoded.version == 4 && decoded == controller.data)
        var corrupted = decoded
        corrupted.manualTransfers = [.init(day: "2026-12-01", currencyCode: "USD", sourceRunID: a.runID, targetRunID: UUID(), cents: 1)]
        #expect(throws: DayPerkInputError.self) { try corrupted.validate() }
        corrupted = decoded; corrupted.version = 1
        #expect(throws: DayPerkInputError.self) { try corrupted.validate() }
    }

    @Test func backupAndRestoreAcceptLegacyGoalsAndPreserveEveryVersionTwoPlanAndTransfer() throws {
        let a = goal("A"), b = goal("B")
        let (controller, store) = try seeded([a, b], allocations: [b.runID.uuidString: 7000])
        try controller.save(a, importingFrom: [b.id])
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: image)
        let restoredStore = AtomicAllocationPreferences()
        try AppDataBackup.restore(archive, defaults: restoredStore, domain: "app.dayperk.tests.atomic-backup", backgroundURL: image)
        let restored = RewardGoalsController(defaults: restoredStore, notifications: AtomicAllocationNotifications())
        #expect(restored.data == controller.data && restored.progress == controller.progress)
        var legacy = RewardGoalsData(goals: [a])
        legacy.version = 1
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(legacy)
        let oldArchive = try AppDataBackup.create(defaults: store, backgroundURL: image)
        try AppDataBackup.restore(oldArchive, defaults: restoredStore, domain: "app.dayperk.tests.atomic-backup", backgroundURL: image)
        let migrated = RewardGoalsController(defaults: restoredStore, notifications: AtomicAllocationNotifications())
        #expect(migrated.data.version == 4 && migrated.goals.map(\.id) == [a.id])
    }

    @Test func balancedImportThatWouldOverflowACutoffSubsetIsRejectedBeforeAllocation() throws {
        let a = goal("A", start: "1900-01-01"), b = goal("B", start: "1900-01-01")
        let unit: Int64 = 100_000_000_000_000
        var observations: [RewardGoalObservation] = []
        var transfers: [RewardGoalTransfer] = []
        var adjustments: [RewardGoalAnonymousAdjustment] = []
        for index in 0 ..< 25000 {
            let month = index / 28 % 12 + 1, day = index % 28 + 1
            let before = String(format: "%04d-%02d-%02d", 1900 + index / 336, month, day)
            let after = String(format: "%04d-%02d-%02d", 2100 + index / 336, month, day)
            observations.append(.init(day: before, currencyCode: "CNY", observedCents: unit, allocations: [a.runID.uuidString: unit]))
            observations.append(.init(day: after, currencyCode: "CNY", observedCents: -unit, allocations: [a.runID.uuidString: -unit]))
            transfers.append(.init(day: "2000-01-01", currencyCode: "CNY", sourceRunID: b.runID, targetRunID: a.runID, cents: unit))
            transfers.append(.init(day: "2100-01-01", currencyCode: "CNY", sourceRunID: b.runID, targetRunID: a.runID, cents: -unit))
        }
        for _ in 0 ..< 50000 {
            adjustments.append(.init(day: "2000-01-01", currencyCode: "CNY", runID: a.runID, cents: unit))
            adjustments.append(.init(day: "2100-01-01", currencyCode: "CNY", runID: a.runID, cents: -unit))
        }
        let data = RewardGoalsData(goals: [a, b], observations: observations, manualTransfers: transfers, anonymousAdjustments: adjustments)
        let positiveSubset = UInt64(unit) * 100000
        #expect(positiveSubset > UInt64(Int64.max))
        #expect(RewardGoalAllocation.balances(in: data).values.allSatisfy { $0 == 0 })
        #expect(throws: DayPerkInputError.self) { try data.validate() }
        let store = AtomicAllocationPreferences()
        let bytes = try JSONEncoder().encode(data)
        #expect(bytes.count < 50 * 1024 * 1024)
        store.values[RewardGoalsController.storageKey] = bytes
        let controller = RewardGoalsController(defaults: store, notifications: AtomicAllocationNotifications())
        #expect(controller.goals.isEmpty && controller.lastError != nil && store.writes == 1)
        #expect(throws: DayPerkInputError.self) { try controller.save(a) }
        #expect(store.values[RewardGoalsController.storageKey] as? Data == bytes)
    }

    @Test func exposureCountsTheFrozenBaselineSeparatelyAndPreservesNormalSignedTransfers() throws {
        let a = goal("A"), b = goal("B")
        let amount: Int64 = 75_000_000_000_000
        let entry = RewardGoalObservation(day: "2026-12-01", currencyCode: "CNY", observedCents: amount,
            allocations: [a.runID.uuidString: amount], baseline: .init(observedCents: amount, allocations: [a.runID.uuidString: amount], availableCents: 0))
        try RewardGoalsData(goals: [a], observations: [entry]).validate()
        var second = entry
        second.day = "2026-12-02"; second.observedCents = 0; second.allocations = [:]
        second.baseline = .init(observedCents: -amount, allocations: [a.runID.uuidString: -amount], availableCents: 0)
        var first = entry
        first.observedCents = 0; first.allocations = [:]
        #expect(throws: DayPerkInputError.self) { try RewardGoalsData(goals: [a], observations: [first, second]).validate() }
        for cents: Int64 in [10000, -10000] {
            let normal = RewardGoalsData(goals: [a, b], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: cents, allocations: [a.runID.uuidString: cents])],
                manualTransfers: [.init(day: "2026-12-01", currencyCode: "CNY", sourceRunID: a.runID, targetRunID: b.runID, cents: cents)])
            try normal.validate()
            #expect(RewardGoalAllocation.amount(a, in: normal) == 0 && RewardGoalAllocation.amount(b, in: normal) == cents)
        }
    }
}

private struct AtomicAllocationNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}

private final class AtomicAllocationPreferences: UserDataPreferences {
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
