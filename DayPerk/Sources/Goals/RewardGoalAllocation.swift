import Foundation

enum RewardGoalAllocation {
    static func balances(in data: RewardGoalsData) -> [String: Int64] {
        var values: [String: Int64] = [:]
        for observation in data.observations {
            for (run, amount) in observation.allocations { values[run, default: 0] += amount }
        }
        for transfer in data.manualTransfers ?? [] {
            values[transfer.sourceRunID.uuidString, default: 0] -= transfer.cents
            values[transfer.targetRunID.uuidString, default: 0] += transfer.cents
        }
        for adjustment in data.anonymousAdjustments ?? [] { values[adjustment.runID.uuidString, default: 0] += adjustment.cents }
        return values
    }
    static func cents(_ amount: Double) -> Int64? {
        guard amount.isFinite, abs(amount) <= 1e12 else { return nil }
        return Int64((amount * 100).rounded())
    }

    static func amount(_ goal: RewardGoal, in data: RewardGoalsData, through day: String? = nil) -> Int64 {
        let settled = data.observations.filter { day == nil || $0.day <= day! }.reduce(0) { $0 + ($1.allocations[goal.runID.uuidString] ?? 0) }
        let manual = (data.manualTransfers ?? []).filter { day == nil || $0.day <= day! }.reduce(settled) {
            $0 + ($1.targetRunID == goal.runID ? $1.cents : 0) - ($1.sourceRunID == goal.runID ? $1.cents : 0)
        }
        return (data.anonymousAdjustments ?? []).filter { $0.runID == goal.runID && (day == nil || $0.day <= day!) }.reduce(manual) { $0 + $1.cents }
    }

    static func transfer(_ source: RewardGoal, to target: RewardGoal, in data: inout RewardGoalsData, on day: String, balance: Int64? = nil) throws {
        let balance = balance ?? amount(source, in: data)
        guard balance != 0, abs(Double(balance)) <= 1e14 else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
        let current = amount(target, in: data)
        let reducesLegacyExcess = balance < 0 && current > (cents(target.targetAmount) ?? Int64.max)
            && current + balance < current && abs(Double(current + balance)) <= 1e14
        guard accepts(balance, into: target, current: current) || reducesLegacyExcess else {
            throw DayPerkInputError(message: L10n.text("goals.error.capacity"))
        }
        if data.manualTransfers == nil { data.manualTransfers = [] }
        data.manualTransfers?.append(.init(day: day, currencyCode: source.currencyCode, sourceRunID: source.runID, targetRunID: target.runID, cents: balance))
        if source.isCancelled, let index = data.goals.firstIndex(where: { $0.id == source.id }), amount(source, in: data) == 0 {
            data.goals[index].cancellationDisposition = .transfer
            data.goals[index].cancellationExpiresAt = nil
        }
    }

    static func accepts(_ incoming: Int64, into target: RewardGoal, current: Int64) -> Bool {
        guard let capacity = cents(target.targetAmount), capacity > 0 else { return false }
        let (total, overflow) = current.addingReportingOverflow(incoming)
        return !overflow && total <= capacity && abs(Double(total)) <= 1e14
    }

    static func apply(_ samples: [RewardGoalSample], to data: inout RewardGoalsData) {
        for sample in samples.sorted(by: { ($0.day, $0.currencyCode) < ($1.day, $1.currencyCode) }) {
            guard RewardGoal.isDay(sample.day), let observed = cents(sample.amount) else { continue }
            let index: Int
            if let found = data.observations.firstIndex(where: { $0.key == sample.key }) { index = found }
            else {
                guard data.observations.count < 50000 else { continue }
                data.observations.append(RewardGoalObservation(day: sample.day, currencyCode: sample.currencyCode,
                    allocationSnapshot: RewardGoalAllocationPolicy.snapshot(on: sample.day, in: data)))
                index = data.observations.count - 1
            }
            let change = observed - data.observations[index].observedCents
            guard change != 0 else { continue }
            let reserved = max(0, data.observations[index].availableCents)
            data.observations[index].observedCents = observed
            let snapshot = data.observations[index].allocationSnapshot ?? RewardGoalAllocationPolicy.snapshot(on: sample.day, in: data)
            let eligible = RewardGoalAllocationPolicy.eligible(snapshot, day: sample.day, currency: sample.currencyCode, in: data)
            if change < 0 { withdraw(-change, at: index, eligible: eligible, mode: snapshot.mode, data: &data) }
            else { data.observations[index].availableCents += change - reserved }
            if change > 0, data.observations[index].availableCents > 0 {
                repayUnassignedDebt(at: index, eligible: eligible, currency: sample.currencyCode, data: &data)
                distribute(at: index, eligible: eligible, mode: snapshot.mode, integerPercentages: snapshot.usesIntegerPercentages, data: &data)
            }
            if change > 0 { data.observations[index].availableCents += reserved }
        }
    }

    static func reallocate(on day: String, snapshot: RewardGoalAllocationSnapshot, in data: inout RewardGoalsData) throws {
        let active = Set(data.goals.filter { $0.state == .active }.map { $0.runID.uuidString })
        for index in data.observations.indices where data.observations[index].day == day {
            let entry = data.observations[index]
            let baseline = entry.baseline
            let oldAvailable = baseline?.availableCents ?? 0
            let protectedAvailable = oldAvailable < 0 ? min(0, max(oldAvailable, entry.availableCents)) : oldAvailable
            var budget = try difference(entry.availableCents, protectedAvailable)
            var kept = entry.allocations
            for run in active {
                let mutable = try difference(kept[run] ?? 0, baseline?.allocations[run] ?? 0)
                budget = try adding(budget, mutable)
                kept[run] = baseline?.allocations[run]
            }
            guard budget != Int64.min else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
            data.observations[index].allocations = kept
            data.observations[index].availableCents = max(0, budget)
            data.observations[index].allocationSnapshot = snapshot
            let eligible = RewardGoalAllocationPolicy.eligible(snapshot, day: day, currency: entry.currencyCode, in: data)
            if budget < 0 { withdraw(-budget, at: index, eligible: eligible, mode: snapshot.mode, data: &data) }
            else { distribute(at: index, eligible: eligible, mode: snapshot.mode, integerPercentages: snapshot.usesIntegerPercentages, data: &data) }
            data.observations[index].availableCents = try adding(data.observations[index].availableCents, protectedAvailable)
        }
    }

    private static func difference(_ left: Int64, _ right: Int64) throws -> Int64 {
        let (value, overflow) = left.subtractingReportingOverflow(right)
        guard !overflow else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
        return value
    }

    private static func adding(_ left: Int64, _ right: Int64) throws -> Int64 {
        let (value, overflow) = left.addingReportingOverflow(right)
        guard !overflow else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
        return value
    }

    private static func repayUnassignedDebt(at index: Int, eligible: [RewardGoal], currency: String, data: inout RewardGoalsData) {
        guard let start = eligible.map(\.startDay).min() else { return }
        let activeRuns = Set(data.goals.map { $0.runID.uuidString })
        for other in data.observations.indices where other != index && data.observations[other].currencyCode == currency && data.observations[other].availableCents < 0
            && (data.observations[other].day >= start || data.observations[other].consumedCents != nil || data.observations[other].allocations.values.contains(where: { $0 != 0 })
                || data.observations[other].allocations.keys.contains(where: { !activeRuns.contains($0) })) {
            let payment = min(data.observations[index].availableCents, -data.observations[other].availableCents)
            data.observations[other].availableCents += payment
            data.observations[index].availableCents -= payment
            if data.observations[index].availableCents == 0 { break }
        }
    }

    private static func distribute(at index: Int, eligible: [RewardGoal], mode: RewardGoalAllocationMode, integerPercentages: Bool, data: inout RewardGoalsData) {
        var remaining = data.observations[index].availableCents
        var candidates = eligible.filter { amount($0, in: data) < (cents($0.targetAmount) ?? 0) }
        while remaining > 0 && !candidates.isEmpty {
            if integerPercentages {
                let normalized = RewardGoalAllocationPercentages.weights(for: candidates)
                for index in candidates.indices { candidates[index].weight = normalized[candidates[index].id]! }
            }
            let weights = mode == .priority ? 1 : candidates.reduce(0) { $0 + $1.weight }
            let budget = remaining
            var given: Int64 = 0
            var apportioned: Int64 = 0
            for (position, goal) in candidates.enumerated() {
                let capacity = (cents(goal.targetAmount) ?? 0) - amount(goal, in: data)
                let portion = mode == .priority ? remaining
                    : position == candidates.count - 1 ? budget - apportioned : Int64((Double(budget) * goal.weight / weights).rounded(.down))
                apportioned += portion
                let grant = max(0, min(capacity, min(remaining, portion)))
                data.observations[index].allocations[goal.runID.uuidString, default: 0] += grant
                given += grant; remaining -= grant
                if remaining == 0 { break }
            }
            if given == 0 { break }
            candidates = candidates.filter { amount($0, in: data) < (cents($0.targetAmount) ?? 0) }
        }
        data.observations[index].availableCents = remaining
    }

    private static func withdraw(_ requested: Int64, at index: Int, eligible: [RewardGoal], mode: RewardGoalAllocationMode, data: inout RewardGoalsData) {
        var loss = requested
        let unused = min(loss, max(0, data.observations[index].availableCents))
        data.observations[index].availableCents -= unused
        loss -= unused
        if mode == .priority {
            for goal in eligible.reversed() {
                let removed = min(loss, max(0, amount(goal, in: data)))
                data.observations[index].allocations[goal.runID.uuidString, default: 0] -= removed
                loss -= removed
                if loss == 0 { break }
            }
        }
        if loss > 0, !eligible.isEmpty {
            let weights = mode == .priority ? 1 : eligible.reduce(0) { $0 + $1.weight }
            let total = loss
            for (position, goal) in eligible.enumerated() {
                let portion = mode == .priority ? loss
                    : position == eligible.count - 1 ? loss : min(loss, Int64((Double(total) * goal.weight / weights).rounded(.down)))
                data.observations[index].allocations[goal.runID.uuidString, default: 0] -= portion
                loss -= portion
                if loss == 0 { break }
            }
        }
        data.observations[index].availableCents -= loss
    }
}

enum RewardGoalCancellation {
    static func deadline(for goal: RewardGoal, calendar: Calendar) -> Date? {
        if let deadline = goal.cancellationExpiresAt { return deadline }
        guard goal.isCancelled, goal.cancellationDisposition == nil, let ended = goal.failedAt else { return nil }
        return calendar.date(byAdding: .month, value: 1, to: ended)
    }

    static func overlaps(_ source: RewardGoal, _ target: RewardGoal) -> Bool {
        source.startDay <= (target.deadlineDay ?? "9999-12-31") && target.startDay <= (source.deadlineDay ?? "9999-12-31")
    }

    static func canTransfer(_ source: RewardGoal, to target: RewardGoal, at now: Date, calendar: Calendar) -> Bool {
        guard source.isCancelled else { return true }
        guard source.cancellationDisposition != .forfeit, source.cancellationDisposition != .transfer,
              let deadline = deadline(for: source, calendar: calendar), now < deadline else { return false }
        return overlaps(source, target)
    }

    static func migrate(_ data: inout RewardGoalsData, calendar: Calendar) throws {
        for index in data.goals.indices where data.goals[index].isCancelled && data.goals[index].cancellationDisposition == nil {
            guard let ended = data.goals[index].failedAt, let deadline = calendar.date(byAdding: .month, value: 1, to: ended) else {
                throw DayPerkInputError(message: L10n.text("goals.error.invalid"))
            }
            data.goals[index].cancellationDisposition = .oneMonth
            data.goals[index].cancellationExpiresAt = deadline
            data.goals[index].cancellationTimeZoneID = calendar.timeZone.identifier
        }
    }

    static func forfeit(_ goal: RewardGoal, in data: inout RewardGoalsData, on day: String) throws {
        let balance = RewardGoalAllocation.amount(goal, in: data)
        guard balance != 0 else { return }
        let previous = data.anonymousConsumedCents?[goal.currencyCode] ?? 0
        let (consumed, overflow) = previous.addingReportingOverflow(balance)
        guard !overflow else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
        if data.anonymousAdjustments == nil { data.anonymousAdjustments = [] }
        data.anonymousAdjustments?.append(.init(day: day, currencyCode: goal.currencyCode, runID: goal.runID, cents: -balance))
        if data.anonymousConsumedCents == nil { data.anonymousConsumedCents = [:] }
        data.anonymousConsumedCents?[goal.currencyCode] = consumed
        if consumed == 0 { data.anonymousConsumedCents?.removeValue(forKey: goal.currencyCode) }
        if data.anonymousConsumedCents?.isEmpty == true { data.anonymousConsumedCents = nil }
    }

    static func expire(_ data: inout RewardGoalsData, at now: Date, calendar: Calendar) throws {
        guard now.timeIntervalSince1970.isFinite else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
        let day = WorkPlan.dayKey(now, calendar: calendar)
        for goal in data.goals where goal.isCancelled && deadline(for: goal, calendar: calendar).map({ now >= $0 }) == true {
            try forfeit(goal, in: &data, on: day)
        }
    }
}
