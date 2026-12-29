import Combine
import Foundation

struct WorkStatusDefinition: Codable, Equatable, Identifiable {
    var id: String
    var name: String?
    var colorHex: String
    var archived = false
    var countsAsWork: Bool?
    var isNameCustomized: Bool?
    var isRest: Bool { id == "rest" }
    var isDefault: Bool { id == "work" || isRest }
    var isWorking: Bool { !isRest && (countsAsWork ?? true) }
    var usesPresetName: Bool { name == nil }
    var title: String { name ?? L10n.text("workstatus.preset." + id) }
    static let work = Self(id: "work", colorHex: "2ACDEB", countsAsWork: true)
    static let rest = Self(id: "rest", colorHex: "A3ADB8", countsAsWork: false)
    static let presets: [Self] = [work] + zip(["focus", "busy", "repetitive", "lowvalue", "meaningful", "challenging"],
                                    ["2ACDEB", "FF9F0A", "8E8E93", "FF6961", "32D174", "BF87FF"])
        .map { Self(id: $0.0, colorHex: $0.1) } + [rest]
}

struct WorkStatusSegment: Codable, Equatable, Identifiable {
    var id = UUID()
    var statusID: String
    var start: Date
    var end: Date
    var businessDay: String?
    var countedAsWork: Bool?
    var seconds: Double { max(0, end.timeIntervalSince(start)) }
}

struct WorkStatusClockOut: Codable, Equatable {
    var start: Date
    var businessDay: String
}

struct WorkStatusData: Codable, Equatable {
    var enabled = false
    var definitions = WorkStatusDefinition.presets
    var selectedID = "work"
    var addedTimeStatusID: String?
    var addedTimeStatus: WorkStatusDefinition {
        available.first { $0.id == (addedTimeStatusID ?? "work") && $0.isWorking } ??
            definitions.first { $0.id == "work" } ?? .work
    }
    var allocationHelp: String { L10n.format("allocation.rules", addedTimeStatus.title) }
    var segments: [WorkStatusSegment] = []
    var handoffSeconds: Double?
    var allowsDirectWorkToggle: Bool?
    var clockOutGap: WorkStatusClockOut?
    var effectiveHandoffSeconds: Double { handoffSeconds ?? 10 }
    var effectiveAllowsDirectWorkToggle: Bool { allowsDirectWorkToggle ?? true }
    var available: [WorkStatusDefinition] { definitions.filter { !$0.archived } }
    var selected: WorkStatusDefinition { definitions.first { $0.id == selectedID } ?? WorkStatusDefinition.presets[0] }

    init() {}
    private enum CodingKeys: String, CodingKey { case enabled, definitions, selectedID, addedTimeStatusID, segments, handoffSeconds, allowsDirectWorkToggle, clockOutGap }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        definitions = try values.decodeIfPresent([WorkStatusDefinition].self, forKey: .definitions) ?? WorkStatusDefinition.presets
        if !definitions.contains(where: { $0.id == "work" }) { definitions.insert(.work, at: 0) }
        if !definitions.contains(where: \.isRest) { definitions.append(.rest) }
        addedTimeStatusID = try values.decodeIfPresent(String.self, forKey: .addedTimeStatusID)
        selectedID = try values.decodeIfPresent(String.self, forKey: .selectedID) ?? "work"
        segments = try values.decodeLossyIfPresent([WorkStatusSegment].self, forKey: .segments) ?? []
        handoffSeconds = try values.decodeIfPresent(Double.self, forKey: .handoffSeconds)
        allowsDirectWorkToggle = try values.decodeIfPresent(Bool.self, forKey: .allowsDirectWorkToggle)
        clockOutGap = try values.decodeIfPresent(WorkStatusClockOut.self, forKey: .clockOutGap)
    }

    func validate() throws {
        guard !available.isEmpty, definitions.count <= 202, segments.count <= 200_000,
              effectiveHandoffSeconds.isFinite, (0 ... 3600).contains(effectiveHandoffSeconds),
              Set(definitions.map(\.id)).count == definitions.count,
              Set(segments.map(\.id)).count == segments.count,
              available.contains(where: { $0.id == selectedID }),
              available.contains(where: \.isWorking),
              definitions.contains(where: { $0.id == "work" }), definitions.contains(where: \.isRest),
              !definitions.contains(where: { $0.isDefault && ($0.archived || ($0.isRest ? $0.countsAsWork == true : $0.countsAsWork == false)) }) else { throw Self.invalid() }
        for definition in definitions {
            guard !definition.id.isEmpty, definition.id.count <= 128,
                  definition.colorHex.range(of: "^[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$", options: .regularExpression) != nil,
                  definition.name.map({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count <= 80 })
                    ?? WorkStatusDefinition.presets.contains(where: { $0.id == definition.id }) else { throw Self.invalid() }
        }
        let ids = Set(definitions.map(\.id))
        let ordered = segments.sorted { $0.start < $1.start }
        for (index, segment) in ordered.enumerated() {
            guard segment.businessDay.map({ ChinaHolidayCalendar.date($0) != nil }) ?? true,
                  !(segment.statusID == "rest" && segment.countedAsWork == true),
                  ids.contains(segment.statusID), segment.start.timeIntervalSince1970.isFinite,
                  segment.end.timeIntervalSince1970.isFinite, segment.end >= segment.start,
                  index == 0 || ordered[index - 1].end <= segment.start else { throw Self.invalid() }
        }
        if let gap = clockOutGap {
            guard enabled, gap.start.timeIntervalSince1970.isFinite,
                  ChinaHolidayCalendar.date(gap.businessDay) != nil,
                  ordered.last.map({ $0.end <= gap.start }) ?? true else { throw Self.invalid() }
        }
    }
    static func invalid() -> DayPerkInputError { DayPerkInputError(message: L10n.text("workstatus.invalid")) }
}

final class WorkStatusController: ObservableObject {
    static let storageKey = "dayperkWorkStatusV1"
    @Published private(set) var data: WorkStatusData
    private let defaults: any UserDataPreferences
    private var active: WorkStatusSegment?
    private var working = false
    @Published private(set) var isOnDuty = false
    var currentStatusActive: Bool { data.enabled && isOnDuty && active != nil }
    private var dutyDay: String?
    private var clockedOut = false
    var canDirectlySetWorking: Bool { !data.enabled || data.effectiveAllowsDirectWorkToggle }
    private var requestingWorkChange = false
    var workingRequested: ((Bool, Date) -> Void)?
    private var lastPulse = Date()
    private var lastSaved = Date.distantPast
    private var savedEncoding: Data?

    init(defaults: any UserDataPreferences = UserDataStore.shared) {
        self.defaults = defaults
        data = defaults.stored(WorkStatusData.self, forKey: Self.storageKey) { try $0.validate() } ?? WorkStatusData()
        dutyDay = data.clockOutGap?.businessDay
        clockedOut = data.clockOutGap != nil
    }

    func updateWorking(_ enabled: Bool, onDuty: Bool = false, businessDay: String? = nil, clockedOut: Bool = false, isInitialSnapshot: Bool = false, at now: Date = Date()) {
        let changed = !isInitialSnapshot && working != enabled
        let wasOnDuty = isOnDuty
        working = enabled
        isOnDuty = enabled || onDuty
        self.clockedOut = clockedOut
        var clockOutGapChanged = false
        if let businessDay, dutyDay != businessDay {
            close(at: now)
            if data.clockOutGap != nil { data.clockOutGap = nil; clockOutGapChanged = true }
            dutyDay = businessDay
        }
        guard data.enabled, !requestingWorkChange else { return }
        guard isOnDuty else {
            close(at: now)
            if wasOnDuty, clockedOut, let businessDay {
                data.clockOutGap = WorkStatusClockOut(start: now, businessDay: businessDay)
            } else if !clockedOut {
                data.clockOutGap = nil
            }
            checkpoint(at: now)
            return
        }
        if enabled, let gap = data.clockOutGap {
            if gap.businessDay == businessDay, now >= gap.start {
                let start = max(gap.start, data.segments.map(\.end).max() ?? gap.start)
                if now > start { data.segments.append(WorkStatusSegment(statusID: "rest", start: start, end: now, businessDay: businessDay, countedAsWork: false)) }
            }
            data.clockOutGap = nil
            clockOutGapChanged = true
        }
        let selectedID = changed || data.selected.isWorking != enabled ? (enabled ? "work" : "rest") : data.selectedID
        if active?.statusID != selectedID || now.timeIntervalSince(lastPulse) > 5 { close(at: now) }
        if data.selectedID != selectedID { data.selectedID = selectedID }
        if active == nil {
            let start = max(now, latestSegmentEnd ?? now)
            active = WorkStatusSegment(statusID: selectedID, start: start, end: start, businessDay: businessDay, countedAsWork: enabled)
        }
        if var current = active { current.end = max(current.end, now); active = current }
        lastPulse = now
        if clockOutGapChanged || now.timeIntervalSince(lastSaved) >= 10 { checkpoint(at: now) }
    }

    func setAddedTimeStatus(_ id: String, at now: Date = Date()) {
        guard data.available.contains(where: { $0.id == id && $0.isWorking }), id != data.addedTimeStatus.id else { return }
        data.addedTimeStatusID = id
        checkpoint(at: now)
    }

    func setEnabled(_ enabled: Bool, at now: Date = Date()) {
        guard enabled != data.enabled else { return }
        close(at: now)
        data.clockOutGap = nil
        data.enabled = enabled
        if enabled { updateWorking(working, onDuty: isOnDuty, businessDay: dutyDay, clockedOut: clockedOut, at: now) }
        checkpoint(at: now)
    }

    func setHandoffSeconds(_ seconds: Double, at now: Date = Date()) {
        guard seconds.isFinite, (0 ... 3600).contains(seconds), seconds != data.effectiveHandoffSeconds else { return }
        data.handoffSeconds = seconds
        checkpoint(at: now)
    }

    func setAllowsDirectWorkToggle(_ allowed: Bool, at now: Date = Date()) {
        guard allowed != data.effectiveAllowsDirectWorkToggle else { return }
        data.allowsDirectWorkToggle = allowed
        checkpoint(at: now)
    }

    func select(_ id: String, at now: Date = Date()) {
        guard let selected = data.available.first(where: { $0.id == id }),
              id != data.selectedID || (data.enabled && selected.isWorking != working) else { return }
        if data.enabled, data.selected.isDefault, !selected.isDefault,
           selected.isWorking == data.selected.isWorking,
           let current = active, current.statusID == data.selectedID,
           data.effectiveHandoffSeconds > 0,
           (0 ... data.effectiveHandoffSeconds).contains(now.timeIntervalSince(current.start)),
           (0 ... 5).contains(now.timeIntervalSince(lastPulse)) {
            active?.statusID = id
        } else { close(at: now) }
        data.selectedID = id
        if data.enabled { requestWorking(at: now) }
        checkpoint(at: now)
    }

    func saveDefinition(id: String? = nil, name: String, colorHex: String, isWorking: Bool = true, nameEdited: Bool = false, at now: Date = Date()) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 80 else { throw WorkStatusData.invalid() }
        var next = data
        if let index = next.definitions.firstIndex(where: { $0.id == id }) {
            let definition = next.definitions[index]

            let keepsLocalizedName = !nameEdited && definition.usesPresetName && name == definition.title
            next.definitions[index].name = keepsLocalizedName ? nil : name
            next.definitions[index].isNameCustomized = keepsLocalizedName ? nil : true
            next.definitions[index].colorHex = colorHex
            next.definitions[index].countsAsWork = definition.isDefault ? !definition.isRest : isWorking
        } else { next.definitions.append(WorkStatusDefinition(id: UUID().uuidString, name: name, colorHex: colorHex, countsAsWork: isWorking, isNameCustomized: true)) }
        try next.validate()
        if next.addedTimeStatusID != next.addedTimeStatus.id { next.addedTimeStatusID = nil }
        let typeChanged = next.selected.isWorking != data.selected.isWorking
        if typeChanged { close(at: now) }
        data = next
        if typeChanged, data.enabled {
            requestWorking(at: now)
        }
        checkpoint(at: now)
    }

    func remove(_ id: String, at now: Date = Date()) throws {
        guard let index = data.definitions.firstIndex(where: { $0.id == id }), !data.definitions[index].isDefault,
              data.available.contains(where: { $0.id != id && $0.isWorking }) else { throw WorkStatusData.invalid() }
        if data.selectedID == id, let replacement = data.available.first(where: { $0.id != id && $0.isWorking == data.selected.isWorking }) ?? data.available.first(where: { $0.id != id }) { select(replacement.id, at: now) }
        if data.addedTimeStatusID == id { data.addedTimeStatusID = nil }
        data.definitions[index].archived = true
        checkpoint(at: now)
    }

    @discardableResult
    func move(_ id: String, to targetID: String, at now: Date = Date()) -> Bool {
        guard id != targetID,
              let source = data.definitions.firstIndex(where: { $0.id == id && !$0.archived }),
              let target = data.definitions.firstIndex(where: { $0.id == targetID && !$0.archived }) else { return false }
        var definitions = data.definitions
        definitions.insert(definitions.remove(at: source), at: target)
        data.definitions = definitions
        checkpoint(at: now)
        return true
    }

    func recordedSegments(at now: Date = Date()) -> [WorkStatusSegment] {
        guard var current = active else { return data.segments }
        current.end = max(current.end, min(now, lastPulse.addingTimeInterval(5)))
        return data.segments + (current.seconds > 0 ? [current] : [])
    }

    func checkpoint(at now: Date = Date()) {
        var snapshot = data; snapshot.segments = recordedSegments(at: now)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let encoded = try? encoder.encode(snapshot) else { return }
        lastSaved = now
        guard encoded != savedEncoding else { return }
        savedEncoding = encoded
        if let store = defaults as? UserDataStore { store.setInBackground(encoded, forKey: Self.storageKey) }
        else { defaults.set(encoded, forKey: Self.storageKey) }
    }

    private func requestWorking(at now: Date) {
        requestingWorkChange = true
        workingRequested?(data.selected.isWorking, now)
        requestingWorkChange = false
        updateWorking(working, onDuty: isOnDuty, businessDay: dutyDay, clockedOut: clockedOut, at: now)
    }

    private var latestSegmentEnd: Date? { data.segments.map(\.end).max() }

    private func close(at now: Date) {
        guard var current = active else { return }
        current.start = max(current.start, latestSegmentEnd ?? current.start)
        current.end = max(current.end, min(now, lastPulse.addingTimeInterval(5)))
        if current.seconds > 0 { data.segments.append(current) }
        active = nil
    }
}

struct WorkStatusTotal: Identifiable {
    var definition: WorkStatusDefinition
    var seconds: Double
    var id: String { definition.id }
}

enum WorkStatusReport {
    static func totals(_ segments: [WorkStatusSegment], definitions: [WorkStatusDefinition], interval: DateInterval) -> [WorkStatusTotal] {
        var seconds: [String: Double] = [:]
        for segment in segments {
            let duration = min(segment.end, interval.end).timeIntervalSince(max(segment.start, interval.start))
            if duration > 0 { seconds[segment.statusID, default: 0] += duration }
        }
        return definitions.compactMap { definition in
            guard let value = seconds[definition.id], value > 0 else { return nil }
            return WorkStatusTotal(definition: definition, seconds: value)
        }.sorted { $0.seconds > $1.seconds }
    }

    static func interval(containing date: Date, period: WorkReportPeriod, calendar: Calendar, dayStartMinute: Int) -> DateInterval {
        let base = WorkReport.make(days: [], containing: date, period: period, calendar: calendar).interval
        func boundary(_ day: Date) -> Date {
            calendar.date(bySettingHour: dayStartMinute / 60, minute: dayStartMinute % 60, second: 0, of: day) ?? day
        }
        return DateInterval(start: boundary(base.start), end: boundary(base.end))
    }
}

extension WorkStatusDefinition {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(String.self, forKey: .id), colorHex: try values.decode(String.self, forKey: .colorHex))
        name = try values.decodeIfPresent(String.self, forKey: .name)
        archived = try values.decodeIfPresent(Bool.self, forKey: .archived) ?? archived
        countsAsWork = try values.decodeIfPresent(Bool.self, forKey: .countsAsWork)
        isNameCustomized = try values.decodeIfPresent(Bool.self, forKey: .isNameCustomized)
    }
}

extension WorkStatusSegment {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(statusID: try values.decode(String.self, forKey: .statusID), start: try values.decode(Date.self, forKey: .start), end: try values.decode(Date.self, forKey: .end))
        businessDay = try values.decodeIfPresent(String.self, forKey: .businessDay)
        countedAsWork = try values.decodeIfPresent(Bool.self, forKey: .countedAsWork)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
    }
}
