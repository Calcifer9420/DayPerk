import Foundation
import Testing
@testable import DayPerk

@MainActor struct RewardGoalHistoryTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        value.firstWeekday = 2
        return value
    }
    private func date(_ day: Int, hour: Int = 18) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }
    private func goal(_ name: String, target: Double = 300, start: String = "2026-12-01", deadline: String? = "2026-12-10") -> RewardGoal {
        RewardGoal(name: name, reward: "Reward", targetAmount: target, currencyCode: "CNY", startDay: start, deadlineDay: deadline, checkMode: .monthly)
    }
    private func sample(_ day: Int, _ amount: Double) -> RewardGoalSample {
        .init(day: String(format: "2026-12-%02d", day), currencyCode: "CNY", amount: amount, settledAt: date(day))
    }
    private func failed(_ amount: Double = 120) throws -> (RewardGoalsController, HistoryPreferences, RewardGoal) {
        let store = HistoryPreferences()
        let controller = RewardGoalsController(defaults: store, notifications: HistoryNotifications())
        let value = goal("Original")
        try controller.save(value)
        controller.refresh(samples: [sample(10, amount)], businessDay: "2026-12-10", calendar: calendar, at: date(10), clockOut: true)
        #expect(controller.goals[0].state == .failed)
        return (controller, store, controller.goals[0])
    }

    @Test func aFailureKeepsItsDeadlineSnapshotAfterItsBalanceIsSentToAFuturePeriod() throws {
        let (controller, _, original) = try failed()
        #expect(original.failedAmount == 120 && original.failedAt == date(10))
        let future = goal("Future", target: 1000, start: "2026-12-20", deadline: "2026-12-30")
        try controller.save(future)
        #expect(controller.transferTargets(for: original.id).map(\.id) == [future.id])
        #expect(controller.importSources(for: future.id).map(\.id) == [original.id])
        try controller.save(future, importingFrom: [original.id])
        let history = try #require(controller.goals.first { $0.id == original.id })
        #expect(history == original && history.failedAmount == 120 && history.failedAt == date(10))
        #expect(controller.progress[original.id]?.rawAmount == 0 && controller.progress[future.id]?.rawAmount == 120)
        #expect(controller.goals.first(where: { $0.id == future.id })?.state == .active)
        try controller.data.validate()
    }

    @Test func aFailureCanExplicitlyFundAndCompleteANonoverlappingFutureGoal() throws {
        let (controller, _, original) = try failed()
        let future = goal("Future", target: 120, start: "2026-12-20", deadline: "2026-12-30")
        try controller.save(future)
        var events = 0
        controller.didComplete = { _ in events += 1 }
        try controller.save(future, importingFrom: [original.id])
        #expect(controller.goals.first(where: { $0.id == future.id })?.state == .completed && events == 1)
        #expect(controller.progress[future.id]?.rawAmount == 120 && controller.progress[original.id]?.rawAmount == 0)
        #expect(controller.goals[0].failedAmount == 120)
    }

    @Test func negativeFailedBalancesRemainSignedWhenTransferredOutsideTheOriginalPeriod() throws {
        let (controller, _, original) = try failed(-40)
        let future = goal("Future", start: "2026-12-20", deadline: "2026-12-30")
        try controller.save(future)
        try controller.save(future, importingFrom: [original.id])
        #expect(controller.goals[0].failedAmount == -40 && controller.progress[original.id]?.rawAmount == 0)
        #expect(controller.progress[future.id]?.rawAmount == -40 && controller.progress[future.id]?.amount == 0)
        try controller.data.validate()
    }

    @Test func redoingACompletedChallengeCreatesANewZeroBalanceRecordAndPreservesTheOldRun() throws {
        let store = HistoryPreferences()
        let controller = RewardGoalsController(defaults: store, notifications: HistoryNotifications())
        var source = goal("Completed", target: 100, deadline: nil)
        source.checkMode = .daily
        try controller.save(source)
        controller.refresh(samples: [sample(1, 100)], businessDay: "2026-12-01", calendar: calendar, at: date(1))
        let completed = controller.goals[0]
        let retry = try controller.restart(completed.id, startDay: "2026-12-02")
        #expect(retry.id != completed.id && retry.runID != completed.runID && retry.originGoalID == completed.id)
        #expect(retry.state == .active && retry.deadlineDay == nil && controller.progress[retry.id]?.rawAmount == 0)
        #expect(controller.goals[0] == completed && controller.progress[completed.id]?.rawAmount == 100)
        let another = try controller.restart(completed.id, startDay: "2026-12-03")
        #expect(another.id != retry.id && controller.goals.count == 3 && controller.goals[0] == completed)
        #expect(controller.progress[another.id]?.rawAmount == 0 && completed.continuedByGoalID == nil)
        try controller.data.validate()
    }

    @Test func redoingAFailedChallengeDoesNotMoveMoneyUntilTheUserExplicitlyImportsIt() throws {
        let (controller, _, original) = try failed()
        let retry = try controller.restart(original.id, startDay: "2026-12-11")
        #expect(controller.goals[0] == original && controller.progress[original.id]?.rawAmount == 120)
        #expect(controller.progress[retry.id]?.rawAmount == 0 && controller.data.manualTransfers == nil)
        try controller.save(retry, importingFrom: [original.id])
        #expect(controller.progress[retry.id]?.rawAmount == 120 && controller.progress[original.id]?.rawAmount == 0)
        #expect(controller.goals[0].failedAmount == 120)
    }

    @Test func extensionAppendsALinkedRecordAndTransfersTheCurrentBalanceOnce() throws {
        let (controller, store, original) = try failed()
        let observations = controller.data.observations
        let writes = store.writes
        let continuation = try controller.extend(original.id, deadlineDay: "2026-12-20")
        #expect(store.writes == writes + 1 && controller.goals.count == 2)
        let preserved = controller.goals[0]
        #expect(preserved.id == original.id && preserved.runID == original.runID && preserved.deadlineDay == "2026-12-10")
        #expect(preserved.failedAmount == 120 && preserved.failedAt == original.failedAt && preserved.continuedByGoalID == continuation.id)
        #expect(continuation.originGoalID == original.id && continuation.id != original.id && continuation.runID != original.runID)
        #expect(continuation.startDay == original.startDay && continuation.deadlineDay == "2026-12-20" && continuation.state == .active)
        #expect(controller.progress[original.id]?.rawAmount == 0 && controller.progress[continuation.id]?.rawAmount == 120)
        #expect(controller.data.observations == observations && controller.data.manualTransfers?.count == 1)
        let after = controller.data
        #expect(throws: DayPerkInputError.self) { try controller.extend(original.id, deadlineDay: "2026-12-25") }
        #expect(controller.data == after)
        let explicitRetry = try controller.restart(original.id, startDay: "2026-12-11")
        #expect(controller.progress[explicitRetry.id]?.rawAmount == 0 && controller.goals[0].continuedByGoalID == continuation.id)
        try controller.data.validate()
    }

    @Test func negativeExtensionKeepsTheFailureSnapshotAndTheUndisplayedDebt() throws {
        let (controller, _, original) = try failed(-40)
        let continuation = try controller.extend(original.id, deadlineDay: "2026-12-20")
        #expect(controller.goals[0].failedAmount == -40 && controller.progress[original.id]?.rawAmount == 0)
        #expect(controller.progress[continuation.id]?.rawAmount == -40 && controller.progress[continuation.id]?.amount == 0)
        try controller.data.validate()
    }

    @Test func failedExtensionPersistenceRollsBackTheNewRecordLinkAndTransferTogether() throws {
        let (controller, store, original) = try failed()
        let before = controller.data
        let bytes = store.values[RewardGoalsController.storageKey] as? Data
        store.succeeds = false
        #expect(throws: (any Error).self) { try controller.extend(original.id, deadlineDay: "2026-12-20") }
        #expect(controller.data == before && controller.goals[0].continuedByGoalID == nil)
        #expect(controller.progress[original.id]?.rawAmount == 120 && store.values[RewardGoalsController.storageKey] as? Data == bytes)
    }

    @Test func failedRecordEditingOnlyChangesItsNameAndRewardAfterItsMoneyHasMoved() throws {
        let (controller, _, original) = try failed()
        let continuation = try controller.extend(original.id, deadlineDay: "2026-12-20")
        var edited = controller.goals[0]
        edited.name = "Renamed"; edited.reward = "Updated"
        try controller.save(edited)
        #expect(controller.goals[0].name == "Renamed" && controller.goals[0].failedAmount == 120)
        #expect(controller.progress[original.id]?.rawAmount == 0 && controller.progress[continuation.id]?.rawAmount == 120)
        let before = controller.data
        edited.failedAmount = 0
        #expect(throws: DayPerkInputError.self) { try controller.save(edited) }
        #expect(controller.data == before)
        edited = controller.goals[0]; edited.targetAmount = 500
        #expect(throws: DayPerkInputError.self) { try controller.save(edited) }
    }

    @Test func onlyActiveSlotsAreReorderedAndHistoricalSlotsDoNotMove() throws {
        let a = goal("A", deadline: nil), b = goal("B", deadline: nil), c = goal("C", deadline: nil)
        func history(_ name: String) -> RewardGoal {
            var value = goal(name)
            value.state = .failed; value.failedAmount = 0; value.failedAt = date(10)
            return value
        }
        let first = history("First"), second = history("Second"), third = history("Third")
        let store = HistoryPreferences()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(RewardGoalsData(goals: [first, a, second, b, third, c]))
        let controller = RewardGoalsController(defaults: store, notifications: HistoryNotifications())
        try controller.moveActive(c.id, offset: -2)
        #expect(controller.goals.map(\.id) == [first.id, c.id, second.id, a.id, third.id, b.id])
        #expect(throws: DayPerkInputError.self) { try controller.moveActive(first.id, offset: 1) }
        try controller.move(b.id, offset: -2)
        #expect(controller.goals.map(\.id) == [first.id, b.id, second.id, c.id, third.id, a.id])
    }

    @Test func historicalCapacityIsIndependentOfTheHundredActiveGoalLimit() throws {
        var history = (0 ..< 9999).map { index -> RewardGoal in
            var value = goal("History " + String(index))
            value.state = .failed; value.failedAmount = 0; value.failedAt = date(10)
            return value
        }
        let active = goal("Active", deadline: nil)
        history.append(active)
        let data = RewardGoalsData(goals: history)
        try data.validate()
        let store = HistoryPreferences()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        let controller = RewardGoalsController(defaults: store, notifications: HistoryNotifications())
        #expect(controller.goals.count == 10000 && controller.progress.count == 10000)
        #expect(throws: DayPerkInputError.self) { try controller.save(goal("Too many", deadline: nil)) }
        var tooManyActive = RewardGoalsData(goals: (0 ... 100).map { goal("Active " + String($0), deadline: nil) })
        #expect(throws: DayPerkInputError.self) { try tooManyActive.validate() }
        tooManyActive.goals.removeLast()
        try tooManyActive.validate()
    }

    @Test func savingAmongTenThousandRecordsPersistsOnceAndKeepsEveryHistoricalRecord() throws {
        let history = (0 ..< 9999).map { index -> RewardGoal in
            var value = goal("History " + String(index))
            value.state = .failed; value.failedAmount = 0; value.failedAt = date(10)
            return value
        }
        let active = goal("Editable", deadline: nil)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-history-timing-" + UUID().uuidString)
        let store = UserDataStore(directory: directory)
        try store.persist([RewardGoalsController.storageKey: JSONEncoder().encode(RewardGoalsData(goals: history + [active]))])
        let controller = RewardGoalsController(defaults: store, notifications: HistoryNotifications())
        var edited = controller.goals.last!
        edited.name = "Edited"
        let clock = ContinuousClock(), started = clock.now
        try controller.save(edited)
        let elapsed = started.duration(to: clock.now)
        let milliseconds = Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15
        print("GOAL_SAVE_10000_RECORDS_MS=" + String(format: "%.2f", milliseconds) + " STORE=" + directory.path)
        #expect(controller.goals.count == 10000 && Array(controller.goals.prefix(9999)) == history && controller.goals.last?.name == "Edited")
        let saved = try JSONDecoder().decode(RewardGoalsData.self, from: #require(store.data(forKey: RewardGoalsController.storageKey)))
        #expect(saved == controller.data)
        let reopened = UserDataStore(directory: directory)
        #expect(reopened.data(forKey: RewardGoalsController.storageKey) == store.data(forKey: RewardGoalsController.storageKey))
    }

    @Test func oldFailedRecordsMigrateToFrozenSnapshotsWithoutInventingLostHistory() throws {
        for version in [1, 2] {
            var old = goal("Old")
            old.state = .awaitingDecision
            var legacy = RewardGoalsData(goals: [old], observations: [.init(day: "2026-12-10", currencyCode: "CNY", observedCents: 12000,
                allocations: [old.runID.uuidString: 12000])], scheduleTimeZoneID: "GMT")
            legacy.version = version
            let store = HistoryPreferences()
            store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(legacy)
            let controller = RewardGoalsController(defaults: store, notifications: HistoryNotifications())
            let migrated = controller.goals[0]
            #expect(controller.data.version == 4 && migrated.state == .failed && migrated.failedAmount == 120)
            #expect(WorkPlan.dayKey(try #require(migrated.failedAt), calendar: calendar) == "2026-12-10")
            #expect(controller.progress[old.id]?.rawAmount == 120)
            try controller.data.validate()
        }
    }

    @Test func versionFourHistoryCannotBeRelabeledAsAnEarlierSchemaForAnOlderApp() throws {
        let (controller, _, original) = try failed()
        _ = try controller.extend(original.id, deadlineDay: "2026-12-20")
        var downgraded = controller.data
        downgraded.version = 2
        #expect(throws: DayPerkInputError.self) { try downgraded.validate() }
        let encoded = try JSONEncoder().encode(controller.data)
        let restored = try JSONDecoder().decode(RewardGoalsData.self, from: encoded)
        #expect(restored == controller.data && restored.version == 4)
    }

    @Test func backupPreservesFrozenFailuresAndTheRetryAndContinuationLineage() throws {
        let (controller, store, original) = try failed()
        let continuation = try controller.extend(original.id, deadlineDay: "2026-12-20")
        let retry = try controller.restart(original.id, startDay: "2026-12-11")
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: image)
        let restoredStore = HistoryPreferences()
        try AppDataBackup.restore(archive, defaults: restoredStore, domain: "app.dayperk.tests.history-backup", backgroundURL: image)
        let restored = RewardGoalsController(defaults: restoredStore, notifications: HistoryNotifications())
        #expect(restored.data == controller.data && restored.progress == controller.progress)
        #expect(restored.goals[0].failedAmount == 120 && restored.goals[0].continuedByGoalID == continuation.id)
        #expect(restored.progress[continuation.id]?.rawAmount == 120 && restored.progress[retry.id]?.rawAmount == 0)
    }
}

private struct HistoryNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}

private final class HistoryPreferences: UserDataPreferences {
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
