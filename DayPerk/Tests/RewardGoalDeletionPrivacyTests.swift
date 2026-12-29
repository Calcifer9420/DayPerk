import Foundation
import Testing
@testable import DayPerk

@MainActor struct RewardGoalDeletionPrivacyTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func goal(_ name: String, start: String = "2026-12-01", target: Double = 1000) -> RewardGoal {
        RewardGoal(name: name, reward: "Reward " + name, targetAmount: target, currencyCode: "CNY", startDay: start, checkMode: .monthly)
    }
    private func source(_ amount: Double = 120) throws -> (RewardGoalsController, DeletionPreferences, RewardGoal, DeletionNotifications) {
        let store = DeletionPreferences(), notifications = DeletionNotifications()
        let controller = RewardGoalsController(defaults: store, notifications: notifications)
        let value = goal("SourceUniqueName")
        try controller.save(value)
        let settled = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 18))!
        controller.refresh(samples: [.init(day: "2026-12-01", currencyCode: "CNY", amount: amount, settledAt: settled)], businessDay: "2026-12-01", calendar: calendar, at: settled)
        return (controller, store, value, notifications)
    }
    private func encoded(_ controller: RewardGoalsController) throws -> String {
        String(data: try JSONEncoder().encode(controller.data), encoding: .utf8)!
    }
    private func assertErased(_ value: RewardGoal, from controller: RewardGoalsController) throws {
        let text = try encoded(controller)
        for secret in [value.id.uuidString, value.runID.uuidString, value.name, value.reward] { #expect(!text.contains(secret)) }
        #expect(!controller.goals.contains(where: { $0.id == value.id }) && controller.progress[value.id] == nil)
        try controller.data.validate()
    }

    @Test func cancellationHasItsOwnStateAndPreservesThePreTransferSnapshot() throws {
        for amount in [120.0, -40.0, 0.0] {
            let (controller, _, original, _) = try source(amount)
            try controller.cancel(original.id, disposition: .oneMonth)
            let cancelled = try #require(controller.goals.first)
            #expect(cancelled.state == .cancelled && cancelled.isCancelled && !cancelled.state.isFailed)
            #expect(cancelled.failedAmount == amount && cancelled.failedAt != nil && controller.progress[original.id]?.rawAmount == amount)
            let before = controller.data
            #expect(throws: DayPerkInputError.self) { try controller.extend(original.id, deadlineDay: "2026-12-20") }
            #expect(throws: DayPerkInputError.self) { try controller.cancel(original.id, disposition: .oneMonth) }
            #expect(controller.data == before)
            let retry = try controller.restart(original.id, startDay: "2026-12-02")
            #expect(controller.goals[0] == cancelled && controller.progress[retry.id]?.rawAmount == 0)
        }
    }

    @Test func cancellationCanAtomicallyMovePositiveOrNegativeFundsToAFutureGoal() throws {
        for amount in [120.0, -40.0] {
            let (controller, store, original, _) = try source(amount)
            let future = goal("Future", start: "2026-12-20", target: 120)
            try controller.save(future)
            let writes = store.writes
            var completions = 0
            controller.didComplete = { _ in completions += 1 }
            try controller.cancel(original.id, disposition: .transfer, transferringTo: future.id)
            #expect(store.writes == writes + 1 && controller.goals[0].state == .cancelled && controller.goals[0].failedAmount == amount)
            #expect(controller.progress[original.id]?.rawAmount == 0 && controller.progress[future.id]?.rawAmount == amount)
            #expect(controller.goals[1].state == (amount > 0 ? .completed : .active) && completions == (amount > 0 ? 1 : 0))
            if amount > 0 { #expect(controller.progress[future.id]?.fraction == 1 && controller.goals[1].completedAmount == future.targetAmount) }
            try controller.data.validate()
        }
    }

    @Test func cancellationPersistenceFailureChangesNeitherStateMoneyNorCompletion() throws {
        let (controller, store, original, _) = try source()
        let future = goal("Future", start: "2026-12-20", target: 120)
        try controller.save(future)
        #expect(controller.transferTargets(for: original.id).contains(where: { $0.id == future.id }))
        let before = controller.data, bytes = store.values[RewardGoalsController.storageKey] as? Data
        store.succeeds = false
        var completions = 0
        controller.didComplete = { _ in completions += 1 }
        #expect(throws: (any Error).self) { try controller.cancel(original.id, disposition: .transfer, transferringTo: future.id) }
        #expect(controller.data == before && store.values[RewardGoalsController.storageKey] as? Data == bytes && completions == 0)
    }

    @Test func aCompletedGoalCannotBeCancelledAndCancelledEditingCannotChangeItsResult() throws {
        let (controller, _, original, _) = try source()
        try controller.cancel(original.id, disposition: .oneMonth)
        var cancelled = controller.goals[0]
        cancelled.name = "Renamed cancellation"; cancelled.reward = "Updated reward"
        try controller.save(cancelled)
        #expect(controller.goals[0] == cancelled)
        cancelled.failedAmount = 0
        #expect(throws: DayPerkInputError.self) { try controller.save(cancelled) }
        var completed = goal("Completed", target: 120)
        completed.checkMode = .daily
        try controller.save(completed)
        try controller.save(completed, importingFrom: [original.id])
        #expect(controller.goals[1].state == .completed)
        let before = controller.data
        #expect(throws: DayPerkInputError.self) { try controller.cancel(completed.id, disposition: .oneMonth) }
        #expect(controller.data == before)
    }

    @Test func deletingEveryStateErasesTheRecordAndIdentifiersRatherThanArchivingIt() throws {
        for state: RewardGoalState in [.active, .completed, .cancelled, .failed] {
            let store = DeletionPreferences(), notifications = DeletionNotifications()
            var original = goal("DeletedUniqueName", start: "2026-01-17")
            original.state = state
            if state == .completed { original.completedAmount = 120; original.completedAt = Date() }
            if state == .failed || state == .cancelled { original.failedAmount = 120; original.failedAt = Date() }
            let snapshot = RewardGoalAllocationSnapshot(mode: .weighted, shares: [.init(runID: original.runID, currencyCode: "CNY", startDay: original.startDay, weight: 100)])
            let data = RewardGoalsData(goals: [original], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 12000, allocations: [original.runID.uuidString: 12000], allocationSnapshot: snapshot)], deliveredRunIDs: [original.runID], allocationPlans: [.init(effectiveDay: "2026-01-17", snapshot: snapshot)])
            store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
            let controller = RewardGoalsController(defaults: store, notifications: notifications)
            try controller.remove(original.id)
            try assertErased(original, from: controller)
            #expect(controller.goals.isEmpty && controller.data.observations[0].consumedCents == 12000)
            #expect(!(try encoded(controller)).contains("2026-01-17"))
            #expect(notifications.removed == [original.runID])
            let restored = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
            try assertErased(original, from: restored)
        }
    }

    @Test func deletingATransferSourcePreservesOnlyTheSurvivorsMoneyAndAnonymousConsumption() throws {
        for amount: Int64 in [10000, -10000] {
            let store = DeletionPreferences()
            let a = goal("DeletedSource"), b = goal("SurvivingTarget", start: "2026-12-20")
            let snapshot = RewardGoalAllocationSnapshot(mode: .weighted, shares: [.init(runID: a.runID, currencyCode: "CNY", startDay: a.startDay, weight: 100)])
            let data = RewardGoalsData(goals: [a, b], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 3 * amount, allocations: [a.runID.uuidString: 3 * amount], allocationSnapshot: snapshot)], manualTransfers: [.init(day: "2026-12-06", currencyCode: "CNY", sourceRunID: a.runID, targetRunID: b.runID, cents: amount)])
            try data.validate()
            store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
            let controller = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
            try controller.remove(a.id)
            try assertErased(a, from: controller)
            #expect(controller.progress[b.id]?.rawAmount == Double(amount) / 100)
            #expect(controller.data.observations[0].consumedCents == 3 * amount && controller.data.anonymousConsumedCents == ["CNY": -amount])
            #expect(controller.data.manualTransfers == nil && controller.data.anonymousAdjustments?.first?.cents == amount)
            let bytes = store.values[RewardGoalsController.storageKey] as? Data
            let reloaded = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
            #expect(reloaded.data == controller.data && store.values[RewardGoalsController.storageKey] as? Data == bytes)
            try controller.remove(b.id)
            try assertErased(a, from: controller)
            try assertErased(b, from: controller)
            #expect(controller.goals.isEmpty && controller.data.anonymousAdjustments == nil && controller.data.anonymousConsumedCents == nil)
            #expect(controller.data.observations[0].consumedCents == 3 * amount)
        }
    }

    @Test func deletingATransferReceiverPreservesTheSendersSignedBalance() throws {
        for amount: Int64 in [10000, -10000] {
            let store = DeletionPreferences()
            let a = goal("SurvivingSender"), b = goal("DeletedReceiver", start: "2026-12-20")
            let data = RewardGoalsData(goals: [a, b], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 3 * amount, allocations: [a.runID.uuidString: 3 * amount])], manualTransfers: [.init(day: "2026-12-06", currencyCode: "CNY", sourceRunID: a.runID, targetRunID: b.runID, cents: amount)])
            store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
            let controller = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
            try controller.remove(b.id)
            try assertErased(b, from: controller)
            #expect(controller.progress[a.id]?.rawAmount == Double(2 * amount) / 100)
            #expect(controller.data.anonymousAdjustments?.first?.cents == -amount && controller.data.anonymousConsumedCents == ["CNY": amount])
            try controller.remove(a.id)
            try assertErased(a, from: controller)
            #expect(controller.data.observations[0].consumedCents == 3 * amount && controller.data.anonymousAdjustments == nil && controller.data.anonymousConsumedCents == nil)
        }
    }

    @Test func deletionAndTransferCommitOnceAndFailurePreservesBothIdentityAndNotification() throws {
        let (controller, store, original, notifications) = try source()
        let target = goal("Future", start: "2026-12-20", target: 120)
        try controller.save(target)
        let before = controller.data, bytes = store.values[RewardGoalsController.storageKey] as? Data
        store.succeeds = false
        #expect(throws: (any Error).self) { try controller.remove(original.id, transferringTo: target.id) }
        #expect(controller.data == before && notifications.removed.isEmpty && store.values[RewardGoalsController.storageKey] as? Data == bytes)
        store.succeeds = true
        var events = 0
        controller.didComplete = { _ in events += 1 }
        let writes = store.writes
        try controller.remove(original.id, transferringTo: target.id)
        try assertErased(original, from: controller)
        #expect(store.writes == writes + 1 && notifications.removed == [original.runID] && controller.goals[0].state == .completed && events == 1)
        #expect(controller.progress[target.id]?.rawAmount == 120)
    }

    @Test func deletionCleansRetryAndContinuationLinksWithoutRemovingSurvivingHistory() throws {
        let (controller, _, original, _) = try source()
        try controller.cancel(original.id, disposition: .oneMonth)
        var child = try controller.restart(original.id, startDay: "2026-12-02")
        child.name = "Retained child"; child.reward = "Retained reward"
        try controller.save(child)
        try controller.remove(original.id)
        try assertErased(original, from: controller)
        #expect(controller.goals[0].id == child.id && controller.goals[0].originGoalID == nil)
        let store = DeletionPreferences()
        var failed = goal("ExpiredParent")
        failed.deadlineDay = "2026-12-01"; failed.state = .failed; failed.failedAmount = 120; failed.failedAt = Date()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(RewardGoalsData(goals: [failed], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 12000, allocations: [failed.runID.uuidString: 12000])]))
        let extended = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
        var continuation = try extended.extend(failed.id, deadlineDay: "2027-01-20")
        continuation.name = "Unique continuation"; continuation.reward = "Unique continuation reward"
        try extended.save(continuation)
        try extended.remove(continuation.id)
        try assertErased(continuation, from: extended)
        #expect(extended.goals[0].id == failed.id && extended.goals[0].continuedByGoalID == nil && extended.goals[0].failedAmount == 120)
    }

    @Test func legacyOrphanRunsAndMixedTransfersMigrateWithoutRecoverableDeletedIdentities() throws {
        for version in [1, 2, 3] {
            let removed = UUID(), live = goal("Live")
            var data = RewardGoalsData(goals: [live], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 30000, allocations: [removed.uuidString: 30000])], deliveredRunIDs: [removed])
            if version > 1 { data.manualTransfers = [.init(day: "2026-12-06", currencyCode: "CNY", sourceRunID: removed, targetRunID: live.runID, cents: 10000)] }
            data.version = version
            try data.validate()
            let store = DeletionPreferences()
            store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
            let controller = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
            let currentJSON = try encoded(controller)
            #expect(controller.data.version == 4 && !currentJSON.contains(removed.uuidString))
            #expect(controller.progress[live.id]?.rawAmount == (version > 1 ? 100 : 0))
            try controller.data.validate()
        }
    }

    @Test func legacyCancellationFlagMigratesToARealCancelledState() throws {
        var old = goal("Legacy cancelled")
        old.state = .failed; old.failedAmount = -40; old.failedAt = Date(); old.endedByCancellation = true
        var data = RewardGoalsData(goals: [old], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: -4000, allocations: [old.runID.uuidString: -4000])])
        data.version = 3
        let store = DeletionPreferences()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        let controller = RewardGoalsController(defaults: store, notifications: DeletionNotifications())
        #expect(controller.goals[0].state == .cancelled && controller.goals[0].endedByCancellation == nil && controller.progress[old.id]?.rawAmount == -40)
        try controller.data.validate()
    }

    @Test func malformedAnonymousAccountingAndUnknownRunsAreRejected() throws {
        let a = goal("A")
        var data = RewardGoalsData(goals: [a], anonymousAdjustments: [.init(day: "2026-12-01", currencyCode: "CNY", runID: a.runID, cents: 100)], anonymousConsumedCents: ["CNY": -100])
        try data.validate()
        data.anonymousConsumedCents = ["CNY": -99]
        #expect(throws: DayPerkInputError.self) { try data.validate() }
        data.anonymousConsumedCents = ["CNY": -100]
        data.anonymousAdjustments?[0].runID = UUID()
        #expect(throws: DayPerkInputError.self) { try data.validate() }
        data = RewardGoalsData(observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 1, consumedCents: Int64.max)], anonymousConsumedCents: ["CNY": 1])
        #expect(throws: DayPerkInputError.self) { try data.validate() }
    }

    @Test func backupAndRestorePreserveFourStatesAndAnonymousMoneyWithoutRestoringDeletedRecords() throws {
        let (controller, store, original, _) = try source()
        try controller.cancel(original.id, disposition: .oneMonth)
        let target = goal("KeptFuture", start: "2026-12-20", target: 120)
        try controller.save(target)
        var retry = try controller.restart(original.id, startDay: "2026-12-02")
        retry.name = "Retained retry"; retry.reward = "Retained reward"
        try controller.save(retry)
        let cancelled = goal("Retained cancellation")
        try controller.save(cancelled)
        try controller.cancel(cancelled.id, disposition: .oneMonth)
        var expired = goal("Retained failure")
        expired.deadlineDay = "2026-12-01"
        try controller.save(expired)
        controller.refresh(samples: [.init(day: "2026-12-01", currencyCode: "CNY", amount: 120, settledAt: calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 18)))], businessDay: "2026-12-02", calendar: calendar)
        try controller.remove(original.id, transferringTo: target.id)
        #expect(controller.progress[target.id]?.rawAmount == target.targetAmount && controller.progress[target.id]?.fraction == 1)
        #expect(controller.goals.first(where: { $0.id == target.id })?.completedAmount == target.targetAmount)
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: image)
        let restoredStore = DeletionPreferences()
        try AppDataBackup.restore(archive, defaults: restoredStore, domain: "app.dayperk.tests.deletion-backup", backgroundURL: image)
        let restored = RewardGoalsController(defaults: restoredStore, notifications: DeletionNotifications())
        #expect(restored.data == controller.data && restored.progress == controller.progress && restored.goals.map(\.id) == [target.id, retry.id, cancelled.id, expired.id])
        #expect(Set(restored.goals.map(\.state)) == [.active, .completed, .cancelled, .failed])
        try assertErased(original, from: restored)
    }

    @Test func exportingLegacyOrphansSanitizesOnlyTheArchiveAndRestoresAnonymousAccounting() throws {
        for version in [1, 2, 3] {
            let orphan = UUID(), live = goal("Retained")
            var data = RewardGoalsData(goals: [live], observations: [.init(day: "2026-12-01", currencyCode: "CNY", observedCents: 30000, allocations: [orphan.uuidString: 30000])], deliveredRunIDs: [orphan])
            if version > 1 { data.manualTransfers = [.init(day: "2026-12-06", currencyCode: "CNY", sourceRunID: orphan, targetRunID: live.runID, cents: 10000)] }
            data.version = version
            let bytes = try JSONEncoder().encode(data)
            let store = DeletionPreferences()
            store.values[RewardGoalsController.storageKey] = bytes
            let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let archive = try AppDataBackup.create(defaults: store, backgroundURL: image)
            #expect(store.values[RewardGoalsController.storageKey] as? Data == bytes && store.writes == 0)
            let values = try AppDataBackup.validate(archive)
            let normalized = try #require(values[RewardGoalsController.storageKey] as? Data)
            #expect(!String(data: normalized, encoding: .utf8)!.contains(orphan.uuidString))
            let restoredStore = DeletionPreferences()
            try AppDataBackup.restore(archive, defaults: restoredStore, domain: "app.dayperk.tests.legacy-private-backup", backgroundURL: image)
            let restored = RewardGoalsController(defaults: restoredStore, notifications: DeletionNotifications())
            #expect(restored.data.version == 4 && restored.progress[live.id]?.rawAmount == (version > 1 ? 100 : 0))
            try restored.data.validate()
        }
    }
}

private final class DeletionNotifications: RewardGoalNotificationService {
    var removed: [UUID] = []
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
    func remove(_ id: UUID) { removed.append(id) }
}

private final class DeletionPreferences: UserDataPreferences {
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

@MainActor @Suite(.serialized)
struct RewardGoalCancellationDispositionTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(_ year: Int = 2026, _ month: Int = 1, _ day: Int = 31, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func goal(_ name: String, start: String = "2026-01-01", end: String? = "2026-02-10", target: Double = 1000) -> RewardGoal {
        RewardGoal(name: name, reward: name, targetAmount: target, currencyCode: "CNY", startDay: start, deadlineDay: end, checkMode: .monthly)
    }

    private func seeded(_ goals: [RewardGoal], amounts: [UUID: Int64], clock: CancellationTestClock) throws -> (RewardGoalsController, DeletionPreferences) {
        let store = DeletionPreferences()
        let allocations = Dictionary(uniqueKeysWithValues: goals.compactMap { value in amounts[value.id].map { (value.runID.uuidString, $0) } })
        let data = RewardGoalsData(goals: goals, observations: [.init(day: "2026-01-31", currencyCode: "CNY", observedCents: allocations.values.reduce(0, +), allocations: allocations)], scheduleTimeZoneID: calendar.timeZone.identifier)
        try data.validate()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        let controller = RewardGoalsController(defaults: store, notifications: DeletionNotifications(), now: { clock.value })
        controller.updateSettlementContext(businessDay: "2026-01-31", isSettled: true, calendar: calendar)
        return (controller, store)
    }

    @Test func immediateForfeitureClearsSignedFundsAndPreservesCancellationHistoryAndOtherGoals() throws {
        for amount: Int64 in [12000, -4000, 0] {
            let source = goal("Source"), target = goal("Other")
            let clock = CancellationTestClock(date())
            let (controller, store) = try seeded([source, target], amounts: [source.id: amount, target.id: 3000], clock: clock)
            let observations = controller.data.observations
            try controller.cancel(source.id, disposition: .forfeit)
            let ended = try #require(controller.goals.first)
            #expect(ended.state == .cancelled && ended.failedAmount == Double(amount) / 100 && ended.failedAt == clock.value)
            #expect(ended.cancellationDisposition == .forfeit && ended.cancellationExpiresAt == nil)
            #expect(controller.progress[source.id]?.rawAmount == 0 && controller.progress[target.id]?.rawAmount == 30)
            #expect(controller.data.observations == observations && controller.data.manualTransfers == nil)
            #expect(controller.data.anonymousConsumedCents?["CNY"] == (amount == 0 ? nil : amount))
            try controller.data.validate()
            let writes = store.writes
            let restored = RewardGoalsController(defaults: store, notifications: DeletionNotifications(), now: { clock.value })
            #expect(restored.goals.first == ended && restored.progress[source.id]?.rawAmount == 0 && store.writes == writes)
        }
    }

    @Test func sevenDayRetentionBlocksTransferAtItsDeadlineAndForfeitsExactlyOnceForEitherSign() throws {
        for amount: Int64 in [12000, -4000] {
            let source = goal("Source"), target = goal("Target", target: 120)
            let clock = CancellationTestClock(date())
            let (controller, store) = try seeded([source, target], amounts: [source.id: amount], clock: clock)
            try controller.cancel(source.id, disposition: .sevenDays)
            let ended = try #require(controller.goals.first), deadline = calendar.date(byAdding: .day, value: 7, to: clock.value)!
            #expect(ended.cancellationExpiresAt == deadline)
            clock.value = deadline.addingTimeInterval(-0.001)
            #expect(controller.canImport([source.id], into: target))
            clock.value = deadline
            #expect(!controller.canImport([source.id], into: target) && controller.transferTargets(for: source.id).isEmpty)
            let writes = store.writes, observations = controller.data.observations
            try controller.expireCancelledBalances()
            #expect(store.writes == writes + 1 && controller.progress[source.id]?.rawAmount == 0)
            #expect(controller.goals.first == ended && controller.data.observations == observations)
            #expect(controller.data.anonymousConsumedCents?["CNY"] == amount)
            try controller.expireCancelledBalances()
            #expect(store.writes == writes + 1 && controller.data.anonymousAdjustments?.count == 1)
            try controller.data.validate()
        }
    }

    @Test func oneMonthUsesTheCalendarMonthAndBackupRestoreNeverRenewsItsOriginalDeadline() throws {
        let source = goal("Source"), target = goal("Target", target: 120)
        let clock = CancellationTestClock(date())
        let (controller, store) = try seeded([source, target], amounts: [source.id: 12000], clock: clock)
        try controller.cancel(source.id, disposition: .oneMonth)
        let originalDeadline = try #require(controller.goals.first?.cancellationExpiresAt)
        #expect(originalDeadline == date(2026, 2, 28))
        let background = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-cancel-" + UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: background)
        let restoredStore = DeletionPreferences()
        try AppDataBackup.restore(archive, defaults: restoredStore, domain: "app.dayperk.tests.cancellation", backgroundURL: background)
        clock.value = date(2026, 2, 15)
        let retained = RewardGoalsController(defaults: restoredStore, notifications: DeletionNotifications(), now: { clock.value })
        #expect(retained.goals.first?.cancellationExpiresAt == originalDeadline && retained.progress[source.id]?.rawAmount == 120)
        clock.value = date(2026, 3, 1)
        let expired = RewardGoalsController(defaults: restoredStore, notifications: DeletionNotifications(), now: { clock.value })
        #expect(expired.goals.first?.cancellationExpiresAt == originalDeadline && expired.goals.first?.failedAmount == 120)
        #expect(expired.progress[source.id]?.rawAmount == 0 && !expired.canImport([source.id], into: target))
        try expired.data.validate()
    }

    @Test func retentionSurvivesTimeZoneChangesWithoutChangingItsAbsoluteExpiry() throws {
        let source = goal("Source"), clock = CancellationTestClock(date())
        let (controller, _) = try seeded([source], amounts: [source.id: 12000], clock: clock)
        try controller.cancel(source.id, disposition: .oneMonth)
        var archive = controller.data
        let expiry = archive.goals[0].cancellationExpiresAt
        archive.scheduleTimeZoneID = "America/New_York"
        try archive.validate()
        #expect(archive.goals[0].cancellationExpiresAt == expiry && archive.goals[0].cancellationTimeZoneID == calendar.timeZone.identifier)
    }

    @Test func cancellationTransfersRequireOverlappingPeriodsButFailedGoalTransfersCanCrossPeriods() throws {
        let source = goal("Source"), separate = goal("Separate", start: "2026-03-01", end: "2026-03-31", target: 120)
        let boundary = goal("Boundary", start: "2026-02-10", end: "2026-02-20", target: 120)
        let clock = CancellationTestClock(date())
        let (controller, _) = try seeded([source, separate, boundary], amounts: [source.id: 12000], clock: clock)
        #expect(controller.cancellationTransferTargets(for: source.id).map(\.id) == [boundary.id])
        let before = controller.data
        #expect(throws: DayPerkInputError.self) { try controller.cancel(source.id, disposition: .transfer, transferringTo: separate.id) }
        #expect(controller.data == before)
        try controller.cancel(source.id, disposition: .sevenDays)
        #expect(controller.transferTargets(for: source.id).map(\.id) == [boundary.id])
        #expect(!controller.canImport([source.id], into: separate) && controller.canImport([source.id], into: boundary))
        var failed = source
        failed.state = .failed; failed.failedAt = clock.value; failed.failedAmount = 120
        let (failedController, _) = try seeded([failed, separate], amounts: [failed.id: 12000], clock: clock)
        #expect(failedController.canImport([failed.id], into: separate))
    }

    @Test func transferringRetainedFundsRecordsTheirTransferWithoutChangingTheOriginalCancelledResult() throws {
        let source = goal("Source"), target = goal("Target", target: 120), clock = CancellationTestClock(date())
        let (controller, _) = try seeded([source, target], amounts: [source.id: 12000], clock: clock)
        try controller.cancel(source.id, disposition: .sevenDays)
        var ended = try #require(controller.goals.first)
        try controller.save(target, importingFrom: [source.id])
        ended.cancellationDisposition = .transfer; ended.cancellationExpiresAt = nil
        #expect(controller.goals.first == ended && controller.progress[source.id]?.rawAmount == 0)
        #expect(controller.goals.last?.state == .completed && controller.goals.last?.completedAmount == 120)
        try controller.data.validate()
    }

    @Test func aDispositionMustBeExplicitAndTransferRequiresOneValidDestination() throws {
        let source = goal("Source"), target = goal("Target", target: 120), clock = CancellationTestClock(date())
        let (controller, store) = try seeded([source, target], amounts: [source.id: 12000], clock: clock)
        let before = controller.data
        #expect(throws: DayPerkInputError.self) { try controller.cancel(source.id, disposition: .transfer) }
        for disposition in [RewardGoalCancellationDisposition.forfeit, .sevenDays, .oneMonth] {
            #expect(throws: DayPerkInputError.self) { try controller.cancel(source.id, disposition: disposition, transferringTo: target.id) }
        }
        #expect(controller.data == before && store.writes == 0)
        try controller.cancel(source.id, disposition: .transfer, transferringTo: target.id)
        #expect(controller.goals.first?.cancellationDisposition == .transfer && controller.progress[source.id]?.rawAmount == 0)
        #expect(controller.goals.last?.state == .completed && controller.progress[target.id]?.fraction == 1)
    }

    @Test func anOldCancelledBalanceExpiresFromItsHistoricalCancellationDateInsteadOfReceivingANewMonth() throws {
        var source = goal("Old", start: "2025-01-01", end: "2025-02-01")
        source.state = .cancelled; source.failedAt = date(2025); source.failedAmount = 120
        let clock = CancellationTestClock(date())
        let (controller, store) = try seeded([source], amounts: [source.id: 12000], clock: clock)
        let ended = try #require(controller.goals.first)
        #expect(ended.cancellationDisposition == .oneMonth && ended.cancellationExpiresAt == date(2025, 2, 28))
        #expect(ended.failedAmount == 120 && controller.progress[source.id]?.rawAmount == 0 && store.writes == 1)
        let bytes = store.values[RewardGoalsController.storageKey] as? Data
        _ = RewardGoalsController(defaults: store, notifications: DeletionNotifications(), now: { clock.value })
        #expect(store.writes == 1 && store.values[RewardGoalsController.storageKey] as? Data == bytes)
    }

    @Test func invalidCancellationMetadataAndOverlongOrNonfiniteDeadlinesCannotBeImported() throws {
        let source = goal("Source"), clock = CancellationTestClock(date())
        let (controller, _) = try seeded([source], amounts: [source.id: 12000], clock: clock)
        try controller.cancel(source.id, disposition: .sevenDays)
        let valid = controller.data
        for transform: (inout RewardGoal) -> Void in [
            { $0.cancellationExpiresAt = self.date(2027) },
            { $0.cancellationExpiresAt = Date(timeIntervalSince1970: .infinity) },
            { $0.cancellationExpiresAt = nil },
            { $0.cancellationExpiresAt = self.date(2026, 2, 8) },
            { $0.cancellationDisposition = nil },
            { $0.cancellationDisposition = .forfeit; $0.cancellationExpiresAt = nil },
            { $0.state = .active; $0.failedAt = nil; $0.failedAmount = nil },
            { $0.cancellationTimeZoneID = "Not/AZone" }
        ] {
            var invalid = valid
            transform(&invalid.goals[0])
            #expect(throws: DayPerkInputError.self) { try invalid.validate() }
        }
        var dictionary = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(valid)) as? [String: Any])
        var goals = try #require(dictionary["goals"] as? [[String: Any]])
        goals[0]["cancellationDisposition"] = "forever"
        dictionary["goals"] = goals
        #expect(throws: (any Error).self) { try JSONDecoder().decode(RewardGoalsData.self, from: JSONSerialization.data(withJSONObject: dictionary)) }
        try valid.validate()
    }

    @Test func expiryPersistenceFailureCannotMakeExpiredFundsAvailableAndLaterRetryCommitsOnce() throws {
        let source = goal("Source"), target = goal("Target", target: 120), clock = CancellationTestClock(date())
        let (controller, store) = try seeded([source, target], amounts: [source.id: 12000], clock: clock)
        try controller.cancel(source.id, disposition: .sevenDays)
        let before = controller.data
        clock.value = calendar.date(byAdding: .day, value: 7, to: clock.value)!
        store.succeeds = false
        #expect(throws: (any Error).self) { try controller.expireCancelledBalances() }
        #expect(controller.data == before && !controller.canImport([source.id], into: target))
        store.succeeds = true
        try controller.expireCancelledBalances()
        #expect(controller.progress[source.id]?.rawAmount == 0 && controller.goals.first?.failedAmount == 120)
        try controller.data.validate()
    }

    @Test func expiryPersistenceFailureDuringInitializationRetainsValidDataAndCanRetryAfterStorageRecovers() throws {
        var source = goal("Old source", start: "2025-01-01", end: nil)
        let target = goal("Target", start: "2025-01-01", end: nil, target: 120)
        source.state = .cancelled; source.failedAt = date(2025); source.failedAmount = 120
        source.cancellationDisposition = .oneMonth; source.cancellationExpiresAt = date(2025, 2, 28)
        source.cancellationTimeZoneID = calendar.timeZone.identifier
        let data = RewardGoalsData(goals: [source, target], observations: [.init(day: "2025-01-31", currencyCode: "CNY",
            observedCents: 12000, allocations: [source.runID.uuidString: 12000])], scheduleTimeZoneID: calendar.timeZone.identifier)
        try data.validate()
        let store = DeletionPreferences(), bytes = try JSONEncoder().encode(data), clock = CancellationTestClock(date())
        store.values[RewardGoalsController.storageKey] = bytes
        store.succeeds = false
        let controller = RewardGoalsController(defaults: store, notifications: DeletionNotifications(), now: { clock.value })
        #expect(controller.goals.count == 2 && controller.lastError == L10n.text("goals.error.save"))
        #expect(controller.progress[source.id]?.rawAmount == 120 && !controller.canImport([source.id], into: target))
        #expect(store.values[RewardGoalsController.storageKey] as? Data == bytes)
        store.succeeds = true
        try controller.expireCancelledBalances()
        #expect(controller.progress[source.id]?.rawAmount == 0 && controller.lastError == nil)
        #expect(controller.goals.first?.failedAmount == 120 && controller.goals.first?.cancellationExpiresAt == source.cancellationExpiresAt)
        let writes = store.writes
        try controller.expireCancelledBalances()
        #expect(store.writes == writes)
        try controller.data.validate()
    }
}

private final class CancellationTestClock {
    var value: Date
    init(_ value: Date) { self.value = value }
}
