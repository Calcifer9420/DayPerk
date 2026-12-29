import Foundation
import Testing
import UserNotifications
@testable import DayPerk

@MainActor
struct RewardGoalsTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        value.firstWeekday = 2
        return value
    }

    private func goal(_ name: String = "Travel", target: Double = 100, start: String = "2026-12-01", mode: RewardGoalCheckMode = .monthly, negative: Bool = false, currency: String = "CNY") -> RewardGoal {
        RewardGoal(name: name, reward: "A quiet afternoon", targetAmount: target, currencyCode: currency, startDay: start, checkMode: mode, allowsNegative: negative)
    }

    private func sample(_ day: String, _ amount: Double, currency: String = "CNY", settled: Bool = true) -> RewardGoalSample {
        RewardGoalSample(day: day, currencyCode: currency, amount: amount, settledAt: settled ? Date(timeIntervalSince1970: 1_800_000_000) : nil)
    }

    @Test func weightedLossKeepsUnderlyingDebtWhenDisplayIsClamped() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal("A", target: 1000), b = goal("B", target: 1000, negative: true)
        try c.save(a); try c.save(b)
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 50 && c.progress[b.id]?.amount == 50)
        c.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", -140)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.rawAmount == -20 && c.progress[a.id]?.amount == 0)
        #expect(c.progress[b.id]?.amount == -20)
        c.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", -140), sample("2026-12-03", 20)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.progress[a.id]?.rawAmount == -10 && c.progress[b.id]?.rawAmount == -10)
        try c.data.validate()
    }

    @Test func changedWeightsDoNotReallocatePastIncome() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal("A", target: 1000), b = goal("B", target: 1000)
        try c.save(a); try c.save(b)
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        try c.setAllocation(.weighted, weights: [a.id: 3, b.id: 1])
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 50 && c.progress[b.id]?.amount == 50)
        c.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 125 && c.progress[b.id]?.amount == 75)
    }

    @Test func priorityFillsInOrderAndReversesLowerPriorityProgressFirst() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal("A"), b = goal("B")
        try c.save(a); try c.save(b); try c.setAllocation(.priority, weights: [:])
        c.refresh(samples: [sample("2026-12-01", 150)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 100 && c.progress[b.id]?.amount == 50)
        c.refresh(samples: [sample("2026-12-01", 150), sample("2026-12-02", -70)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 80 && c.progress[b.id]?.amount == 0)
        try c.data.validate()
    }

    @Test func dailyChecksAccumulateUntilReachedAndNotifyOnlyOnceAcrossRelaunch() throws {
        let store = GoalTestPreferences(), notifications = GoalTestNotifications()
        let c = RewardGoalsController(defaults: store, notifications: notifications)
        var a = goal(mode: .daily); a.systemNotification = true
        try c.save(a)
        var events = 0
        c.didComplete = { _ in events += 1 }
        let first = sample("2026-12-01", 30), second = sample("2026-12-02", 40), third = sample("2026-12-03", 30)
        c.refresh(samples: [first], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.goals[0].state == .active && c.progress[a.id]?.amount == 30)
        c.refresh(samples: [first, second], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .active && c.progress[a.id]?.amount == 70)
        c.refresh(samples: [first, second, third], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .completed)
        c.refresh(samples: [first, second, third], businessDay: "2026-12-04", calendar: calendar)
        #expect(c.goals[0].state == .completed && events == 1 && notifications.delivered.count == 1)
        let restored = RewardGoalsController(defaults: store, notifications: notifications)
        restored.didComplete = { _ in events += 1 }
        restored.refresh(samples: [first, second, third], businessDay: "2026-12-08", calendar: calendar)
        #expect(events == 1 && notifications.delivered.count == 1 && notifications.authorizationRequests == 0)
    }

    @Test func weeklyAndMonthlyUseCalendarBoundariesWithoutResetting() throws {
        for mode in [RewardGoalCheckMode.weekly, .monthly] {
            let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
            let a = goal(target: 100, start: "2026-11-25", mode: mode)
            try c.save(a)
            let samples = [sample("2026-11-25", 60), sample("2026-12-01", 40)]
            c.refresh(samples: samples, businessDay: "2026-12-02", calendar: calendar)
            #expect(c.goals[0].state == .active && c.progress[a.id]?.amount == 100)
            c.refresh(samples: samples, businessDay: mode == .weekly ? "2026-12-07" : "2027-01-01", calendar: calendar)
            #expect(c.goals[0].state == .completed)
            #expect(c.data.scheduleTimeZoneID == "America/Los_Angeles")
        }
    }

    @Test func missedEarlierPeriodCompletesBeforeLaterLossOnColdStart() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(mode: .daily)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", -80)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .completed && c.progress[a.id]?.amount == 100)
        #expect(c.data.observations.reduce(0) { $0 + $1.availableCents } == -8000)
        try c.data.validate()
    }

    @Test func observedButUnsettledPeriodIsCompletedBeforeReplayedNextDayLoss() throws {
        let store = GoalTestPreferences()
        let c = RewardGoalsController(defaults: store, notifications: GoalTestNotifications())
        let a = goal(mode: .daily)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 100, settled: false)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.goals[0].state == .active)
        let restored = RewardGoalsController(defaults: store, notifications: GoalTestNotifications())
        restored.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", -80)], businessDay: "2026-12-03", calendar: calendar)
        #expect(restored.goals[0].state == .completed)
        #expect(RewardGoalAllocation.amount(a, in: restored.data) == 10000)
        #expect(restored.data.observations.reduce(0) { $0 + $1.availableCents } == -8000)
        try restored.data.validate()
    }

    @Test func deadlineWaitsForChoiceExtensionKeepsHistoryAndRestartUsesNewFunds() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        var a = goal(mode: .deadline); a.deadlineDay = "2026-12-02"
        try c.save(a)
        let first = sample("2026-12-01", 40), second = sample("2026-12-03", 30)
        c.refresh(samples: [first, second], businessDay: "2026-12-04", calendar: calendar)
        #expect(c.goals[0].state == .failed && c.progress[a.id]?.amount == 40)
        let continuation = try c.extend(a.id, deadlineDay: "2026-12-05")
        c.refresh(samples: [first, second], businessDay: "2026-12-04", calendar: calendar)
        #expect(c.goals[0].state == .failed && c.goals[0].failedAmount == 40 && c.progress[a.id]?.rawAmount == 0)
        #expect(c.progress[continuation.id]?.amount == 40)
        c.refresh(samples: [first, second], businessDay: "2026-12-06", calendar: calendar)
        #expect(c.goals.first(where: { $0.id == continuation.id })?.state == .failed)
        let retried = try c.restart(continuation.id, startDay: "2026-12-06")
        c.refresh(samples: [first, second, sample("2026-12-06", 20)], businessDay: "2026-12-06", calendar: calendar)
        #expect(c.goals.count == 3 && retried.runID != continuation.runID && c.progress[retried.id]?.amount == 20)
        #expect(c.progress[continuation.id]?.rawAmount == 40 && c.goals[0].continuedByGoalID == continuation.id)
        try c.data.validate()
    }

    @Test func extendingAPeriodDoesNotChargeItsInterimLossToALaterGoal() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        var a = goal("A", target: 1000, mode: .deadline, negative: true); a.deadlineDay = "2026-12-01"
        try c.save(a)
        c.refresh(samples: [sample("2026-12-02", -100)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .failed)
        let b = goal("B", target: 1000, start: "2026-12-03")
        try c.save(b)
        let continuation = try c.extend(a.id, deadlineDay: "2026-12-05")
        c.refresh(samples: [sample("2026-12-02", -100), sample("2026-12-03", 100)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.progress[a.id]?.rawAmount == 0 && c.progress[b.id]?.amount == 0)
        #expect(c.progress[continuation.id]?.rawAmount == 0 && c.goals[0].state == .failed)
        try c.data.validate()
    }

    @Test func completedAndDeletedAllocationsCannotBeSpentTwice() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(target: 100, mode: .continuous)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.goals[0].state == .completed)
        try c.remove(a.id)
        let b = goal("B", target: 1000)
        try c.save(b)
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.progress[b.id]?.amount == 0)
        c.refresh(samples: [sample("2026-12-01", 0), sample("2026-12-02", 120)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[b.id]?.rawAmount == 20)
        try c.data.validate()
    }

    @Test func differentCurrenciesAndStartDatesDoNotShareTheSameMoney() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal("A", target: 1000, start: "2026-12-02"), b = goal("B", target: 1000, currency: "USD")
        try c.save(a); try c.save(b)
        c.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", 30), sample("2026-12-02", 40, currency: "USD")], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 30 && c.progress[b.id]?.amount == 40)
        try c.data.validate()
    }

    @Test func historicalCorrectionAndDeletedRecordReconcileInsteadOfDoubling() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(target: 1000, negative: true)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-02", calendar: calendar)
        c.refresh(samples: [sample("2026-12-01", 35)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 35)
        c.refresh(samples: [], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 0)
        c.refresh(samples: [sample("2026-12-01", 35)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.amount == 35)
    }

    @Test func lossesBeforeGoalStartDoNotReduceItsNewPeriod() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(target: 1000, start: "2026-12-02")
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", -100), sample("2026-12-02", 50)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.progress[a.id]?.rawAmount == 50)
        try c.data.validate()
    }

    @Test func correctedPastPeriodCanReachGoalWithoutWaitingForAnotherBoundary() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(mode: .daily)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 60)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.goals[0].state == .active && c.goals[0].lastCheckPeriod == "2026-12-01")
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.goals[0].state == .completed)
    }

    @Test func correctedPastAchievementFreezesItsCutoffAndReleasesLaterLossToDebt() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(mode: .daily)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 60), sample("2026-12-02", -40)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .active && c.progress[a.id]?.rawAmount == 20)
        c.refresh(samples: [sample("2026-12-01", 100), sample("2026-12-02", -40)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .completed && c.progress[a.id]?.amount == 100)
        #expect(RewardGoalAllocation.amount(a, in: c.data) == 10000)
        #expect(c.data.observations.reduce(0) { $0 + $1.availableCents } == -4000)
        try c.data.validate()
    }

    @Test func clockOutCanCheckAgainOnTheSameBusinessDayAndPrivacyDefersDelivery() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(mode: .clockOut)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 60, settled: true)], businessDay: "2026-12-01", calendar: calendar, clockOut: true)
        #expect(c.goals[0].state == .active)
        c.refresh(samples: [sample("2026-12-01", 100, settled: true)], businessDay: "2026-12-01", calendar: calendar, clockOut: true, allowsPresentation: false)
        #expect(c.goals[0].state == .completed && c.completionCelebration == nil && c.data.deliveredRunIDs.isEmpty)
        c.refresh(samples: [sample("2026-12-01", 100, settled: true)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.completionCelebration != nil && c.data.deliveredRunIDs == [a.runID])
    }

    @Test func validationRejectsBrokenAllocationsAndPersistenceFailureDoesNotDeliver() throws {
        var invalid = RewardGoalsData(goals: [goal()])
        invalid.observations = [RewardGoalObservation(day: "2026-12-01", currencyCode: "CNY", observedCents: 100, availableCents: 200)]
        #expect(throws: DayPerkInputError.self) { try invalid.validate() }
        let store = GoalTestPreferences(), notifications = GoalTestNotifications()
        let c = RewardGoalsController(defaults: store, notifications: notifications)
        var a = goal(mode: .continuous); a.systemNotification = true
        try c.save(a)
        store.succeeds = false
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.goals[0].state == .active && c.completionCelebration == nil && notifications.delivered.isEmpty)
    }

    @Test func backupRoundTripIncludesGoalsAndRejectsMalformedGoalStorage() throws {
        let store = GoalTestPreferences()
        let c = RewardGoalsController(defaults: store, notifications: GoalTestNotifications())
        try c.save(goal())
        let noImage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: noImage)
        let values = try AppDataBackup.validate(archive)
        #expect(values[RewardGoalsController.storageKey] as? Data == store.data(forKey: RewardGoalsController.storageKey))
        store.set(Data("{\"goals\":1}".utf8), forKey: RewardGoalsController.storageKey)
        let damaged = try AppDataBackup.create(defaults: store, backgroundURL: noImage)
        #expect(try AppDataBackup.inspect(damaged).skipped == [RewardGoalsController.storageKey])
    }

    @Test func unchangedTicksDoNotWriteStorageOrRestartCelebration() throws {
        let store = GoalTestPreferences()
        let c = RewardGoalsController(defaults: store, notifications: GoalTestNotifications())
        try c.save(goal(target: 1000))
        let samples = [sample("2026-12-01", 30), sample("2026-12-02", 40)]
        c.refresh(samples: samples, businessDay: "2026-12-03", calendar: calendar)
        let writes = store.writeCount
        for _ in 0..<10 { c.refresh(samples: samples, businessDay: "2026-12-03", calendar: calendar) }
        #expect(store.writeCount == writes && c.completionCelebration == nil)
    }

    @Test func restartingANegativeRunConsumesTheOldRunWithoutReallocatingIt() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        var a = goal(mode: .continuous, negative: true)
        a.deadlineDay = "2026-12-01"
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", -100)], businessDay: "2026-12-01", calendar: calendar)
        let retried = try c.restart(a.id, startDay: "2026-12-02")
        c.refresh(samples: [sample("2026-12-01", -100), sample("2026-12-02", 100)], businessDay: "2026-12-02", calendar: calendar)
        #expect(c.goals[0].state == .failed && c.progress[a.id]?.rawAmount == -100)
        #expect(c.goals.count == 2 && c.progress[retried.id]?.rawAmount == 100 && c.goals[1].state == .completed)
        try c.data.validate()
    }

    @Test func legacyContinuousModeUsesDailySettlementInsteadOfRealtimeAccrual() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(mode: .continuous)
        try c.save(a)
        c.refresh(samples: [sample("2026-12-01", 800, settled: false)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.goals[0].checkMode == .daily && c.progress[a.id]?.amount == 0)
        c.refresh(samples: [sample("2026-12-01", 100)], businessDay: "2026-12-01", calendar: calendar)
        #expect(c.goals[0].state == .completed && c.progress[a.id]?.amount == 100)
    }

    @Test func deletingANegativeRunWithoutTransferDoesNotChargeLaterGoals() throws {
        let c = RewardGoalsController(defaults: GoalTestPreferences(), notifications: GoalTestNotifications())
        let a = goal(target: 1000, negative: true)
        try c.save(a)
        let first = sample("2026-12-01", 100), second = sample("2026-12-02", -200)
        c.refresh(samples: [first, second], businessDay: "2026-12-02", calendar: calendar)
        try c.remove(a.id)
        let b = goal("B", target: 100, start: "2026-12-03", mode: .continuous)
        try c.save(b)
        c.refresh(samples: [first, second, sample("2026-12-03", 100)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .completed && c.progress[b.id]?.rawAmount == 100)
        c.refresh(samples: [first, second, sample("2026-12-03", 200)], businessDay: "2026-12-03", calendar: calendar)
        #expect(c.goals[0].state == .completed && c.progress[b.id]?.rawAmount == 100)
        try c.data.validate()
    }

    @Test func notificationFailureDoesNotUndoAchievementOrRetryOnRelaunch() throws {
        for failure in [RewardGoalNotificationFailure.authorizationDenied, .schedulingFailed] {
            let store = GoalTestPreferences(), notifications = GoalTestNotifications()
            notifications.deliveryFailure = failure
            let c = RewardGoalsController(defaults: store, notifications: notifications)
            var a = goal(mode: .continuous); a.systemNotification = true
            try c.save(a)
            var events = 0
            c.didComplete = { _ in events += 1 }
            let samples = [sample("2026-12-01", 100)]
            c.refresh(samples: samples, businessDay: "2026-12-01", calendar: calendar)
            #expect(c.goals[0].state == .completed && c.completionCelebration != nil && events == 1)
            #expect(c.lastError == L10n.text(failure == .authorizationDenied ? "goals.error.notification_denied" : "goals.error.notification_failed"))
            #expect(c.data.deliveredRunIDs.contains(a.runID))
            c.refresh(samples: [sample("2026-12-01", 90)], businessDay: "2026-12-01", calendar: calendar)
            #expect(c.lastError == L10n.text(failure == .authorizationDenied ? "goals.error.notification_denied" : "goals.error.notification_failed"))
            let restored = RewardGoalsController(defaults: store, notifications: notifications)
            restored.didComplete = { _ in events += 1 }
            restored.refresh(samples: samples, businessDay: "2026-12-02", calendar: calendar)
            #expect(notifications.delivered.count == 1 && notifications.authorizationRequests == 0 && events == 1)
        }
    }

    @Test func nativeAdapterChecksCurrentPermissionWithoutRequestingOrScheduling() async {
        for status in [UNAuthorizationStatus.denied, .notDetermined] {
            var reads = 0, schedules = 0
            let adapter = NativeRewardGoalNotifications(authorizationStatus: { done in reads += 1; done(status) },
                schedule: { _, done in schedules += 1; done(nil) })
            let event = RewardGoalCompletion(id: UUID(), goalID: UUID(), name: "Travel", reward: "Afternoon", amount: 100, currencyCode: "CNY")
            let failure = await withCheckedContinuation { continuation in
                adapter.deliver(event) { continuation.resume(returning: $0) }
            }
            #expect(failure == .authorizationDenied && reads == 1 && schedules == 0)
        }
    }

    @Test func nativeAdapterReportsSchedulingFailureAndPreservesTheEventIdentifier() async {
        var requestID: String?
        let adapter = NativeRewardGoalNotifications(authorizationStatus: { $0(.authorized) }, schedule: { request, done in
            requestID = request.identifier
            done(NSError(domain: "RewardGoalNotificationTests", code: 1))
        })
        let event = RewardGoalCompletion(id: UUID(), goalID: UUID(), name: "Travel", reward: "Afternoon", amount: 100, currencyCode: "CNY")
        let failure = await withCheckedContinuation { continuation in
            adapter.deliver(event) { continuation.resume(returning: $0) }
        }
        #expect(failure == .schedulingFailed && requestID == "reward-goal-" + event.id.uuidString)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-core"))
    func restoringBackupCannotNotifyBeforeTheImportedDataIsUnlocked() async throws {
        try #require(Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-core")
        let store = UserDataStore.shared
        let before = store.dictionaryRepresentation()
        ActionToastCenter.shared.dismiss()
        defer {
            ActionToastCenter.shared.dismiss()
            try? store.replace(with: before)
            PayrollDeductionSettings.shared.reloadFromStorage()
            MoneyDisplaySettings.shared.reloadFromStorage()
        }
        let now = Date()
        let yesterday = calendar.date(byAdding: .day, value: -2, to: now)!
        let key = WorkPlan.dayKey(yesterday, calendar: calendar)
        var a = goal(start: key, mode: .daily); a.systemNotification = true
        let state = WorkTrackingState(days: [WorkDayTotal(id: key, seconds: 7 * 3600, earned: 700,
            ratePerSecond: 100 / 3600, expectedIncome: 800, referenceSeconds: 8 * 3600, currencyCode: "CNY", settledAt: yesterday, clockedInAt: yesterday)])
        try store.replace(with: ["allDataLocked": false, "isPrivacyModeEnabled": false,
            "dayperkPayrollRegion": PayrollRegion.china.rawValue, "dayperkWorkTimeZone": calendar.timeZone.identifier,
            "dayperkBaseSalary": 10000.0, "appCurrency": "CNY",
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "Isolated", monthlySalary: 10000, workdaysPerMonth: 22, currency: "CNY")),
            "manualWorkTrackingV1": try JSONEncoder().encode(state),
            RewardGoalsController.storageKey: try JSONEncoder().encode(RewardGoalsData(goals: [a]))])
        PayrollDeductionSettings.shared.reloadFromStorage()
        MoneyDisplaySettings.shared.reloadFromStorage()
        let notifications = GoalTestNotifications()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true, goalNotifications: notifications)
        defer { model.tracking.discardForRestore(); model.shortcuts.stop() }
        #expect(model.access.isDataLocked && model.goals.goals[0].state == .completed)
        #expect(model.goals.data.deliveredRunIDs.isEmpty && notifications.delivered.isEmpty && notifications.authorizationRequests == 0)
        #expect(ActionToastCenter.shared.current == nil)
        model.access.unlockAllData()
        model.refreshRewardGoals()
        #expect(!model.access.isDataLocked && notifications.delivered.count == 1)
        try await Task.sleep(for: .milliseconds(20))
        let toast = try #require(ActionToastCenter.shared.current)
        #expect(toast.text.contains(a.name) && toast.text.contains(a.reward))
        ActionToastCenter.shared.dismiss()
        model.goals.didComplete?(RewardGoalCompletion(id: a.runID, goalID: a.id, name: a.name, reward: a.reward, amount: 100, currencyCode: "CNY"))
        model.access.lockAllData(triggerAutomation: false)
        try await Task.sleep(for: .milliseconds(20))
        #expect(ActionToastCenter.shared.current == nil)
        model.refreshRewardGoals()
        #expect(notifications.delivered.count == 1 && notifications.authorizationRequests == 0)
    }
}

private final class GoalTestNotifications: RewardGoalNotificationService {
    var authorizationRequests = 0
    var delivered: [RewardGoalCompletion] = []
    var deliveryFailure: RewardGoalNotificationFailure?
    func requestAuthorization(completion: @escaping (Bool) -> Void) { authorizationRequests += 1; completion(true) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) {
        delivered.append(event)
        completion(deliveryFailure)
    }
}

private final class GoalTestPreferences: UserDataPreferences {
    var values: [String: Any] = [:]
    var succeeds = true
    var writeCount = 0
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value; writeCount += 1 }
    func removeObject(forKey key: String) { values[key] = nil }
    func dictionaryRepresentation() -> [String: Any] { values }
    func persistentDomain(forName: String) -> [String: Any]? { values }
    func setPersistentDomain(_ domain: [String: Any], forName: String) { values = domain }
    func synchronize() -> Bool { succeeds }
}
