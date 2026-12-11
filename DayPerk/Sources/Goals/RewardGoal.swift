import Foundation

enum RewardGoalCheckMode: String, Codable, CaseIterable, Identifiable {
    case continuous, daily, clockOut, weekly, monthly, deadline
    static var allCases: [Self] { [.daily, .weekly, .monthly] }
    var id: Self { self }
    var scheduledMode: Self { Self.allCases.contains(self) ? self : .daily }
    var title: String { L10n.text("goals.check." + rawValue) }
}

enum RewardGoalState: String, Codable {
    case active, awaitingDecision, failed, cancelled, completed
    var isFailed: Bool { self == .failed || self == .awaitingDecision }
    var isClosed: Bool { self != .active }
    var title: String { L10n.text("goals.state." + (isFailed ? "failed" : rawValue)) }
}

enum RewardGoalAllocationMode: String, Codable, CaseIterable, Identifiable {
    case weighted, priority
    var id: Self { self }
    var title: String { L10n.text("goals.allocation." + rawValue) }
}

enum RewardGoalAllocationTiming { case today, tomorrow }

enum RewardGoalCancellationDisposition: String, Codable, CaseIterable, Identifiable {
    case forfeit, transfer, sevenDays, oneMonth
    var id: Self { self }
    var title: String { L10n.text("goals.cancel_balance." + rawValue) }
}

struct RewardGoalAllocationShare: Codable, Equatable {
    var runID: UUID
    var currencyCode: String
    var startDay: String
    var deadlineDay: String?
    var weight: Double
}

struct RewardGoalAllocationSnapshot: Codable, Equatable {
    var mode: RewardGoalAllocationMode
    var shares: [RewardGoalAllocationShare]
    var usesIntegerPercentages: Bool { shares.allSatisfy { $0.weight.rounded() == $0.weight } }
}

struct RewardGoalAllocationPlan: Codable, Equatable {
    var effectiveDay: String
    var snapshot: RewardGoalAllocationSnapshot
}

struct RewardGoalTransfer: Codable, Equatable, Identifiable {
    var id = UUID()
    var day: String
    var currencyCode: String
    var sourceRunID: UUID
    var targetRunID: UUID
    var cents: Int64
}

struct RewardGoalAnonymousAdjustment: Codable, Equatable {
    var day: String
    var currencyCode: String
    var runID: UUID
    var cents: Int64
}

struct RewardGoalAllocationBaseline: Codable, Equatable {
    var observedCents: Int64
    var allocations: [String: Int64]
    var availableCents: Int64
    var consumedCents: Int64? = nil
}

struct RewardGoal: Codable, Equatable, Identifiable {
    private static let dayValidityCache: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 2048
        return cache
    }()
    var id: UUID = UUID()
    var name: String
    var reward: String
    var targetAmount: Double
    var currencyCode: String
    var startDay: String
    var deadlineDay: String? = nil
    var checkMode: RewardGoalCheckMode = .daily
    var allowsNegative = false
    var systemNotification = false
    var weight: Double = 1
    var state: RewardGoalState = .active
    var completedAt: Date? = nil
    var completedAmount: Double? = nil
    var runID: UUID = UUID()
    var lastCheckPeriod: String? = nil
    var failedAt: Date? = nil
    var failedAmount: Double? = nil
    var originGoalID: UUID? = nil
    var continuedByGoalID: UUID? = nil
    var endedByCancellation: Bool? = nil
    var cancellationDisposition: RewardGoalCancellationDisposition? = nil
    var cancellationExpiresAt: Date? = nil
    var cancellationTimeZoneID: String? = nil
    var isCancelled: Bool { state == .cancelled || (state.isFailed && endedByCancellation == true) }

    func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 100,
              reward.count <= 500, targetAmount.isFinite, targetAmount >= 0.01, targetAmount <= 1e9,
              weight.isFinite, weight > 0, weight <= 100,
              currencyCode.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil,
              Self.isDay(startDay), deadlineDay.map({ Self.isDay($0) && $0 >= startDay }) ?? true,
              checkMode != .deadline || deadlineDay != nil,
              completedAmount.map({ $0.isFinite && abs($0) <= 1e12 }) ?? true,
              completedAt.map({ $0.timeIntervalSince1970.isFinite }) ?? true,
              failedAt.map({ $0.timeIntervalSince1970.isFinite }) ?? true,
              failedAmount.map({ $0.isFinite && abs($0) <= 1e12 }) ?? true,
              (state != .failed && state != .cancelled) || (failedAt != nil && failedAmount != nil),
              (state.isFailed || state == .cancelled) || (failedAt == nil && failedAmount == nil && continuedByGoalID == nil && endedByCancellation == nil),
              originGoalID != id, continuedByGoalID != id,
              lastCheckPeriod.map(Self.isDay) ?? true,
              state == .completed ? (completedAt != nil && completedAmount != nil) : (completedAt == nil && completedAmount == nil) else {
            throw DayPerkInputError(message: L10n.text("goals.error.invalid"))
        }
        guard isCancelled || (cancellationDisposition == nil && cancellationExpiresAt == nil && cancellationTimeZoneID == nil),
              cancellationExpiresAt.map({ $0.timeIntervalSince1970.isFinite }) ?? true,
              cancellationTimeZoneID.map({ TimeZone(identifier: $0) != nil }) ?? true else {
            throw DayPerkInputError(message: L10n.text("goals.error.invalid"))
        }
        if let disposition = cancellationDisposition {
            switch disposition {
            case .forfeit, .transfer:
                guard cancellationExpiresAt == nil else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
            case .sevenDays, .oneMonth:
                guard let failedAt, let cancellationExpiresAt else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
                let interval = cancellationExpiresAt.timeIntervalSince(failedAt)
                let bounds = disposition == .sevenDays ? (6.0 * 86400 ... 8.0 * 86400) : (27.0 * 86400 ... 32.0 * 86400)
                guard bounds.contains(interval) else { throw DayPerkInputError(message: L10n.text("goals.error.invalid")) }
            }
        } else if cancellationExpiresAt != nil || cancellationTimeZoneID != nil {
            throw DayPerkInputError(message: L10n.text("goals.error.invalid"))
        }
    }

    static func isDay(_ value: String) -> Bool {
        guard value.utf8.count == 10 else { return false }
        let key = value as NSString
        if let cached = dayValidityCache.object(forKey: key) { return cached.boolValue }
        let valid = value.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil && ChinaHolidayCalendar.date(value) != nil
        dayValidityCache.setObject(NSNumber(value: valid), forKey: key)
        return valid
    }
}

struct RewardGoalProgress: Equatable {
    var rawAmount: Double
    var amount: Double
    var targetAmount: Double
    var currencyCode: String
    var isComplete: Bool
    var fraction: Double { targetAmount > 0 ? min(1, amount / targetAmount) : 0 }
}

struct RewardGoalSample: Equatable {
    var day: String
    var currencyCode: String
    var amount: Double
    var settledAt: Date? = nil
    var key: String { currencyCode + ":" + day }
}

struct RewardGoalCompletion: Identifiable, Equatable {
    var id: UUID
    var goalID: UUID
    var name: String
    var reward: String
    var amount: Double
    var currencyCode: String
}

struct RewardGoalObservation: Codable, Equatable {
    var day: String
    var currencyCode: String
    var observedCents: Int64 = 0
    var allocations: [String: Int64] = [:]
    var availableCents: Int64 = 0
    var allocationSnapshot: RewardGoalAllocationSnapshot? = nil
    var baseline: RewardGoalAllocationBaseline? = nil
    var consumedCents: Int64? = nil
    var key: String { currencyCode + ":" + day }
}

struct RewardGoalsData: Codable, Equatable {
    var version = 4
    var goals: [RewardGoal] = []
    var allocationMode: RewardGoalAllocationMode = .weighted
    var observations: [RewardGoalObservation] = []
    var deliveredRunIDs: Set<UUID> = []
    var showsInPanel = false
    var scheduleTimeZoneID = TimeZone.current.identifier
    var allocationPlans: [RewardGoalAllocationPlan]? = nil
    var manualTransfers: [RewardGoalTransfer]? = nil
    var anonymousAdjustments: [RewardGoalAnonymousAdjustment]? = nil
    var anonymousConsumedCents: [String: Int64]? = nil

    func validate() throws {
        guard (1 ... 4).contains(version), goals.count <= 10000, goals.filter({ $0.state == .active }).count <= 100, observations.count <= 50000,
              Set(goals.map(\.id)).count == goals.count,
              Set(goals.map(\.runID)).count == goals.count,
              Set(observations.map(\.key)).count == observations.count,
              deliveredRunIDs.count <= 50000, TimeZone(identifier: scheduleTimeZoneID) != nil else { throw invalid() }
        guard (allocationPlans?.count ?? 0) <= 50000, (manualTransfers?.count ?? 0) <= 50000, (anonymousAdjustments?.count ?? 0) <= 100000,
              Set((allocationPlans ?? []).map(\.effectiveDay)).count == (allocationPlans?.count ?? 0),
              Set((manualTransfers ?? []).map(\.id)).count == (manualTransfers?.count ?? 0) else { throw invalid() }
        if version == 1 {
            guard (allocationPlans ?? []).isEmpty, (manualTransfers ?? []).isEmpty,
                  observations.allSatisfy({ $0.allocationSnapshot == nil && $0.baseline == nil }) else { throw invalid() }
        }
        if version <= 2 {
            guard goals.allSatisfy({ $0.state != .failed && $0.state != .cancelled && $0.failedAt == nil && $0.failedAmount == nil && $0.originGoalID == nil && $0.continuedByGoalID == nil && $0.endedByCancellation == nil }) else { throw invalid() }
        }
        if version <= 3 {
            guard goals.allSatisfy({ $0.state != .cancelled }), (anonymousAdjustments ?? []).isEmpty, (anonymousConsumedCents ?? [:]).isEmpty,
                  goals.allSatisfy({ $0.cancellationDisposition == nil && $0.cancellationExpiresAt == nil && $0.cancellationTimeZoneID == nil }),
                  observations.allSatisfy({ $0.consumedCents == nil && $0.baseline?.consumedCents == nil }) else { throw invalid() }
        }
        for goal in goals { try goal.validate() }
        for goal in goals where goal.cancellationDisposition == .sevenDays || goal.cancellationDisposition == .oneMonth {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: goal.cancellationTimeZoneID ?? scheduleTimeZoneID)!
            guard let ended = goal.failedAt, let deadline = goal.cancellationExpiresAt,
                  let expected = calendar.date(byAdding: goal.cancellationDisposition == .sevenDays ? .day : .month,
                    value: goal.cancellationDisposition == .sevenDays ? 7 : 1, to: ended),
                  abs(deadline.timeIntervalSince(expected)) < 0.001 else { throw invalid() }
        }
        let goalsByID = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, $0) })
        let liveRuns = Set(goals.map(\.runID))
        let liveRunStrings = Set(liveRuns.map(\.uuidString))
        if version == 4 {
            guard deliveredRunIDs.isSubset(of: liveRuns), goals.allSatisfy({ ($0.originGoalID.map { goalsByID[$0] != nil } ?? true)
                && ($0.continuedByGoalID.map { goalsByID[$0] != nil } ?? true) }) else { throw invalid() }
        }
        for goal in goals {
            if let origin = goal.originGoalID.flatMap({ goalsByID[$0] }) {
                guard origin.state != .active, origin.currencyCode == goal.currencyCode else { throw invalid() }
            }
            if let continuation = goal.continuedByGoalID.flatMap({ goalsByID[$0] }) {
                guard goal.state.isFailed, continuation.originGoalID == goal.id, continuation.currencyCode == goal.currencyCode else { throw invalid() }
            }
        }
        var observed: [String: Int64] = [:]
        var assigned: [String: Int64] = [:]
        var runs: [String: Int64] = [:]
        var baselineObserved: [String: Int64] = [:]
        var baselineAssigned: [String: Int64] = [:]
        var baselineRuns: [String: Int64] = [:]
        var runExposure: [String: Int64] = [:]
        var baselineExposure: [String: Int64] = [:]
        func recordExposure(_ amount: Int64, run: String, in values: inout [String: Int64]) throws {
            guard amount != Int64.min else { throw invalid() }
            let (value, overflow) = values[run, default: 0].addingReportingOverflow(abs(amount))
            guard !overflow, value <= 100_000_000_000_000 else { throw invalid() }
            values[run] = value
        }
        let currencies = Dictionary(uniqueKeysWithValues: goals.map { ($0.runID.uuidString, $0.currencyCode) })
        for entry in observations {
            guard RewardGoal.isDay(entry.day), entry.currencyCode.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil,
                  entry.observedCents >= -100_000_000_000_000, entry.observedCents <= 100_000_000_000_000,
                  abs(Double(entry.availableCents)) <= 1e14,
                  entry.allocations.count <= 1000, entry.allocations.keys.allSatisfy({ UUID(uuidString: $0) != nil }),
                  entry.allocations.values.allSatisfy({ abs(Double($0)) <= 1e14 }) else { throw invalid() }
            if version == 4 {
                guard Set(entry.allocations.keys).isSubset(of: liveRunStrings),
                      entry.allocationSnapshot?.shares.allSatisfy({ liveRuns.contains($0.runID) }) ?? true,
                      Set(entry.baseline?.allocations.keys.map { $0 } ?? []).isSubset(of: liveRunStrings) else { throw invalid() }
            }
            if let snapshot = entry.allocationSnapshot { try validate(snapshot) }
            if let baseline = entry.baseline {
                guard baseline.allocations.count <= 1000, baseline.allocations.keys.allSatisfy({ UUID(uuidString: $0) != nil }),
                      abs(Double(baseline.observedCents)) <= 1e14, abs(Double(baseline.availableCents)) <= 1e14,
                      baseline.allocations.values.allSatisfy({ abs(Double($0)) <= 1e14 }) else { throw invalid() }
                for (run, amount) in baseline.allocations {
                    try recordExposure(amount, run: run, in: &baselineExposure)
                    let (value, overflow) = baselineRuns[run, default: 0].addingReportingOverflow(amount)
                    guard !overflow else { throw invalid() }
                    baselineRuns[run] = value
                }
                for amount in Array(baseline.allocations.values) + [baseline.availableCents, baseline.consumedCents ?? 0] {
                    let (value, overflow) = baselineAssigned[entry.currencyCode, default: 0].addingReportingOverflow(amount)
                    guard !overflow else { throw invalid() }
                    baselineAssigned[entry.currencyCode] = value
                }
                let (value, overflow) = baselineObserved[entry.currencyCode, default: 0].addingReportingOverflow(baseline.observedCents)
                guard !overflow else { throw invalid() }
                baselineObserved[entry.currencyCode] = value
            }
            for (run, amount) in entry.allocations {
                try recordExposure(amount, run: run, in: &runExposure)
                guard currencies[run] == nil || currencies[run] == entry.currencyCode else { throw invalid() }
                let (value, overflow) = runs[run, default: 0].addingReportingOverflow(amount)
                guard !overflow else { throw invalid() }
                runs[run] = value
            }
            for amount in Array(entry.allocations.values) + [entry.availableCents, entry.consumedCents ?? 0] {
                let (value, overflow) = assigned[entry.currencyCode, default: 0].addingReportingOverflow(amount)
                guard !overflow else { throw invalid() }
                assigned[entry.currencyCode] = value
            }
            let (value, overflow) = observed[entry.currencyCode, default: 0].addingReportingOverflow(entry.observedCents)
            guard !overflow else { throw invalid() }
            observed[entry.currencyCode] = value
        }
        guard baselineObserved == baselineAssigned else { throw invalid() }
        for plan in allocationPlans ?? [] {
            guard RewardGoal.isDay(plan.effectiveDay) else { throw invalid() }
            try validate(plan.snapshot)
            if version == 4 { guard plan.snapshot.shares.allSatisfy({ liveRuns.contains($0.runID) }) else { throw invalid() } }
        }
        for transfer in manualTransfers ?? [] {
            guard RewardGoal.isDay(transfer.day), transfer.sourceRunID != transfer.targetRunID, transfer.cents != 0,
                  abs(Double(transfer.cents)) <= 1e14,
                  transfer.currencyCode.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil else { throw invalid() }
            if version == 4 { guard liveRuns.contains(transfer.sourceRunID), liveRuns.contains(transfer.targetRunID) else { throw invalid() } }
            for (run, amount) in [(transfer.sourceRunID.uuidString, -transfer.cents), (transfer.targetRunID.uuidString, transfer.cents)] {
                try recordExposure(amount, run: run, in: &runExposure)
                guard currencies[run] == nil || currencies[run] == transfer.currencyCode else { throw invalid() }
                let (value, overflow) = runs[run, default: 0].addingReportingOverflow(amount)
                guard !overflow else { throw invalid() }
                runs[run] = value
            }
        }
        var anonymousTotals: [String: Int64] = [:]
        for adjustment in anonymousAdjustments ?? [] {
            guard RewardGoal.isDay(adjustment.day), adjustment.cents != 0, abs(Double(adjustment.cents)) <= 1e14,
                  liveRuns.contains(adjustment.runID), currencies[adjustment.runID.uuidString] == adjustment.currencyCode else { throw invalid() }
            try recordExposure(adjustment.cents, run: adjustment.runID.uuidString, in: &runExposure)
            let (assignedValue, assignedOverflow) = assigned[adjustment.currencyCode, default: 0].addingReportingOverflow(adjustment.cents)
            let (runValue, runOverflow) = runs[adjustment.runID.uuidString, default: 0].addingReportingOverflow(adjustment.cents)
            guard !assignedOverflow, !runOverflow else { throw invalid() }
            assigned[adjustment.currencyCode] = assignedValue
            runs[adjustment.runID.uuidString] = runValue
            let (total, overflow) = anonymousTotals[adjustment.currencyCode, default: 0].addingReportingOverflow(adjustment.cents)
            guard !overflow else { throw invalid() }
            anonymousTotals[adjustment.currencyCode] = total
        }
        for (currency, amount) in anonymousConsumedCents ?? [:] {
            guard currency.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil else { throw invalid() }
            let (assignedValue, assignedOverflow) = assigned[currency, default: 0].addingReportingOverflow(amount)
            let (total, overflow) = anonymousTotals[currency, default: 0].addingReportingOverflow(amount)
            guard !assignedOverflow, !overflow else { throw invalid() }
            assigned[currency] = assignedValue
            anonymousTotals[currency] = total
        }
        guard anonymousTotals.values.allSatisfy({ $0 == 0 }), observed.filter({ $0.value != 0 }) == assigned.filter({ $0.value != 0 }) else { throw invalid() }
        guard runs.values.allSatisfy({ abs(Double($0)) <= 1e14 }), baselineRuns.values.allSatisfy({ abs(Double($0)) <= 1e14 }) else { throw invalid() }
        for goal in goals where goal.state == .completed {
            guard goal.completedAmount.flatMap(RewardGoalAllocation.cents) == (runs[goal.runID.uuidString] ?? 0) else { throw invalid() }
        }
        for goal in goals where goal.isCancelled && (goal.cancellationDisposition == .forfeit || goal.cancellationDisposition == .transfer) {
            guard (runs[goal.runID.uuidString] ?? 0) == 0 else { throw invalid() }
        }
    }

    private func validate(_ snapshot: RewardGoalAllocationSnapshot) throws {
        guard snapshot.shares.count <= 100, Set(snapshot.shares.map(\.runID)).count == snapshot.shares.count else { throw invalid() }
        for share in snapshot.shares {
            guard share.weight.isFinite, share.weight > 0, share.weight <= 100,
                  RewardGoal.isDay(share.startDay), share.deadlineDay.map({ RewardGoal.isDay($0) && $0 >= share.startDay }) ?? true,
                  share.currencyCode.range(of: "^[A-Z]{3}$", options: .regularExpression) != nil else { throw invalid() }
        }
    }

    private func invalid() -> DayPerkInputError { DayPerkInputError(message: L10n.text("goals.error.invalid")) }
}

extension RewardGoal {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try values.decode(String.self, forKey: .name), reward: try values.decode(String.self, forKey: .reward), targetAmount: try values.decode(Double.self, forKey: .targetAmount), currencyCode: try values.decode(String.self, forKey: .currencyCode), startDay: try values.decode(String.self, forKey: .startDay))
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
        deadlineDay = try values.decodeIfPresent(String.self, forKey: .deadlineDay)
        checkMode = try values.decodeIfPresent(RewardGoalCheckMode.self, forKey: .checkMode) ?? checkMode
        allowsNegative = try values.decodeIfPresent(Bool.self, forKey: .allowsNegative) ?? allowsNegative
        systemNotification = try values.decodeIfPresent(Bool.self, forKey: .systemNotification) ?? systemNotification
        weight = try values.decodeIfPresent(Double.self, forKey: .weight) ?? weight
        state = try values.decodeIfPresent(RewardGoalState.self, forKey: .state) ?? state
        completedAt = try values.decodeIfPresent(Date.self, forKey: .completedAt)
        completedAmount = try values.decodeIfPresent(Double.self, forKey: .completedAmount)
        runID = try values.decodeIfPresent(UUID.self, forKey: .runID) ?? id
        lastCheckPeriod = try values.decodeIfPresent(String.self, forKey: .lastCheckPeriod)
        failedAt = try values.decodeIfPresent(Date.self, forKey: .failedAt)
        failedAmount = try values.decodeIfPresent(Double.self, forKey: .failedAmount)
        originGoalID = try values.decodeIfPresent(UUID.self, forKey: .originGoalID)
        continuedByGoalID = try values.decodeIfPresent(UUID.self, forKey: .continuedByGoalID)
        endedByCancellation = try values.decodeIfPresent(Bool.self, forKey: .endedByCancellation)
        cancellationDisposition = try values.decodeIfPresent(RewardGoalCancellationDisposition.self, forKey: .cancellationDisposition)
        cancellationExpiresAt = try values.decodeIfPresent(Date.self, forKey: .cancellationExpiresAt)
        cancellationTimeZoneID = try values.decodeIfPresent(String.self, forKey: .cancellationTimeZoneID)
    }
}

extension RewardGoalObservation {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(day: try values.decode(String.self, forKey: .day), currencyCode: try values.decode(String.self, forKey: .currencyCode))
        observedCents = try values.decodeIfPresent(Int64.self, forKey: .observedCents) ?? observedCents
        allocations = try values.decodeIfPresent([String: Int64].self, forKey: .allocations) ?? allocations
        availableCents = try values.decodeIfPresent(Int64.self, forKey: .availableCents) ?? availableCents
        allocationSnapshot = try values.decodeIfPresent(RewardGoalAllocationSnapshot.self, forKey: .allocationSnapshot)
        baseline = try values.decodeIfPresent(RewardGoalAllocationBaseline.self, forKey: .baseline)
        consumedCents = try values.decodeIfPresent(Int64.self, forKey: .consumedCents)
    }
}

extension RewardGoalsData {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
        goals = try values.decodeIfPresent([RewardGoal].self, forKey: .goals) ?? goals
        allocationMode = try values.decodeIfPresent(RewardGoalAllocationMode.self, forKey: .allocationMode) ?? allocationMode
        observations = try values.decodeIfPresent([RewardGoalObservation].self, forKey: .observations) ?? observations
        deliveredRunIDs = try values.decodeIfPresent(Set<UUID>.self, forKey: .deliveredRunIDs) ?? deliveredRunIDs
        showsInPanel = try values.decodeIfPresent(Bool.self, forKey: .showsInPanel) ?? showsInPanel
        scheduleTimeZoneID = try values.decodeIfPresent(String.self, forKey: .scheduleTimeZoneID) ?? scheduleTimeZoneID
        allocationPlans = try values.decodeIfPresent([RewardGoalAllocationPlan].self, forKey: .allocationPlans)
        manualTransfers = try values.decodeIfPresent([RewardGoalTransfer].self, forKey: .manualTransfers)
        anonymousAdjustments = try values.decodeIfPresent([RewardGoalAnonymousAdjustment].self, forKey: .anonymousAdjustments)
        anonymousConsumedCents = try values.decodeIfPresent([String: Int64].self, forKey: .anonymousConsumedCents)
    }
}

extension RewardGoalTransfer {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(day: try values.decode(String.self, forKey: .day), currencyCode: try values.decode(String.self, forKey: .currencyCode), sourceRunID: try values.decode(UUID.self, forKey: .sourceRunID), targetRunID: try values.decode(UUID.self, forKey: .targetRunID), cents: try values.decode(Int64.self, forKey: .cents))
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
    }
}
