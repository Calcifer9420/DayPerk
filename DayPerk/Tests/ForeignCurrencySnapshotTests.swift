import Foundation
import Testing
@testable import DayPerk

struct ForeignCurrencySnapshotTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ day: Int, _ hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }
    private var plan: WorkPlan {
        WorkPlan(startMinute: 540, endMinute: 1020, ratePerSecond: 2, dayStartMinute: 0,
                 grossRatePerSecond: 4, defaultDailyExpectedIncome: 800, currencyCode: "CNY")
    }

    @Test func changingCurrentDayCurrencyImmediatelyAppliesTheSelectedPlanWithoutWaitingForTheNextTick() {
        for (settled, explicit) in [(false, false), (false, true), (true, true)] {
            let old = WorkDayTotal(id: "2026-11-24", seconds: 100, earned: 25, expectedIncome: 120,
                currencyCode: "USD", settledAt: settled ? date(24) : nil)
            var state = WorkTrackingState(days: [old])
            state.reprice(using: plan, at: date(24, 20), calendar: calendar, updateCurrentDay: explicit)
            #expect(state.days[0].currencyCode == "CNY" && state.days[0].earned == 200 && state.days[0].expectedIncome == 800)
            #expect(state.days[0].settledAt == old.settledAt)
        }
    }

    @MainActor @Test func repeatingClockOutCannotOverwriteAFrozenForeignOrCurrentCurrencyIncomeSnapshot() throws {
        for code in ["USD", "CNY"] {
            let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-repeat-settlement-" + UUID().uuidString))
            let settled = WorkDayTotal(id: "2026-11-24", seconds: 100, earned: 25, expectedIncome: 120,
                currencyCode: code, settledAt: date(24))
            try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(WorkTrackingState(days: [settled]))])
            let controller = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
            defer { controller.shutdown() }
            controller.updatePlan(plan, at: date(24, 19))
            let before = controller.state.days[0]
            var calls = 0
            controller.finishToday(at: date(24, 20)) { _ in calls += 1; return 800 }
            #expect(calls == 0)
            #expect(controller.state.days[0] == before)
            let restored = try JSONDecoder().decode(WorkTrackingState.self, from: #require(store.data(forKey: "manualWorkTrackingV1")))
            #expect(restored.days[0] == before)
        }
    }

    @MainActor @Test func explicitlyUpdatingASettledCurrentDayStillUpdatesItsSnapshotBeforeAnyRepeatedClockOut() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-explicit-settlement-" + UUID().uuidString))
        let settled = WorkDayTotal(id: "2026-11-24", seconds: 100, earned: 25, expectedIncome: 120,
            currencyCode: "CNY", settledAt: date(24))
        try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(WorkTrackingState(days: [settled]))])
        let controller = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
        defer { controller.shutdown() }
        controller.updatePlan(plan, at: date(24, 19), updateCurrentDay: true)
        #expect(controller.state.days[0].expectedIncome == 800 && controller.state.days[0].earned == 200)
        var calls = 0
        controller.finishToday(at: date(24, 20)) { _ in calls += 1; return 999 }
        #expect(calls == 0 && controller.state.days[0].expectedIncome == 800 && controller.state.days[0].earned == 200)
    }

    @MainActor @Test func firstSettlementAndReopenedWorkStillComputeANewIncomeSnapshotExactlyOnce() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-new-settlement-" + UUID().uuidString))
        let controller = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
        defer { controller.shutdown() }
        var current = plan
        current.automation.bridgeShortPauses = false
        current.automation.discardShortSessions = false
        let start = date(24, 16)
        controller.updatePlan(current, at: start)
        controller.setWorking(true, at: start)
        var calls = 0
        controller.finishToday(at: start.addingTimeInterval(60)) { _ in calls += 1; return 120 }
        #expect(calls == 1 && controller.state.days[0].expectedIncome == 120)
        controller.finishToday(at: start.addingTimeInterval(120)) { _ in calls += 1; return 999 }
        #expect(calls == 1 && controller.state.days[0].expectedIncome == 120)
        controller.setWorking(true, at: start.addingTimeInterval(180))
        controller.finishToday(at: start.addingTimeInterval(240)) { _ in calls += 1; return 240 }
        #expect(calls == 2 && controller.state.days[0].expectedIncome == 240 && controller.state.days[0].seconds == 120)
    }

    @Test func aMissingForeignExpectedIncomeSnapshotNeverComesFromTheCurrentCurrencyPlan() {
        let old = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, manualAdjustment: 5, currencyCode: "USD", settledAt: date(23))
        var state = WorkTrackingState(days: [old])
        state.reprice(using: plan, at: date(24, 12), calendar: calendar)
        #expect(state.days[0].currencyCode == "USD" && state.days[0].expectedIncome == nil)
        #expect(state.days[0].earned == 25 && state.days[0].manualAdjustment == 5 && state.days[0].ratePerSecond == 0.2)
        #expect(state.days[0].grossRatePerSecond == nil && state.days[0].settledAt == old.settledAt)
    }

    @Test func settledForeignSnapshotsRemainFrozenDuringPassiveCurrentDayRefresh() {
        let old = WorkDayTotal(id: "2026-11-24", seconds: 100, earned: 25, manualAdjustment: 5, expectedIncome: 120,
                               grossRatePerSecond: 0.3, referenceSeconds: 7200, currencyCode: "USD", settledAt: date(24))
        var state = WorkTrackingState(days: [old])
        state.reprice(using: plan, at: date(24, 20), calendar: calendar, refreshHistory: true)
        #expect(state.days[0].currencyCode == "USD" && state.days[0].expectedIncome == 120)
        #expect(state.days[0].earned == 25 && state.days[0].manualAdjustment == 5 && state.days[0].referenceSeconds == 7200)
        #expect(state.days[0].grossRatePerSecond == 0.3 && state.days[0].settledAt == old.settledAt)
    }

    @Test func aZeroDurationForeignRecordRetainsUnknownRatesInsteadOfBorrowingCurrentCurrencyValues() {
        var day = WorkDayTotal(id: "2026-11-23", manualAdjustment: 5, currencyCode: "USD")
        var current = plan
        current.expectedIncomes[day.id] = 1234
        current.dayGrossRates[day.id] = 10
        current.overtimeDates[day.id] = 3
        current.stamp(&day, calendar: calendar, preservingExisting: true)
        #expect(day.currencyCode == "USD" && day.ratePerSecond == nil && day.expectedIncome == nil)
        #expect(day.grossRatePerSecond == nil && day.overtimeMultiplier == nil && day.manualAdjustment == 5)
    }

    @Test func theCurrencyGuardAppliesToPauseRollbackAndSessionBaselinesToo() {
        let old = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, manualAdjustment: 5, currencyCode: "USD")
        let pause = WorkPause(at: date(23), days: [old], sessionBaseline: [old])
        var state = WorkTrackingState(days: [old], sessionBaseline: [old], pendingPause: pause, pendingClockOut: pause)
        state.reprice(using: plan, at: date(24, 12), calendar: calendar, refreshHistory: true, leaveChangedDays: [old.id], correctedDays: [old.id])
        let copies = state.days + (state.sessionBaseline ?? []) + (state.pendingPause?.days ?? []) + (state.pendingPause?.sessionBaseline ?? [])
            + (state.pendingClockOut?.days ?? []) + (state.pendingClockOut?.sessionBaseline ?? [])
        #expect(copies.count == 6)
        #expect(copies.allSatisfy { $0.currencyCode == "USD" && $0.earned == 25 && $0.expectedIncome == nil && $0.grossRatePerSecond == nil && $0.manualAdjustment == 5 })
    }

    @Test func sameCurrencyHistoryAndCurrentDayKeepTheirExistingRefreshAndCorrectionRules() {
        let old = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, manualAdjustment: 5)
        let today = WorkDayTotal(id: "2026-11-24", seconds: 100, earned: 25, manualAdjustment: 5, currencyCode: "CNY")
        var state = WorkTrackingState(days: [old, today])
        state.reprice(using: plan, at: date(24, 12), calendar: calendar)
        #expect(state.days[0].earned == 25 && state.days[0].expectedIncome == 800 && state.days[0].manualAdjustment == 5)
        #expect(state.days[1].earned == 200 && state.days[1].expectedIncome == 800 && state.days[1].manualAdjustment == nil)
        state.reprice(using: plan, at: date(24, 12), calendar: calendar, correctedDays: [old.id])
        #expect(state.days[0].earned == 205 && state.days[0].manualAdjustment == 5 && state.days[0].currencyCode == "CNY")
    }

    @Test func missingLegacyCurrencyMeansCNYAndCannotBeRestampedAsUSD() {
        var current = plan
        current.currencyCode = "USD"
        var state = WorkTrackingState(days: [WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25)])
        state.reprice(using: current, at: date(24, 12), calendar: calendar, refreshHistory: true)
        #expect(state.days[0].currencyCode == nil && state.days[0].earned == 25 && state.days[0].expectedIncome == nil)
        #expect(state.days[0].ratePerSecond == 0.25 && state.days[0].grossRatePerSecond == nil)
    }

    @Test func currencyPreservationDoesNotDependOnTimeZoneOrAnOvernightBusinessDay() {
        var pacific = calendar
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        var overnight = plan
        overnight.dayStartMinute = 240; overnight.startMinute = 1320; overnight.endMinute = 360
        let now = pacific.date(from: DateComponents(year: 2026, month: 11, day: 24, hour: 3))!
        var state = WorkTrackingState(days: [WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, expectedIncome: 120, currencyCode: "USD", settledAt: now)])
        state.reprice(using: overnight, at: now, calendar: pacific)
        #expect(state.days[0].currencyCode == "USD" && state.days[0].earned == 25 && state.days[0].expectedIncome == 120)
    }

    @Test func unknownForeignIncomeDoesNotCreateALossOrEvaluateTheCurrentCurrencyFallback() {
        let day = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, currencyCode: "USD", settledAt: date(23))
        var fallbackCalls = 0
        let sample = RewardGoalAccrual.sample(for: day, businessDay: "2026-11-24", currentCurrencyCode: "CNY") {
            fallbackCalls += 1
            return 800
        }
        #expect(sample == nil && fallbackCalls == 0)
        let zero = WorkDayTotal(id: day.id, earned: 25, expectedIncome: 0, currencyCode: "USD", settledAt: day.settledAt)
        let loss = RewardGoalAccrual.sample(for: zero, businessDay: "2026-11-24", currentCurrencyCode: "CNY", fallbackIncome: { 800 })
        #expect(loss?.amount == -25 && loss?.currencyCode == "USD")
    }

    @Test func knownForeignAndSameCurrencyIncomeKeepTheirSignedFinalSettlement() {
        for amount in [0.0, 120.0] {
            let day = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, expectedIncome: amount, currencyCode: "USD", settledAt: date(23))
            let sample = RewardGoalAccrual.sample(for: day, businessDay: "2026-11-24", currentCurrencyCode: "CNY", fallbackIncome: { 800 })
            #expect(sample?.amount == amount - 25 && sample?.currencyCode == "USD")
        }
        let current = WorkDayTotal(id: "2026-11-24", seconds: 100, earned: 25, currencyCode: "CNY", settledAt: date(24))
        let sample = RewardGoalAccrual.sample(for: current, businessDay: current.id, currentCurrencyCode: "CNY", fallbackIncome: { 800 })
        #expect(sample?.amount == 775 && sample?.settledAt == date(24))
        var unclosed = current; unclosed.settledAt = nil
        let waiting = RewardGoalAccrual.sample(for: unclosed, businessDay: current.id, currentCurrencyCode: "CNY", fallbackIncome: { 800 })
        #expect(waiting?.amount == 0 && waiting?.settledAt == nil)
    }

    @MainActor @Test func unknownForeignIncomePreservesAPreviouslyConfirmedGoalObservationWithoutReallocatingIt() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-unknown-currency-goal-" + UUID().uuidString))
        let goal = RewardGoal(name: "USD goal", reward: "Reward", targetAmount: 1000, currencyCode: "USD", startDay: "2026-11-01")
        let observed = RewardGoalObservation(day: "2026-11-23", currencyCode: "USD", observedCents: 1700, allocations: [goal.runID.uuidString: 1700])
        try store.persist([RewardGoalsController.storageKey: JSONEncoder().encode(RewardGoalsData(goals: [goal], observations: [observed]))])
        let controller = RewardGoalsController(defaults: store)
        let day = WorkDayTotal(id: observed.day, seconds: 100, earned: 25, currencyCode: "USD", settledAt: date(23))
        let sample = try #require(RewardGoalAccrual.sample(for: day, businessDay: "2026-11-24", currentCurrencyCode: "CNY", previousObservation: observed, fallbackIncome: { 800 }))
        controller.refresh(samples: [sample], businessDay: "2026-11-24", calendar: calendar, at: date(24))
        #expect(sample.amount == 17 && controller.progress[goal.id]?.rawAmount == 17 && controller.data.observations[0].observedCents == 1700)
        let unrelated = RewardGoalObservation(day: observed.day, currencyCode: "CNY", observedCents: 99999)
        #expect(RewardGoalAccrual.sample(for: day, businessDay: "2026-11-24", currentCurrencyCode: "CNY", previousObservation: unrelated, fallbackIncome: { 800 }) == nil)
    }

    @MainActor @Test func correctingSameCurrencyRecordsStillWorksAndForeignCorrectionsRemainBlocked() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-currency-correction-" + UUID().uuidString))
        let foreign = WorkDayTotal(id: "2026-11-22", seconds: 100, earned: 25, currencyCode: "USD", settledAt: date(22))
        let local = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, expectedIncome: 800, currencyCode: "CNY", settledAt: date(23))
        try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(WorkTrackingState(days: [foreign, local]))])
        let controller = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
        defer { controller.shutdown() }
        controller.updatePlan(plan, at: date(24, 12))
        #expect(throws: DayPerkInputError.self) { try controller.correctDay(foreign.id, seconds: 200, at: date(24, 12)) }
        try controller.correctDay(local.id, seconds: 200, at: date(24, 12))
        let corrected = try #require(controller.state.days.first { $0.id == local.id })
        #expect(corrected.earned == 50 && corrected.expectedIncome == 800 && corrected.currencyCode == "CNY")
        #expect(controller.state.days[0].earned == 25 && controller.state.days[0].expectedIncome == nil && controller.state.days[0].currencyCode == "USD")
    }

    @MainActor @Test func backupRoundTripPreservesUnknownForeignIncomeAndItsConfirmedGoalBalance() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-currency-backup-" + UUID().uuidString))
        let day = WorkDayTotal(id: "2026-11-23", seconds: 100, earned: 25, currencyCode: "USD", settledAt: date(23))
        var state = WorkTrackingState(days: [day])
        state.reprice(using: plan, at: date(24, 12), calendar: calendar)
        let goal = RewardGoal(name: "USD goal", reward: "Reward", targetAmount: 1000, currencyCode: "USD", startDay: "2026-11-01")
        let observation = RewardGoalObservation(day: day.id, currencyCode: "USD", observedCents: 1700, allocations: [goal.runID.uuidString: 1700])
        try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(state), RewardGoalsController.storageKey: JSONEncoder().encode(RewardGoalsData(goals: [goal], observations: [observation]))])
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: image)
        let restoredStore = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-currency-restore-" + UUID().uuidString))
        try AppDataBackup.restore(archive, defaults: restoredStore, domain: "app.dayperk.tests.currency-backup", backgroundURL: image)
        let restored = try JSONDecoder().decode(WorkTrackingState.self, from: #require(restoredStore.data(forKey: "manualWorkTrackingV1")))
        #expect(restored.days[0].currencyCode == "USD" && restored.days[0].expectedIncome == nil && restored.days[0].earned == 25)
        let controller = RewardGoalsController(defaults: restoredStore)
        #expect(controller.progress[goal.id]?.rawAmount == 17 && controller.data.version == 4)
    }
}
