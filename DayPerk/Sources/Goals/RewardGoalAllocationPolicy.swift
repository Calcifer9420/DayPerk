import Foundation

enum RewardGoalAllocationPercentages {
    static func normalized(_ weights: [Double]) -> [Double] {
        guard !weights.isEmpty, weights.count <= 100, weights.allSatisfy({ $0.isFinite && $0 > 0 }) else { return [] }
        let scale = weights.max()!
        let values = weights.map { $0 / scale }
        var result = Array(repeating: 0.0, count: weights.count)
        var candidates = Array(weights.indices)
        var budget = 100
        while !candidates.isEmpty {
            let total = candidates.reduce(0) { $0 + values[$1] }
            let small = candidates.filter { Double(budget) * values[$0] / total < 1 }
            if small.isEmpty {
                let exact = Dictionary(uniqueKeysWithValues: candidates.map { ($0, Double(budget) * values[$0] / total) })
                for index in candidates { result[index] = exact[index]!.rounded(.down) }
                let remaining = budget - candidates.reduce(0) { $0 + Int(result[$1]) }
                let order = candidates.sorted {
                    let left = exact[$0]! - result[$0], right = exact[$1]! - result[$1]
                    return left == right ? $0 < $1 : left > right
                }
                for index in order.prefix(remaining) { result[index] += 1 }
                break
            }
            for index in small { result[index] = 1 }
            budget -= small.count
            candidates.removeAll { small.contains($0) }
        }
        return result
    }

    static func weights(for goals: [RewardGoal], overrides: [UUID: Double] = [:]) -> [UUID: Double] {
        let values = normalized(goals.map { overrides[$0.id] ?? $0.weight })
        guard values.count == goals.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(goals.map(\.id), values))
    }
}

enum RewardGoalAllocationPolicy {
    static func snapshot(_ data: RewardGoalsData) -> RewardGoalAllocationSnapshot {
        let active = data.goals.filter { $0.state == .active }
        let weights = Dictionary(grouping: active, by: \.currencyCode).values.reduce(into: [UUID: Double]()) {
            $0.merge(RewardGoalAllocationPercentages.weights(for: $1), uniquingKeysWith: { _, new in new })
        }
        return RewardGoalAllocationSnapshot(mode: data.allocationMode, shares: active.map {
            RewardGoalAllocationShare(runID: $0.runID, currencyCode: $0.currencyCode, startDay: $0.startDay, deadlineDay: $0.deadlineDay, weight: weights[$0.id]!)
        })
    }

    static func snapshot(on day: String, in data: RewardGoalsData) -> RewardGoalAllocationSnapshot {
        let plans = (data.allocationPlans ?? []).sorted { $0.effectiveDay < $1.effectiveDay }
        return plans.last(where: { $0.effectiveDay <= day })?.snapshot ?? plans.first?.snapshot ?? snapshot(data)
    }

    static func eligible(_ snapshot: RewardGoalAllocationSnapshot, day: String, currency: String, in data: RewardGoalsData) -> [RewardGoal] {
        var goals = snapshot.shares.compactMap { share -> RewardGoal? in
            guard share.currencyCode == currency, share.startDay <= day, share.deadlineDay.map({ day <= $0 }) ?? true,
                  var goal = data.goals.first(where: { $0.runID == share.runID && $0.state == .active && $0.currencyCode == currency }) else { return nil }
            goal.weight = share.weight
            return goal
        }
        if snapshot.usesIntegerPercentages {
            let weights = RewardGoalAllocationPercentages.weights(for: goals)
            for index in goals.indices { goals[index].weight = weights[goals[index].id]! }
        }
        return goals
    }

    static func migrate(_ data: inout RewardGoalsData) throws {
        data.version = 4
        let balances = data.goals.contains(where: { ($0.state.isFailed || $0.isCancelled) && $0.failedAmount == nil }) ? RewardGoalAllocation.balances(in: data) : [:]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: data.scheduleTimeZoneID) ?? .current
        for index in data.goals.indices where data.goals[index].state.isFailed || data.goals[index].isCancelled {
            data.goals[index].state = data.goals[index].isCancelled ? .cancelled : .failed
            data.goals[index].endedByCancellation = nil
            if data.goals[index].failedAmount == nil { data.goals[index].failedAmount = Double(balances[data.goals[index].runID.uuidString] ?? 0) / 100 }
            if data.goals[index].failedAt == nil {
                let parts = (data.goals[index].deadlineDay ?? data.goals[index].startDay).split(separator: "-").compactMap { Int($0) }
                data.goals[index].failedAt = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
            }
        }
        try RewardGoalCancellation.migrate(&data, calendar: calendar)
        let goalsByRun = data.observations.contains(where: { $0.allocationSnapshot == nil })
            ? Dictionary(uniqueKeysWithValues: data.goals.enumerated().map { ($0.element.runID.uuidString, ($0.offset, $0.element)) }) : [:]
        for index in data.observations.indices where data.observations[index].allocationSnapshot == nil {
            let entry = data.observations[index]
            data.observations[index].baseline = RewardGoalAllocationBaseline(observedCents: entry.observedCents, allocations: entry.allocations, availableCents: entry.availableCents, consumedCents: entry.consumedCents)
            let total = entry.allocations.values.reduce(0.0) { $0 + abs(Double($1)) }
            let known = entry.allocations.keys.compactMap { goalsByRun[$0] }.filter { $0.1.state == .active }.sorted { $0.0 < $1.0 }
            let shares = known.compactMap { _, goal -> RewardGoalAllocationShare? in
                guard let amount = entry.allocations[goal.runID.uuidString], amount != 0, total > 0 else { return nil }
                return RewardGoalAllocationShare(runID: goal.runID, currencyCode: entry.currencyCode, startDay: entry.day, deadlineDay: nil,
                                                 weight: min(100, max(Double.leastNormalMagnitude, abs(Double(amount)) / total * 100)))
            }
            data.observations[index].allocationSnapshot = shares.isEmpty ? snapshot(data) : .init(mode: .weighted, shares: shares)
        }
        if (data.allocationPlans ?? []).isEmpty, !data.goals.isEmpty {
            let first = (data.goals.map(\.startDay) + data.observations.map(\.day)).min()!
            data.allocationPlans = [.init(effectiveDay: first, snapshot: snapshot(data))]
        }
        try RewardGoalAnonymization.sanitizeLegacy(&data)
    }

    static func recordStructure(previous: RewardGoalsData, next: inout RewardGoalsData, day: String) {
        guard snapshot(previous).shares != snapshot(next).shares else { return }
        var plans = next.allocationPlans ?? []
        let base = snapshot(on: day, in: previous)
        func synchronized(_ original: RewardGoalAllocationSnapshot) -> RewardGoalAllocationSnapshot {
            var value = snapshot(next)
            value.mode = original.mode
            for index in value.shares.indices {
                let currency = value.shares[index].currencyCode
                let previousTotal = previous.goals.filter { $0.state == .active && $0.currencyCode == currency }.reduce(0) { $0 + $1.weight }
                let previousScale = previousTotal > 0 ? previousTotal / 100 : 1
                if let previous = original.shares.first(where: { $0.runID == value.shares[index].runID }) { value.shares[index].weight = previous.weight * previousScale }
                else if let goal = next.goals.first(where: { $0.runID == value.shares[index].runID }) { value.shares[index].weight = goal.weight }
            }
            for currency in Set(value.shares.map(\.currencyCode)) {
                let indices = value.shares.indices.filter { value.shares[$0].currencyCode == currency }
                let weights = RewardGoalAllocationPercentages.normalized(indices.map { value.shares[$0].weight })
                for (position, index) in indices.enumerated() { value.shares[index].weight = weights[position] }
            }
            return value
        }
        for index in plans.indices where plans[index].effectiveDay >= day { plans[index].snapshot = synchronized(plans[index].snapshot) }
        if let index = plans.firstIndex(where: { $0.effectiveDay == day }) { plans[index].snapshot = synchronized(base) }
        else { plans.append(.init(effectiveDay: day, snapshot: synchronized(base))) }
        next.allocationPlans = plans.sorted { $0.effectiveDay < $1.effectiveDay }
        let effective = snapshot(on: day, in: next)
        for index in next.observations.indices where next.observations[index].day == day { next.observations[index].allocationSnapshot = effective }
    }
}
