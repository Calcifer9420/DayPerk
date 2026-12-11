import Combine
import Foundation

final class RewardGoalsController: ObservableObject {
    static let storageKey = "dayperkRewardGoalsV1"
    @Published private(set) var goals: [RewardGoal] = []
    @Published private(set) var progress: [UUID: RewardGoalProgress] = [:]
    @Published private(set) var allocationMode: RewardGoalAllocationMode = .weighted
    @Published private(set) var showsInPanel = false
    @Published private(set) var completionCelebration: Date?
    @Published private(set) var lastError: String?
    var configurationDidChange: (() -> Void)?
    var didComplete: ((RewardGoalCompletion) -> Void)?
    private(set) var data = RewardGoalsData()
    private let defaults: any UserDataPreferences
    private let notifications: any RewardGoalNotificationService
    private let clock: () -> Date
    private var readFailed = false
    private var latestBusinessDay: String?
    private var latestAllowsPresentation = true
    private var latestSamples: [RewardGoalSample] = []
    private var latestDayIsSettled = false
    private var latestCalendar: Calendar?
    private var balances: [String: Int64] = [:]

    init(defaults: any UserDataPreferences = UserDataStore.shared, notifications: any RewardGoalNotificationService = NativeRewardGoalNotifications(), now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.notifications = notifications
        clock = now
        if defaults.object(forKey: Self.storageKey) != nil {
            do {
                guard let bytes = defaults.data(forKey: Self.storageKey) else { throw CocoaError(.propertyListReadCorrupt) }
                var saved = try JSONDecoder().decode(RewardGoalsData.self, from: bytes)
                try saved.validate()
                for index in saved.goals.indices {
                    if saved.goals[index].checkMode != saved.goals[index].checkMode.scheduledMode {
                        saved.goals[index].checkMode = saved.goals[index].checkMode.scheduledMode
                        saved.goals[index].lastCheckPeriod = nil
                    }
                }
                try RewardGoalAllocationPolicy.migrate(&saved)
                try saved.validate()
                data = saved
            } catch {
                readFailed = true
                lastError = L10n.text("goals.error.invalid")
            }
        }
        if !readFailed {
            do { try expireCancelledBalances(at: now()) }
            catch { lastError = L10n.text("goals.error.save") }
        }
        publish()
    }

    func save(_ goal: RewardGoal, importingFrom sourceIDs: [UUID] = []) throws {
        try expireCancelledBalances()
        var next = data
        var value = goal
        value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
        value.reward = value.reward.trimmingCharacters(in: .whitespacesAndNewlines)
        value.checkMode = value.checkMode.scheduledMode
        if let index = next.goals.firstIndex(where: { $0.id == goal.id }) {
            let previous = next.goals[index]
            if previous.state != .active {
                guard sourceIDs.isEmpty else { throw input("completed_edit") }
                var renamed = previous
                renamed.name = value.name
                renamed.reward = value.reward
                var immutable = value
                immutable.name = previous.name
                immutable.reward = previous.reward
                guard immutable == previous else { throw input("completed_edit") }
                next.goals[index] = renamed
                try commit(next)
                configurationDidChange?()
                return
            }
            guard (previous.currencyCode == value.currencyCode && previous.startDay == value.startDay)
                    || RewardGoalAllocation.amount(previous, in: next) == 0 else { throw input("invalid") }
            value.runID = previous.runID
            value.state = previous.state
            value.completedAt = nil
            value.completedAmount = nil
            value.failedAt = nil
            value.failedAmount = nil
            value.endedByCancellation = nil
            value.cancellationDisposition = nil
            value.cancellationExpiresAt = nil
            value.cancellationTimeZoneID = nil
            value.lastCheckPeriod = previous.checkMode == value.checkMode ? previous.lastCheckPeriod : nil
            next.goals[index] = value
        } else {
            value.state = .active
            value.completedAt = nil
            value.completedAmount = nil
            value.failedAt = nil
            value.failedAmount = nil
            value.endedByCancellation = nil
            value.cancellationDisposition = nil
            value.cancellationExpiresAt = nil
            value.cancellationTimeZoneID = nil
            value.continuedByGoalID = nil
            value.lastCheckPeriod = nil
            next.goals.append(value)
        }
        try next.validate()
        let unchangedLegacyExcess = sourceIDs.isEmpty && data.goals.contains {
            var renamed = $0
            renamed.name = value.name
            renamed.reward = value.reward
            return $0.id == value.id && $0.state == .active && renamed == value
                && (balances[$0.runID.uuidString] ?? 0) > (RewardGoalAllocation.cents($0.targetAmount) ?? Int64.max)
        }
        guard unchangedLegacyExcess || canImport(sourceIDs, into: value) else { throw input("capacity") }
        let today = eventDay(in: next)
        if !sourceIDs.isEmpty {
            guard Set(sourceIDs).count == sourceIDs.count,
                  let targetIndex = next.goals.firstIndex(where: { $0.id == value.id }), next.goals[targetIndex].state == .active,
                  sourceIDs.allSatisfy({ id in
                      id != value.id && data.goals.contains { $0.id == id && $0.state != .completed && $0.currencyCode == value.currencyCode && (balances[$0.runID.uuidString] ?? 0) != 0 }
                  }) else { throw input("invalid") }
            for id in sourceIDs.sorted(by: { balance(for: $0) < balance(for: $1) }) {
                let source = data.goals.first { $0.id == id }!
                try RewardGoalAllocation.transfer(source, to: next.goals[targetIndex], in: &next, on: today, balance: balances[source.runID.uuidString])
            }
            try next.validate()
            completeImportedTarget(value.id, in: &next)
        }
        RewardGoalAllocationPolicy.recordStructure(previous: data, next: &next, day: structuralDay(in: next))
        try commitAndDeliver(next, at: Date(), allowsPresentation: latestAllowsPresentation)
        configurationDidChange?()
    }

    func importSources(for targetID: UUID) -> [RewardGoal] {
        guard let target = data.goals.first(where: { $0.id == targetID && $0.state == .active }) else { return [] }
        return importSources(for: target)
    }

    func importSources(for target: RewardGoal) -> [RewardGoal] {
        guard target.state == .active,
              !data.goals.contains(where: { $0.id == target.id && $0.state != .active }) else { return [] }
        return data.goals.filter { $0.id != target.id && $0.state != .completed && $0.currencyCode == target.currencyCode && (balances[$0.runID.uuidString] ?? 0) != 0
            && RewardGoalCancellation.canTransfer($0, to: target, at: clock(), calendar: scheduleCalendar) }
    }

    func canImport(_ sourceIDs: [UUID], into target: RewardGoal) -> Bool {
        guard target.state == .active, Set(sourceIDs).count == sourceIDs.count,
              !data.goals.contains(where: { $0.id == target.id && $0.state != .active }) else { return false }
        let allowed = Set(importSources(for: target).map(\.id))
        guard sourceIDs.allSatisfy(allowed.contains) else { return false }
        var total: Int64 = 0
        for id in sourceIDs {
            let (value, overflow) = total.addingReportingOverflow(balance(for: id))
            guard !overflow else { return false }
            total = value
        }
        return RewardGoalAllocation.accepts(total, into: target, current: balance(for: target.id))
    }

    var effectiveAllocationWeights: [UUID: Double] {
        let active = data.goals.filter { $0.state == .active }
        var result = Dictionary(uniqueKeysWithValues: active.map { ($0.id, 0.0) })
        for group in Dictionary(grouping: active, by: \.currencyCode).values {
            let available = group.filter { (balances[$0.runID.uuidString] ?? 0) < (RewardGoalAllocation.cents($0.targetAmount) ?? 0) }
            result.merge(RewardGoalAllocationPercentages.weights(for: available), uniquingKeysWith: { _, value in value })
        }
        return result
    }

    private func balance(for id: UUID) -> Int64 {
        data.goals.first(where: { $0.id == id }).flatMap { balances[$0.runID.uuidString] } ?? 0
    }

    func hasFrozenAllocationBaseline(on day: String) -> Bool {
        data.observations.contains { $0.day == day && $0.baseline.map { $0.observedCents != 0 || $0.availableCents != 0 || $0.allocations.values.contains(where: { $0 != 0 }) } == true }
    }

    func updateSettlementContext(businessDay: String, isSettled: Bool, calendar: Calendar) {
        latestBusinessDay = businessDay
        latestDayIsSettled = isSettled
        latestCalendar = calendar
    }

    func transferTargets(for id: UUID) -> [RewardGoal] {
        guard let source = data.goals.first(where: { $0.id == id }), (balances[source.runID.uuidString] ?? 0) != 0 else { return [] }
        return data.goals.filter { $0.id != id && $0.state == .active && $0.currencyCode == source.currencyCode
            && RewardGoalAllocation.accepts(balances[source.runID.uuidString] ?? 0, into: $0, current: balances[$0.runID.uuidString] ?? 0)
            && RewardGoalCancellation.canTransfer(source, to: $0, at: clock(), calendar: scheduleCalendar) }
    }

    func cancellationTransferTargets(for id: UUID) -> [RewardGoal] {
        guard let source = data.goals.first(where: { $0.id == id }) else { return [] }
        return transferTargets(for: id).filter { RewardGoalCancellation.overlaps(source, $0) }
    }

    func cancel(_ id: UUID, disposition: RewardGoalCancellationDisposition, transferringTo targetID: UUID? = nil, at now: Date? = nil) throws {
        let now = now ?? clock()
        try expireCancelledBalances(at: now)
        var next = data
        guard let index = next.goals.firstIndex(where: { $0.id == id && $0.state == .active }) else { throw input("invalid") }
        let source = next.goals[index]
        guard now.timeIntervalSince1970.isFinite, (disposition == .transfer) == (targetID != nil) else { throw input("cancel_disposition") }
        let target = targetID.flatMap { id in cancellationTransferTargets(for: source.id).first { $0.id == id } }
        guard targetID == nil || target != nil else { throw input("cancel_overlap") }
        next.goals[index].state = .cancelled
        next.goals[index].failedAt = now
        next.goals[index].failedAmount = Double(balances[source.runID.uuidString] ?? 0) / 100
        next.goals[index].endedByCancellation = nil
        next.goals[index].cancellationDisposition = disposition
        next.goals[index].cancellationTimeZoneID = scheduleCalendar.timeZone.identifier
        switch disposition {
        case .sevenDays: next.goals[index].cancellationExpiresAt = scheduleCalendar.date(byAdding: .day, value: 7, to: now)
        case .oneMonth: next.goals[index].cancellationExpiresAt = scheduleCalendar.date(byAdding: .month, value: 1, to: now)
        case .forfeit, .transfer: next.goals[index].cancellationExpiresAt = nil
        }
        if let target {
            try RewardGoalAllocation.transfer(source, to: target, in: &next, on: eventDay(in: next), balance: balances[source.runID.uuidString])
            try next.validate()
            completeImportedTarget(target.id, in: &next)
        } else if disposition == .forfeit {
            try RewardGoalCancellation.forfeit(source, in: &next, on: WorkPlan.dayKey(now, calendar: scheduleCalendar))
        }
        RewardGoalAllocationPolicy.recordStructure(previous: data, next: &next, day: structuralDay(in: next))
        try commitAndDeliver(next, at: now, allowsPresentation: latestAllowsPresentation)
        configurationDidChange?()
    }

    func remove(_ id: UUID, transferringTo targetID: UUID? = nil) throws {
        try expireCancelledBalances()
        var next = data
        guard let index = next.goals.firstIndex(where: { $0.id == id }) else { throw input("missing") }
        let source = next.goals[index]
        if let targetID {
            guard let target = transferTargets(for: id).first(where: { $0.id == targetID }) else { throw input("invalid") }
            try RewardGoalAllocation.transfer(source, to: target, in: &next, on: eventDay(in: next), balance: balances[source.runID.uuidString])
        }
        try RewardGoalAnonymization.erase(source, in: &next)
        try next.validate()
        if let targetID { completeImportedTarget(targetID, in: &next) }
        RewardGoalAllocationPolicy.recordStructure(previous: data, next: &next, day: structuralDay(in: next))
        try commitAndDeliver(next, at: Date(), allowsPresentation: latestAllowsPresentation)
        notifications.remove(source.runID)
        configurationDidChange?()
    }

    func move(_ id: UUID, offset: Int) throws {
        try moveActive(id, offset: offset)
    }

    func moveActive(_ id: UUID, offset: Int) throws {
        var next = data
        let slots = next.goals.indices.filter { next.goals[$0].state == .active }
        var active = slots.map { next.goals[$0] }
        guard let source = active.firstIndex(where: { $0.id == id }) else { throw input("missing") }
        let target = max(0, min(active.count - 1, source + offset))
        active.insert(active.remove(at: source), at: target)
        for (index, goal) in zip(slots, active) { next.goals[index] = goal }
        RewardGoalAllocationPolicy.recordStructure(previous: data, next: &next, day: structuralDay(in: next))
        try commit(next)
        configurationDidChange?()
    }

    func setAllocation(_ mode: RewardGoalAllocationMode, weights: [UUID: Double]) throws {
        let active = data.goals.filter { $0.state == .active }
        guard weights.keys.allSatisfy({ id in active.contains { $0.id == id } }), weights.values.allSatisfy({ $0.isFinite && $0 > 0 && $0 <= 100 }) else { throw input("invalid") }
        let normalized = Dictionary(grouping: active, by: \.currencyCode).values.reduce(into: [UUID: Double]()) {
            $0.merge(RewardGoalAllocationPercentages.weights(for: $1, overrides: weights), uniquingKeysWith: { _, new in new })
        }
        try setAllocation(mode, weights: mode == .weighted ? normalized : [:], businessDay: eventDay(in: data), timing: latestDayIsSettled ? .tomorrow : .today)
    }

    func setAllocation(_ mode: RewardGoalAllocationMode, weights: [UUID: Double], businessDay: String, timing: RewardGoalAllocationTiming) throws {
        var next = data
        let activeGoals = next.goals.filter { $0.state == .active }
        let active = Set(activeGoals.map(\.id))
        let totalsValid = Dictionary(grouping: activeGoals, by: \.currencyCode).values.allSatisfy { group in
            abs(group.reduce(0) { $0 + (weights[$1.id] ?? 0) } - 100) < 0.000001
        }
        guard RewardGoal.isDay(businessDay), latestBusinessDay.map({ businessDay >= $0 }) ?? true,
              weights.keys.allSatisfy(active.contains), weights.values.allSatisfy({ $0.isFinite && $0.rounded() == $0 && $0 > 0 && $0 <= 100 }),
              mode != .weighted || (Set(weights.keys) == active && totalsValid) else { throw input("invalid") }
        next.allocationMode = mode
        for index in next.goals.indices {
            if let weight = weights[next.goals[index].id] { next.goals[index].weight = weight }
        }
        let effectiveDay = timing == .today ? businessDay : day(after: businessDay, calendar: scheduleCalendar)!
        let snapshot = RewardGoalAllocationPolicy.snapshot(next)
        next.allocationPlans = (next.allocationPlans ?? []).filter { $0.effectiveDay < effectiveDay }
        next.allocationPlans?.append(.init(effectiveDay: effectiveDay, snapshot: snapshot))
        if timing == .today {
            if latestBusinessDay == businessDay && latestDayIsSettled {
                try RewardGoalAllocation.reallocate(on: businessDay, snapshot: snapshot, in: &next)
                check(&next, businessDay: businessDay, calendar: scheduleCalendar, at: Date(), samples: latestSamples)
            } else {
                for index in next.observations.indices where next.observations[index].day == businessDay { next.observations[index].allocationSnapshot = snapshot }
            }
        }
        try commitAndDeliver(next, at: Date(), allowsPresentation: latestAllowsPresentation)
        configurationDidChange?()
    }

    func setShowsInPanel(_ value: Bool) throws {
        var next = data
        next.showsInPanel = value
        try commit(next)
    }

    @discardableResult func extend(_ id: UUID, deadlineDay: String) throws -> RewardGoal {
        var next = data
        guard let index = next.goals.firstIndex(where: { $0.id == id }), next.goals[index].state.isFailed, !next.goals[index].isCancelled,
              next.goals[index].continuedByGoalID == nil,
              RewardGoal.isDay(deadlineDay), deadlineDay > (next.goals[index].deadlineDay ?? next.goals[index].startDay),
              latestBusinessDay.map({ deadlineDay >= $0 }) ?? true else { throw input("invalid") }
        let source = next.goals[index]
        let continuation = newChallenge(source, startDay: source.startDay, deadlineDay: deadlineDay)
        next.goals[index].continuedByGoalID = continuation.id
        next.goals.append(continuation)
        let balance = balances[source.runID.uuidString] ?? 0
        if balance != 0 { try RewardGoalAllocation.transfer(source, to: continuation, in: &next, on: eventDay(in: next), balance: balance) }
        try next.validate()
        completeImportedTarget(continuation.id, in: &next)
        RewardGoalAllocationPolicy.recordStructure(previous: data, next: &next, day: structuralDay(in: next))
        try commitAndDeliver(next, at: Date(), allowsPresentation: latestAllowsPresentation)
        configurationDidChange?()
        return data.goals.first { $0.id == continuation.id } ?? continuation
    }

    @discardableResult func restart(_ id: UUID, startDay: String) throws -> RewardGoal {
        var next = data
        guard let source = next.goals.first(where: { $0.id == id && $0.state != .active }), RewardGoal.isDay(startDay) else { throw input("missing") }
        let challenge = newChallenge(source, startDay: startDay, deadlineDay: nil)
        next.goals.append(challenge)
        try next.validate()
        RewardGoalAllocationPolicy.recordStructure(previous: data, next: &next, day: structuralDay(in: next))
        try commit(next)
        configurationDidChange?()
        return data.goals.first { $0.id == challenge.id } ?? challenge
    }

    func requestNotificationAuthorization(completion: @escaping (Bool) -> Void) {
        notifications.requestAuthorization { [weak self] granted in
            if !granted { self?.lastError = L10n.text("goals.error.notification_denied") }
            completion(granted)
        }
    }

    func clearCompletionCelebration() { completionCelebration = nil }

    func refresh(samples: [RewardGoalSample], businessDay: String, calendar: Calendar, at now: Date = Date(), clockOut: Bool = false, allowsPresentation: Bool = true) {
        latestAllowsPresentation = allowsPresentation
        do { try expireCancelledBalances(at: now) }
        catch { lastError = L10n.text("goals.error.save"); return }
        guard !readFailed, RewardGoal.isDay(businessDay), !data.goals.isEmpty || !data.observations.isEmpty else { return }
        latestBusinessDay = businessDay
        latestCalendar = calendar
        var next = data
        next.scheduleTimeZoneID = calendar.timeZone.identifier
        let present = samples.filter { $0.day <= businessDay && RewardGoal.isDay($0.day) && RewardGoalAllocation.cents($0.amount) != nil }
        let valid = present.filter { $0.settledAt != nil || $0.day < businessDay }
        latestSamples = valid
        latestDayIsSettled = present.contains { $0.day == businessDay && $0.settledAt != nil }
        let keys = Set(present.map(\.key))
        let removed = next.observations.filter { !keys.contains($0.key) }.map { RewardGoalSample(day: $0.day, currencyCode: $0.currencyCode, amount: 0) }
        var observed = Dictionary(uniqueKeysWithValues: next.observations.enumerated().map { ($0.element.key, $0.offset) })
        for sample in (valid + removed).sorted(by: { ($0.day, $0.currencyCode) < ($1.day, $1.currencyCode) }) {
            let previous = observed[sample.key].map { next.observations[$0] }
            let changed = previous?.observedCents != RewardGoalAllocation.cents(sample.amount)
            guard changed else { continue }
            for index in next.goals.indices where next.goals[index].state == .active && next.goals[index].currencyCode == sample.currencyCode
                && sample.day <= (next.goals[index].lastCheckPeriod ?? "") {
                next.goals[index].lastCheckPeriod = nil
            }
            check(&next, businessDay: sample.day, calendar: calendar, at: now, samples: valid.filter { $0.day < sample.day })
            RewardGoalAllocation.apply([sample], to: &next)
            observed[sample.key] = next.observations.firstIndex { $0.key == sample.key }
            if sample.day < businessDay, let following = day(after: sample.day, calendar: calendar) {
                check(&next, businessDay: following, calendar: calendar, at: now, samples: valid.filter { $0.day <= sample.day })
            }
        }
        check(&next, businessDay: businessDay, calendar: calendar, at: now, samples: valid)
        do { try commitAndDeliver(next, at: now, allowsPresentation: allowsPresentation, clearingError: false) }
        catch { lastError = L10n.text("goals.error.save") }
    }

    private func commitAndDeliver(_ value: RewardGoalsData, at now: Date, allowsPresentation: Bool, clearingError: Bool = true) throws {
        var next = value
        let newlyDelivered = allowsPresentation ? next.goals.filter { $0.state == .completed && !next.deliveredRunIDs.contains($0.runID) } : []
        next.deliveredRunIDs.formUnion(newlyDelivered.map(\.runID))
        if next != data { try commit(next, clearingError: clearingError) }
        for goal in newlyDelivered {
            let event = RewardGoalCompletion(id: goal.runID, goalID: goal.id, name: goal.name, reward: goal.reward,
                                             amount: goal.completedAmount ?? goal.targetAmount, currencyCode: goal.currencyCode)
            completionCelebration = now
            didComplete?(event)
            if goal.systemNotification {
                notifications.deliver(event) { [weak self] failure in
                    guard let failure else { return }
                    let report: () -> Void = { self?.lastError = L10n.text(failure == .authorizationDenied ? "goals.error.notification_denied" : "goals.error.notification_failed") }
                    if Thread.isMainThread { report() } else { DispatchQueue.main.async { report() } }
                }
            }
        }
    }

    private func check(_ next: inout RewardGoalsData, businessDay: String, calendar: Calendar, at now: Date, samples: [RewardGoalSample]) {
        for index in next.goals.indices where next.goals[index].state == .active {
            let goal = next.goals[index]
            guard businessDay >= goal.startDay else { continue }
            var checkpoints: [String] = []
            let deadlineClosed = goal.deadlineDay.map { deadline in
                businessDay > deadline || (businessDay == deadline && samples.contains {
                    $0.day == deadline && $0.currencyCode == goal.currencyCode && $0.settledAt != nil
                })
            } ?? false
            switch goal.checkMode.scheduledMode {
            case .daily, .continuous, .clockOut, .deadline:
                checkpoints = samples.filter { $0.currencyCode == goal.currencyCode && $0.day >= goal.startDay && ($0.settledAt != nil || $0.day < businessDay) }.map(\.day)
            case .weekly, .monthly:
                if let last = goal.lastCheckPeriod, last < businessDay { checkpoints.append(last) }
                var cursor = goal.lastCheckPeriod.flatMap { day(after: $0, calendar: calendar) } ?? goal.startDay
                var iterations = 0
                while cursor < businessDay, iterations < 50000 {
                    guard let date = date(cursor, calendar: calendar), let following = day(after: cursor, calendar: calendar), let nextDate = self.date(following, calendar: calendar) else { break }
                    let component: Calendar.Component = goal.checkMode == .weekly ? .weekOfYear : .month
                    if goal.checkMode == .daily || !calendar.isDate(date, equalTo: nextDate, toGranularity: component) { checkpoints.append(cursor) }
                    cursor = following
                    iterations += 1
                }
                if samples.contains(where: { $0.day == businessDay && $0.currencyCode == goal.currencyCode && $0.settledAt != nil }),
                   let date = date(businessDay, calendar: calendar), let following = day(after: businessDay, calendar: calendar), let nextDate = self.date(following, calendar: calendar),
                   !calendar.isDate(date, equalTo: nextDate, toGranularity: goal.checkMode == .weekly ? .weekOfYear : .month) {
                    checkpoints.append(businessDay)
                }
            }
            if let deadline = goal.deadlineDay, deadlineClosed { checkpoints.append(deadline) }
            for cutoff in Set(checkpoints).sorted() where cutoff >= goal.startDay && cutoff <= (goal.deadlineDay ?? cutoff) {
                let amount = RewardGoalAllocation.amount(goal, in: next, through: cutoff)
                if amount >= (RewardGoalAllocation.cents(goal.targetAmount) ?? Int64.max) {
                    for source in next.observations.indices where next.observations[source].day > cutoff {
                        let assigned = next.observations[source].allocations.removeValue(forKey: goal.runID.uuidString) ?? 0
                        next.observations[source].availableCents += assigned
                    }
                    next.goals[index].state = .completed
                    next.goals[index].completedAt = now
                    next.goals[index].completedAmount = Double(amount) / 100
                    break
                }
            }
            if goal.checkMode == .daily || goal.checkMode == .weekly || goal.checkMode == .monthly {
                if let last = checkpoints.max() { next.goals[index].lastCheckPeriod = last }
            }
            if next.goals[index].state == .active, deadlineClosed {
                next.goals[index].state = .failed
                next.goals[index].endedByCancellation = nil
                next.goals[index].failedAmount = Double(RewardGoalAllocation.amount(goal, in: next, through: goal.deadlineDay)) / 100
                next.goals[index].failedAt = samples.first(where: { $0.day == goal.deadlineDay && $0.currencyCode == goal.currencyCode })?.settledAt
                    ?? goal.deadlineDay.flatMap { date($0, calendar: calendar) } ?? now
            }
        }
    }

    private func date(_ key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    private var scheduleCalendar: Calendar {
        if let latestCalendar { return latestCalendar }
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: data.scheduleTimeZoneID) ?? .current
        return value
    }

    private func eventDay(in next: RewardGoalsData) -> String {
        latestBusinessDay ?? next.observations.map(\.day).max() ?? next.goals.map(\.startDay).min() ?? WorkPlan.dayKey(Date(), calendar: scheduleCalendar)
    }

    private func structuralDay(in next: RewardGoalsData) -> String {
        let today = eventDay(in: next)
        return latestDayIsSettled ? day(after: today, calendar: scheduleCalendar) ?? today : today
    }

    private func completeImportedTarget(_ id: UUID, in next: inout RewardGoalsData) {
        guard let index = next.goals.firstIndex(where: { $0.id == id && $0.state == .active }) else { return }
        let amount = RewardGoalAllocation.amount(next.goals[index], in: next)
        if amount >= (RewardGoalAllocation.cents(next.goals[index].targetAmount) ?? Int64.max) {
            next.goals[index].state = .completed
            next.goals[index].completedAt = Date()
            next.goals[index].completedAmount = Double(amount) / 100
        }
    }

    private func newChallenge(_ source: RewardGoal, startDay: String, deadlineDay: String?) -> RewardGoal {
        var value = source
        value.id = UUID()
        value.runID = UUID()
        value.startDay = startDay
        value.deadlineDay = deadlineDay
        value.checkMode = value.checkMode.scheduledMode
        value.state = .active
        value.completedAt = nil
        value.completedAmount = nil
        value.failedAt = nil
        value.failedAmount = nil
        value.lastCheckPeriod = nil
        value.originGoalID = source.id
        value.continuedByGoalID = nil
        value.endedByCancellation = nil
        value.cancellationDisposition = nil
        value.cancellationExpiresAt = nil
        value.cancellationTimeZoneID = nil
        return value
    }

    func expireCancelledBalances(at now: Date? = nil) throws {
        guard !readFailed else { throw input("invalid") }
        var next = data
        try RewardGoalCancellation.expire(&next, at: now ?? clock(), calendar: scheduleCalendar)
        if next != data { try commit(next) }
    }

    private func day(after key: String, calendar: Calendar) -> String? {
        guard let date = date(key, calendar: calendar), let next = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
        return WorkPlan.dayKey(next, calendar: calendar)
    }

    private func commit(_ next: RewardGoalsData, clearingError: Bool = true) throws {
        guard !readFailed else { throw input("invalid") }
        try next.validate()
        try defaults.persist([Self.storageKey: JSONEncoder().encode(next)])
        data = next
        if clearingError { lastError = nil }
        publish()
    }

    private func publish() {
        balances = RewardGoalAllocation.balances(in: data)
        if goals != data.goals { goals = data.goals }
        if allocationMode != data.allocationMode { allocationMode = data.allocationMode }
        if showsInPanel != data.showsInPanel { showsInPanel = data.showsInPanel }
        let values = Dictionary(uniqueKeysWithValues: data.goals.map { goal in
            let raw = Double(balances[goal.runID.uuidString] ?? 0) / 100
            return (goal.id, RewardGoalProgress(rawAmount: raw, amount: goal.allowsNegative ? raw : max(0, raw),
                                                targetAmount: goal.targetAmount, currencyCode: goal.currencyCode, isComplete: goal.state == .completed))
        })
        if progress != values { progress = values }
    }

    private func input(_ key: String) -> DayPerkInputError { DayPerkInputError(message: L10n.text("goals.error." + key)) }
}
