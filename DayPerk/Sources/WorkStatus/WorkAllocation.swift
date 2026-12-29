import Foundation

extension WorkStatusDefinition {
    static var unassigned: Self {
        Self(id: "", name: L10n.text("allocation.unassigned"), colorHex: "90959D", isNameCustomized: true)
    }
}

struct WorkAllocation: Codable, Equatable {
    struct Slice: Codable, Equatable {
        var status: String
        var seconds: Double
        var added = false
        var removed: Int?

        var priority: Int { added ? 2 : status.isEmpty ? 1 : 0 }
    }

    var through: Date
    private(set) var slices: [Slice] = []

    var isValid: Bool {
        through.timeIntervalSince1970.isFinite && slices.count <= 250_000 && slices.allSatisfy {
            $0.status.count <= 128 && $0.seconds.isFinite && $0.seconds > 0 && ($0.removed.map { $0 > 0 && $0 < Int.max / 2 } ?? true)
        }
    }

    var totals: [String: Double] {
        slices.reduce(into: [:]) { result, slice in
            if slice.removed == nil { result[slice.status, default: 0] += slice.seconds }
        }
    }

    private mutating func append(_ slice: Slice) {
        guard slice.seconds > 0 else { return }
        if let last = slices.last, last.status == slice.status, last.added == slice.added, last.removed == slice.removed {
            slices[slices.count - 1].seconds += slice.seconds
        } else {
            slices.append(slice)
        }
    }

    mutating func compact() {
        let previous = slices
        slices = []
        for slice in previous { append(slice) }
    }

    mutating func include(_ segments: [WorkStatusSegment], until date: Date, seconds: Double) {
        var remaining = seconds - totals.values.reduce(0, +)
        if remaining < 0 {
            consume(-remaining, remembering: false)
        } else {
            for segment in segments where remaining > 0 {
                let elapsed = min(segment.end, date).timeIntervalSince(max(segment.start, through))
                guard elapsed > 0 else { continue }
                let length = min(remaining, elapsed)
                append(Slice(status: segment.statusID, seconds: length))
                remaining -= length
            }
            append(Slice(status: "", seconds: remaining))
        }
        through = date
    }

    mutating func adjust(by delta: Double, defaultID: String = "work") {
        if delta < 0 {
            consume(-delta)
        } else if delta > 0 {
            var remaining = delta
            if slices.contains(where: { $0.removed != nil }) {
                let cuts = slices.indices.filter { slices[$0].removed != nil }
                    .sorted { (slices[$0].removed ?? 0) > (slices[$1].removed ?? 0) }
                for i in cuts where remaining > 0 {
                    if slices[i].seconds <= remaining {
                        remaining -= slices[i].seconds
                        slices[i].removed = nil
                    } else {
                        var recovered = slices[i]
                        slices[i].seconds -= remaining
                        recovered.seconds = remaining
                        recovered.removed = nil
                        slices.insert(recovered, at: i)
                        remaining = 0
                    }
                }
            }
            append(Slice(status: defaultID, seconds: remaining, added: true))
        }
    }

    mutating func transfer(_ seconds: Double, from: String, to: String) throws {
        guard from != to, seconds > 0, seconds <= (totals[from] ?? 0) + 0.000001 else { throw Self.insufficient }
        consume(seconds, from: from, movingTo: to)
    }

    private static var insufficient: DayPerkInputError { DayPerkInputError(message: L10n.text("allocation.insufficient")) }

    private mutating func consume(_ seconds: Double, from source: String? = nil, movingTo target: String? = nil, remembering: Bool = true) {
        var remaining = seconds
        var sequence = slices.compactMap(\.removed).max() ?? 0
        for priority in [2, 1, 0] {
            for i in slices.indices.reversed() {
                if remaining <= 0 { break }
                var slice = slices[i]
                guard slice.removed == nil, slice.priority == priority, source == nil || slice.status == source else { continue }
                slice.seconds = min(remaining, slice.seconds)
                remaining -= slice.seconds
                slices[i].seconds -= slice.seconds
                if let target {
                    slice.status = target
                } else if remembering {
                    sequence += 1
                    slice.removed = sequence
                } else { continue }
                if slices[i].seconds == 0 { slices[i] = slice }
                else { slices.insert(slice, at: i + 1) }
            }
        }
        slices.removeAll { $0.seconds <= 0 }
    }
}

struct WorkAllocationLedger {
    let definitions: [WorkStatusDefinition]
    private var work: [String: [WorkStatusSegment]] = [:]
    private var breaks: [String: Double] = [:]
    private let first: String
    private let last: String

    init(segments: [WorkStatusSegment], definitions: [WorkStatusDefinition], interval: DateInterval, plan: WorkPlan, calendar: Calendar) {
        self.definitions = definitions
        first = WorkPlan.dayKey(interval.start, calendar: calendar)
        last = plan.businessDayKey(interval.end.addingTimeInterval(-1), calendar: calendar)
        let working = Set(definitions.filter(\.isWorking).map(\.id))
        for var segment in segments {
            if let day = segment.businessDay {
                guard day >= first && day <= last else { continue }
            } else {
                segment.start = max(interval.start, segment.start)
                segment.end = min(interval.end, segment.end)
            }
            guard segment.seconds > 0 else { continue }
            guard segment.countedAsWork ?? working.contains(segment.statusID) else {
                breaks[segment.statusID, default: 0] += segment.seconds
                continue
            }
            if let day = segment.businessDay {
                work[day, default: []].append(segment)
            } else if first == last {
                work[first, default: []].append(segment)
            } else {
                while segment.start < segment.end {
                    let start = plan.businessDayStart(for: segment.start, calendar: calendar)
                    guard let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: start)),
                          let boundary = calendar.date(bySettingHour: plan.dayStartMinute / 60, minute: plan.dayStartMinute % 60, second: 0, of: next),
                          boundary > segment.start else { break }
                    var part = segment
                    part.end = min(boundary, segment.end)
                    work[WorkPlan.dayKey(start, calendar: calendar), default: []].append(part)
                    segment.start = part.end
                }
            }
        }
    }

    func allocation(for day: WorkDayTotal, at date: Date) -> WorkAllocation {
        var result = day.allocation ?? WorkAllocation(through: .distantPast)
        result.include((work[day.id] ?? []).sorted { $0.start < $1.start }, until: date, seconds: day.seconds)
        return result
    }

    func totals(days: [WorkDayTotal], at date: Date) -> [WorkStatusTotal] {
        var result = breaks
        for day in days where day.id >= first && day.id <= last {
            for (id, value) in allocation(for: day, at: date).totals { result[id, default: 0] += value }
        }
        return (definitions + [.unassigned]).compactMap { definition -> WorkStatusTotal? in
            guard let value = result[definition.id], value > 0.000001 else { return nil }
            return WorkStatusTotal(definition: definition, seconds: value)
        }.sorted { $0.seconds > $1.seconds }
    }
}

struct WorkAllocationSplit {
    let left: Double
    let right: Double
    let canMoveBack: Bool

    var total: Double { left + right }
    var originalFraction: Double { total > 0 ? left / total : 0 }

    func all(reverse: Bool) -> Double {
        reverse ? (canMoveBack ? -right : 0) : left
    }

    func change(at fraction: Double, snap: Bool = true) -> Double {
        guard total > 0, fraction.isFinite else { return 0 }
        let target = min(1, max(0, fraction)) * total
        let amount = left - target
        let step: Double = snap && total >= 300 ? 60 : 1
        if target <= 0 { return left.rounded() }
        if target >= total { return canMoveBack ? -right.rounded() : 0 }
        let rounded = (amount / step).rounded() * step
        return min(left.rounded(), max(canMoveBack ? -right.rounded() : 0, rounded))
    }
}

struct WorkAllocationDraft: Equatable {
    var from: String?
    var to: String?
    var amount = "00:00:00"
    var reverse = false

    var moving: Bool { from != nil }
    var hasChange: Bool { moving && (try? WorkDurationInput.parse(amount)) != 0 }
    var source: String? { reverse ? to : from }
    var destination: String? { reverse ? from : to }

    mutating func setChange(_ difference: Double) {
        reverse = difference < 0
        amount = WorkDurationInput.format(abs(difference))
    }
}

struct WorkAllocationContext {
    let original: WorkAllocation
    let definitions: [WorkStatusDefinition]
    let delta: Double
    let defaultID: String

    var destinations: [WorkStatusDefinition] { definitions.filter { !$0.archived && $0.isWorking } }
    var categories: [WorkStatusDefinition] { definitions + [.unassigned] }

    var adjusted: WorkAllocation {
        var value = original
        value.adjust(by: delta, defaultID: defaultID)
        return value
    }

    var initialTransfer: WorkAllocationDraft? {
        let targets = destinations
        guard targets.count > 1 else { return nil }
        let totals = adjusted.totals
        let sources = categories.filter { (totals[$0.id] ?? 0) >= 0.5 }
        guard let from = sources.first(where: { $0.id == defaultID }) ?? sources.first else { return nil }
        let other = targets.filter { $0.id != from.id }
        guard let to = other.first(where: { (totals[$0.id] ?? 0) >= 0.5 }) ?? other.first else { return nil }
        return WorkAllocationDraft(from: from.id, to: to.id)
    }

    func result(_ draft: WorkAllocationDraft) throws -> WorkAllocation {
        var value = adjusted
        if draft.hasChange, let source = draft.source {
            guard let target = draft.destination, destinations.contains(where: { $0.id == target }) else { throw WorkStatusData.invalid() }
            let amount = try WorkDurationInput.parse(draft.amount)
            let available = value.totals[source] ?? 0
            try value.transfer(amount == available.rounded() && amount > 0 ? available : amount, from: source, to: target)
        }
        value.compact()
        return value
    }
}

extension DayPerkModel {
    func allocationContext(for key: String, seconds: Double, at date: Date = Date()) -> WorkAllocationContext? {
        guard workStatus.data.enabled else { return nil }
        let calendar = workCalendar
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        let interval = WorkStatusReport.interval(containing: start, period: .day, calendar: calendar, dayStartMinute: dayStartMinute)
        let state = tracking.state
        let day = state.days.first { $0.id == key } ?? WorkDayTotal(id: key)
        let until = state.isWorking && state.activeWorkday == key ? state.lastTick ?? date : date
        let ledger = WorkAllocationLedger(segments: workStatus.recordedSegments(at: until), definitions: workStatus.data.definitions,
                                          interval: interval, plan: tracking.plan, calendar: calendar)
        return WorkAllocationContext(original: ledger.allocation(for: day, at: until), definitions: ledger.definitions, delta: seconds - day.seconds,
                                     defaultID: workStatus.data.addedTimeStatus.id)
    }
}
