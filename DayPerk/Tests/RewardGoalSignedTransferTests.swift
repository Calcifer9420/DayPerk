import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct RewardGoalSignedTransferTests {
    func goal(_ name: String, amount: Double = 1000, currency: String = "CNY", allowsNegative: Bool = false) -> RewardGoal {
        RewardGoal(name: name, reward: "Reward " + name, targetAmount: amount, currencyCode: currency,
                   startDay: "2026-12-01", checkMode: .monthly, allowsNegative: allowsNegative)
    }

    func seeded(_ goals: [RewardGoal], amounts: [UUID: Int64]) throws -> (RewardGoalsController, SignedTransferPreferences) {
        let store = SignedTransferPreferences()
        let allocations = Dictionary(uniqueKeysWithValues: goals.compactMap { goal in
            amounts[goal.id].map { (goal.runID.uuidString, $0) }
        })
        let data = RewardGoalsData(goals: goals, observations: [.init(day: "2026-12-01", currencyCode: "CNY",
            observedCents: allocations.values.reduce(0, +), allocations: allocations)])
        try data.validate()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        return (RewardGoalsController(defaults: store, notifications: SignedTransferNotifications()), store)
    }

    @Test func aNewDraftCanSelectAndImportAnEntireNegativeBalanceWithoutChangingTheSourceUntilSaving() throws {
        let source = goal("DebtSource"), draft = goal("NewDraft")
        let (controller, store) = try seeded([source], amounts: [source.id: -30000])
        let original = controller.data
        #expect(controller.importSources(for: draft).map(\.id) == [source.id])
        #expect(controller.data == original && store.writes == 0)
        try controller.save(draft, importingFrom: [source.id])
        #expect(controller.progress[source.id]?.rawAmount == 0 && controller.progress[draft.id]?.rawAmount == -300)
        #expect(controller.progress[draft.id]?.amount == 0 && controller.goals.last?.state == .active)
        #expect(controller.data.manualTransfers?.last?.cents == -30000 && store.writes == 1)
        #expect(RewardGoalAllocation.balances(in: controller.data).values.reduce(0, +) == -30000)
        try controller.data.validate()
    }

    @Test func editingAndImportingFromFailedOrCancelledSourcesPreservesTheDebtAndFrozenHistory() throws {
        for state in [RewardGoalState.active, .failed, .cancelled] {
            for allowsNegative in [false, true] {
                var source = goal("DebtSource")
                source.state = state
                if state != .active { source.failedAt = Date(); source.failedAmount = -300 }
                var target = goal("Receiver", allowsNegative: allowsNegative)
                let (controller, _) = try seeded([source, target], amounts: [source.id: -30000, target.id: 10000])
                var history = try #require(controller.goals.first)
                target.name = "Edited Receiver"
                try controller.save(target, importingFrom: [source.id])
                if state == .cancelled { history.cancellationDisposition = .transfer; history.cancellationExpiresAt = nil }
                #expect(controller.goals.first == history)
                #expect(controller.progress[source.id]?.rawAmount == 0 && controller.progress[target.id]?.rawAmount == -200)
                #expect(controller.progress[target.id]?.amount == (allowsNegative ? -200 : 0))
                #expect(RewardGoalAllocation.balances(in: controller.data).values.reduce(0, +) == -20000)
                try controller.data.validate()
            }
        }
    }

    @Test func deletingOrCancellingWithTransferMovesNegativeAmountsWithTheirOriginalSign() throws {
        for removing in [false, true] {
            let source = goal("SourceUniqueDebt"), target = goal("Receiver")
            let (controller, _) = try seeded([source, target], amounts: [source.id: -30000, target.id: 5000])
            if removing { try controller.remove(source.id, transferringTo: target.id) }
            else { try controller.cancel(source.id, disposition: .transfer, transferringTo: target.id) }
            #expect(controller.progress[target.id]?.rawAmount == -250 && controller.progress[target.id]?.amount == 0)
            #expect(controller.goals.first { $0.id == target.id }?.state == .active)
            if removing {
                let json = String(decoding: try JSONEncoder().encode(controller.data), as: UTF8.self)
                #expect(!json.contains(source.id.uuidString) && !json.contains(source.runID.uuidString) && !json.contains(source.name))
            } else {
                #expect(controller.goals.first?.state == .cancelled && controller.goals.first?.failedAmount == -300)
                #expect(controller.progress[source.id]?.rawAmount == 0)
            }
            try controller.data.validate()
        }
    }

    @Test func mixedSignedImportsOnlyCheckTheFinalNetAmountAndCelebrateOnce() throws {
        let positive = goal("Gain"), negative = goal("Debt"), later = goal("Later")
        let target = goal("Receiver", amount: 100)
        let (controller, store) = try seeded([positive, negative, later, target],
            amounts: [positive.id: 20000, negative.id: -30000, later.id: 15000, target.id: 5000])
        var celebrations = 0
        controller.didComplete = { _ in celebrations += 1 }
        try controller.save(target, importingFrom: [positive.id, negative.id])
        #expect(controller.progress[target.id]?.rawAmount == -50 && celebrations == 0)
        #expect(controller.goals.last?.state == .active)
        try controller.save(target, importingFrom: [later.id])
        #expect(controller.progress[target.id]?.rawAmount == 100 && celebrations == 1)
        let completed = try #require(controller.goals.last)
        #expect(completed.state == .completed && completed.completedAmount == 100)
        try controller.save(completed)
        let restored = RewardGoalsController(defaults: store, notifications: SignedTransferNotifications())
        #expect(restored.goals.last == completed && celebrations == 1)
    }

    @Test func invalidCurrencyAndFailedPersistenceCannotPartiallyMoveNegativeFunds() throws {
        let source = goal("Debt"), target = goal("Receiver"), foreign = goal("USD", currency: "USD")
        let (controller, store) = try seeded([source, target, foreign], amounts: [source.id: -30000])
        let original = controller.data
        #expect(controller.importSources(for: foreign).isEmpty)
        #expect(throws: DayPerkInputError.self) { try controller.save(foreign, importingFrom: [source.id]) }
        store.succeeds = false
        #expect(throws: (any Error).self) { try controller.save(target, importingFrom: [source.id]) }
        #expect(controller.data == original && controller.progress[source.id]?.rawAmount == -300)
    }

    @Test func positiveTransfersStillWorkAndBackupRestoreKeepsTheSignedLedger() throws {
        for amount: Int64 in [-30000, 30000] {
            let source = goal("Source"), target = goal("Receiver", allowsNegative: true)
            let (controller, store) = try seeded([source, target], amounts: [source.id: amount])
            try controller.save(target, importingFrom: [source.id])
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-signed-goal-" + UUID().uuidString)
            let background = directory.appendingPathComponent("background.png")
            let archive = try AppDataBackup.create(defaults: store, backgroundURL: background)
            let destination = UserDataStore(directory: directory)
            try AppDataBackup.restore(archive, defaults: destination, domain: "app.dayperk.tests.signed-goals", backgroundURL: background)
            let restored = RewardGoalsController(defaults: destination, notifications: SignedTransferNotifications())
            #expect(restored.progress[target.id]?.rawAmount == Double(amount) / 100 && restored.progress[source.id]?.rawAmount == 0)
            #expect(restored.data.manualTransfers?.last?.cents == amount)
            try restored.data.validate()
        }
    }
}

struct SignedTransferNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}

final class SignedTransferPreferences: UserDataPreferences {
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
struct RewardGoalCapacityTests {
    private func goal(_ name: String, target: Double = 1000, currency: String = "CNY", weight: Double = 1) -> RewardGoal {
        RewardGoal(name: name, reward: name, targetAmount: target, currencyCode: currency,
                   startDay: "2026-12-01", checkMode: .monthly, weight: weight)
    }

    private func seeded(_ goals: [RewardGoal], amounts: [UUID: Int64] = [:]) throws -> (RewardGoalsController, SignedTransferPreferences) {
        let store = SignedTransferPreferences()
        let allocations = Dictionary(uniqueKeysWithValues: goals.compactMap { value in amounts[value.id].map { (value.runID.uuidString, $0) } })
        var data = RewardGoalsData(goals: goals)
        for currency in Set(goals.map(\.currencyCode)) {
            let runs = Set(goals.filter { $0.currencyCode == currency }.map { $0.runID.uuidString })
            let values = allocations.filter { runs.contains($0.key) }
            if !values.isEmpty {
                data.observations.append(.init(day: "2026-12-01", currencyCode: currency,
                    observedCents: values.values.reduce(0, +), allocations: values))
            }
        }
        try data.validate()
        store.values[RewardGoalsController.storageKey] = try JSONEncoder().encode(data)
        return (RewardGoalsController(defaults: store, notifications: SignedTransferNotifications()), store)
    }

    @Test func clippedWeightedSharesAreRedistributedAcrossEveryRemainingGoalInTheirRelativeProportions() throws {
        let a = goal("A", target: 10, weight: 50), b = goal("B", target: 100, weight: 30), c = goal("C", target: 100, weight: 20)
        var data = RewardGoalsData(goals: [a, b, c])
        RewardGoalAllocation.apply([.init(day: "2026-12-01", currencyCode: "CNY", amount: 90)], to: &data)
        #expect(RewardGoalAllocation.amount(a, in: data) == 1000)
        #expect(RewardGoalAllocation.amount(b, in: data) == 4800)
        #expect(RewardGoalAllocation.amount(c, in: data) == 3200)
        #expect(data.observations[0].availableCents == 0)
        try data.validate()
    }

    @Test func equalRemainingWeightsReceiveEqualOverflowInsteadOfGivingItAllToTheLastGoal() throws {
        let a = goal("A", target: 10), b = goal("B"), c = goal("C")
        var data = RewardGoalsData(goals: [a, b, c])
        RewardGoalAllocation.apply([.init(day: "2026-12-01", currencyCode: "CNY", amount: 90)], to: &data)
        #expect(RewardGoalAllocation.amount(a, in: data) == 1000)
        #expect(RewardGoalAllocation.amount(b, in: data) == 4000)
        #expect(RewardGoalAllocation.amount(c, in: data) == 4000)
        let historical = data.observations[0]
        RewardGoalAllocation.apply([.init(day: "2026-12-02", currencyCode: "CNY", amount: 20)], to: &data)
        #expect(data.observations[0] == historical)
        #expect(RewardGoalAllocation.amount(a, in: data) == 1000)
        #expect(RewardGoalAllocation.amount(b, in: data) == 5000 && RewardGoalAllocation.amount(c, in: data) == 5000)
        try data.validate()
    }

    @Test func fullGoalsRemainAtTheirCapsAndUnassignedCentsArePreservedInBothAllocationModes() throws {
        for mode in RewardGoalAllocationMode.allCases {
            let values = [goal("A", target: 0.01), goal("B", target: 0.02), goal("C", target: 0.03)]
            var data = RewardGoalsData(goals: values, allocationMode: mode)
            RewardGoalAllocation.apply([.init(day: "2026-12-01", currencyCode: "CNY", amount: 0.1)], to: &data)
            #expect(values.map { RewardGoalAllocation.amount($0, in: data) } == [1, 2, 3])
            #expect(data.observations[0].availableCents == 4)
            #expect(values.reduce(0) { $0 + RewardGoalAllocation.amount($1, in: data) } + data.observations[0].availableCents == 10)
            try data.validate()
        }
    }

    @Test func manualImportRejectsOneCentOverCapacityAtomicallyButExactCapacityCompletesOnce() throws {
        let target = goal("Target", target: 100), tooLarge = goal("Too large"), exact = goal("Exact")
        let (controller, store) = try seeded([target, tooLarge, exact], amounts: [target.id: 6000, tooLarge.id: 4001, exact.id: 4000])
        let before = controller.data, bytes = store.values[RewardGoalsController.storageKey] as? Data
        #expect(!controller.canImport([tooLarge.id], into: target))
        #expect(controller.canImport([exact.id], into: target))
        #expect(throws: DayPerkInputError.self) { try controller.save(target, importingFrom: [tooLarge.id]) }
        #expect(controller.data == before && store.writes == 0 && store.values[RewardGoalsController.storageKey] as? Data == bytes)
        var completions = 0
        controller.didComplete = { _ in completions += 1 }
        try controller.save(target, importingFrom: [exact.id])
        let completed = try #require(controller.goals.first)
        #expect(completed.state == .completed && completed.completedAmount == 100 && completions == 1)
        #expect(controller.progress[target.id]?.rawAmount == 100 && controller.progress[tooLarge.id]?.rawAmount == 40.01)
        try controller.save(completed)
        #expect(completions == 1)
        try controller.data.validate()
    }

    @Test func signedNetImportsStayValidRegardlessOfSourceSelectionOrder() throws {
        let target = goal("Target", target: 100), gain = goal("Gain"), debt = goal("Debt")
        for sources in [[gain.id, debt.id], [debt.id, gain.id]] {
            let (controller, _) = try seeded([target, gain, debt], amounts: [target.id: 5000, gain.id: 12000, debt.id: -7000])
            #expect(!controller.canImport([gain.id], into: target))
            #expect(controller.canImport(sources, into: target))
            try controller.save(target, importingFrom: sources)
            #expect(controller.progress[target.id]?.rawAmount == 100 && controller.progress[gain.id]?.rawAmount == 0 && controller.progress[debt.id]?.rawAmount == 0)
            #expect(controller.data.manualTransfers?.first?.cents == -7000)
            try controller.data.validate()
        }
    }

    @Test func deletionAndCancellationDoNotTransferAnOverlargeBalanceOrEraseTheSourceOnFailure() throws {
        let target = goal("Target", target: 100), source = goal("Source")
        for removing in [false, true] {
            let (controller, store) = try seeded([target, source], amounts: [target.id: 6000, source.id: 4001])
            let before = controller.data
            #expect(!controller.transferTargets(for: source.id).contains(where: { $0.id == target.id }))
            if removing {
                #expect(throws: DayPerkInputError.self) { try controller.remove(source.id, transferringTo: target.id) }
            } else {
                #expect(throws: DayPerkInputError.self) { try controller.cancel(source.id, disposition: .transfer, transferringTo: target.id) }
            }
            #expect(controller.data == before && store.writes == 0)
        }
    }

    @Test func loweringTheTargetBelowItsCurrentBalanceIsRejectedWithoutChangingStoredFunds() throws {
        let target = goal("Target", target: 100)
        let (controller, store) = try seeded([target], amounts: [target.id: 6000])
        let before = controller.data
        var edited = target
        edited.targetAmount = 59.99
        #expect(!controller.canImport([], into: edited))
        #expect(throws: DayPerkInputError.self) { try controller.save(edited) }
        #expect(controller.data == before && store.writes == 0)
    }

    @Test func effectivePercentagesExcludeFullActiveGoalsAndRemainIndependentPerCurrency() throws {
        let a = goal("Full", target: 100, weight: 50), b = goal("B", weight: 30), c = goal("C", weight: 20), foreign = goal("USD", currency: "USD")
        let (controller, _) = try seeded([a, b, c, foreign], amounts: [a.id: 10000])
        #expect(controller.effectiveAllocationWeights == [a.id: 0, b.id: 60, c.id: 40, foreign.id: 100])
        #expect(controller.goals.map(\.weight) == [50, 30, 20, 1])
        try controller.data.validate()
    }

    @Test func oldOverfullRecordsRemainReadableAndRenameableWithoutDiscardingAnyCents() throws {
        for closed in [false, true] {
            var target = goal("Legacy", target: 100)
            if closed { target.state = .completed; target.completedAt = Date(); target.completedAmount = 150 }
            let (controller, store) = try seeded([target], amounts: [target.id: 15000])
            #expect(controller.progress[target.id]?.rawAmount == 150 && store.writes == 0)
            var renamed = try #require(controller.goals.first)
            renamed.name = "Renamed legacy"
            try controller.save(renamed)
            let restored = RewardGoalsController(defaults: store, notifications: SignedTransferNotifications())
            #expect(restored.progress[target.id]?.rawAmount == 150 && restored.goals.first?.name == renamed.name)
            #expect(restored.data.observations == controller.data.observations && restored.data.manualTransfers == nil)
            try restored.data.validate()
        }
    }

    @Test func multipleNegativeImportsCanRepairAnOldOverfullBalanceWhileAnIncompleteRepairIsRejected() throws {
        let target = goal("Legacy", target: 100), firstDebt = goal("First debt"), secondDebt = goal("Second debt")
        let (controller, store) = try seeded([target, firstDebt, secondDebt],
            amounts: [target.id: 15000, firstDebt.id: -4000, secondDebt.id: -1000])
        let before = controller.data
        #expect(!controller.canImport([firstDebt.id], into: target))
        #expect(throws: DayPerkInputError.self) { try controller.save(target, importingFrom: [firstDebt.id]) }
        #expect(controller.data == before && store.writes == 0)
        #expect(controller.canImport([firstDebt.id, secondDebt.id], into: target))
        try controller.save(target, importingFrom: [firstDebt.id, secondDebt.id])
        #expect(controller.progress[target.id]?.rawAmount == 100 && controller.progress[target.id]?.fraction == 1)
        #expect(controller.goals.first?.state == .completed && controller.goals.first?.completedAmount == 100)
        #expect(controller.progress[firstDebt.id]?.rawAmount == 0 && controller.progress[secondDebt.id]?.rawAmount == 0)
        #expect(controller.data.manualTransfers?.map(\.cents) == [-4000, -1000])
        try controller.data.validate()
    }
}
