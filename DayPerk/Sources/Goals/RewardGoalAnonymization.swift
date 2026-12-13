import Foundation

enum RewardGoalAnonymization {
    static func erase(_ goal: RewardGoal, in data: inout RewardGoalsData) throws {
        data.goals.removeAll { $0.id == goal.id }
        try eraseRuns([goal.runID], in: &data)
        clearMissingLinks(in: &data)
    }

    static func sanitizeLegacy(_ data: inout RewardGoalsData) throws {
        let live = Set(data.goals.map(\.runID))
        var referenced = data.deliveredRunIDs
        for observation in data.observations {
            referenced.formUnion(observation.allocations.keys.compactMap(UUID.init(uuidString:)))
            referenced.formUnion((observation.baseline?.allocations.keys.map { $0 } ?? []).compactMap(UUID.init(uuidString:)))
            referenced.formUnion(observation.allocationSnapshot?.shares.map(\.runID) ?? [])
        }
        for plan in data.allocationPlans ?? [] { referenced.formUnion(plan.snapshot.shares.map(\.runID)) }
        for transfer in data.manualTransfers ?? [] { referenced.formUnion([transfer.sourceRunID, transfer.targetRunID]) }
        for adjustment in data.anonymousAdjustments ?? [] { referenced.insert(adjustment.runID) }
        let orphaned = referenced.subtracting(live)
        if !orphaned.isEmpty { try eraseRuns(orphaned, in: &data) }
        clearMissingLinks(in: &data)
    }

    private static func eraseRuns(_ runs: Set<UUID>, in data: inout RewardGoalsData) throws {
        let keys = Set(runs.map(\.uuidString))
        for index in data.observations.indices {
            var entry = data.observations[index]
            let observedKeys = Set(entry.allocations.keys).intersection(keys)
            let baselineKeys = Set(entry.baseline?.allocations.keys.map { $0 } ?? []).intersection(keys)
            for run in observedKeys {
                if let amount = entry.allocations.removeValue(forKey: run) {
                    entry.consumedCents = try adding(entry.consumedCents ?? 0, amount)
                }
            }
            if var baseline = entry.baseline {
                for run in baselineKeys {
                    if let amount = baseline.allocations.removeValue(forKey: run) {
                        baseline.consumedCents = try adding(baseline.consumedCents ?? 0, amount)
                    }
                }
                entry.baseline = baseline
            }
            entry.allocationSnapshot?.shares.removeAll { runs.contains($0.runID) }
            data.observations[index] = entry
        }
        if var plans = data.allocationPlans {
            for index in plans.indices { plans[index].snapshot.shares.removeAll { runs.contains($0.runID) } }
            plans.removeAll { $0.snapshot.shares.isEmpty }
            data.allocationPlans = plans.isEmpty ? nil : plans
        }
        data.deliveredRunIDs.subtract(runs)
        var consumed = data.anonymousConsumedCents ?? [:]
        var adjustments: [String: RewardGoalAnonymousAdjustment] = [:]
        func collect(_ adjustment: RewardGoalAnonymousAdjustment) throws {
            let key = adjustment.currencyCode + ":" + adjustment.day + ":" + adjustment.runID.uuidString
            if var previous = adjustments[key] {
                previous.cents = try adding(previous.cents, adjustment.cents)
                adjustments[key] = previous
            } else { adjustments[key] = adjustment }
        }
        for adjustment in data.anonymousAdjustments ?? [] {
            if runs.contains(adjustment.runID) { consumed[adjustment.currencyCode] = try adding(consumed[adjustment.currencyCode, default: 0], adjustment.cents) }
            else { try collect(adjustment) }
        }
        var retained: [RewardGoalTransfer] = []
        for transfer in data.manualTransfers ?? [] {
            let removedSource = runs.contains(transfer.sourceRunID), removedTarget = runs.contains(transfer.targetRunID)
            if !removedSource && !removedTarget { retained.append(transfer); continue }
            if removedSource && removedTarget { continue }
            let amount = removedSource ? transfer.cents : -transfer.cents
            let survivor = removedSource ? transfer.targetRunID : transfer.sourceRunID
            try collect(.init(day: transfer.day, currencyCode: transfer.currencyCode, runID: survivor, cents: amount))
            consumed[transfer.currencyCode] = try adding(consumed[transfer.currencyCode, default: 0], -amount)
        }
        data.manualTransfers = retained.isEmpty ? nil : retained
        let anonymous = adjustments.values.filter { $0.cents != 0 }.sorted { ($0.day, $0.currencyCode, $0.runID.uuidString) < ($1.day, $1.currencyCode, $1.runID.uuidString) }
        data.anonymousAdjustments = anonymous.isEmpty ? nil : anonymous
        consumed = consumed.filter { $0.value != 0 }
        data.anonymousConsumedCents = consumed.isEmpty ? nil : consumed
    }

    private static func clearMissingLinks(in data: inout RewardGoalsData) {
        let ids = Set(data.goals.map(\.id))
        for index in data.goals.indices {
            if let origin = data.goals[index].originGoalID, !ids.contains(origin) { data.goals[index].originGoalID = nil }
            if let continuation = data.goals[index].continuedByGoalID, !ids.contains(continuation) { data.goals[index].continuedByGoalID = nil }
        }
    }

    private static func adding(_ left: Int64, _ right: Int64) throws -> Int64 {
        let (value, overflow) = left.addingReportingOverflow(right)
        guard !overflow else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
        return value
    }
}
