import Foundation
import Testing
@testable import DayPerk

#if DAYPERK_LOCAL_PREVIEW
struct LocalPreviewWorkStatusScenariosTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian); value.timeZone = TimeZone(identifier: "Asia/Shanghai")!; return value
    }
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 23))! }
    private func store() -> UserDataStore {
        UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
    @Test func firstLaunchAddsCurrentWeekMonthAndHistoryStatusesWithoutChangingExistingRecords() throws {
        let defaults = store()
        let existing = WorkDayTotal(id: "2026-12-09", seconds: 21_600, earned: 888, ratePerSecond: 0.04, expectedIncome: 1000, currencyCode: "CNY")
        let state = WorkTrackingState(days: [existing])
        try defaults.persist(["manualWorkTrackingV1": JSONEncoder().encode(state), "dayperkBaseSalary": 10000.0])
        try LocalPreviewWorkStatusScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier,
            localTestingEnabled: true, calendar: calendar, currencyCode: "CNY", now: now)
        let tracking = try JSONDecoder().decode(WorkTrackingState.self, from: #require(defaults.data(forKey: "manualWorkTrackingV1")))
        let statuses = try JSONDecoder().decode(WorkStatusData.self, from: #require(defaults.data(forKey: WorkStatusController.storageKey)))
        try statuses.validate()
        #expect(statuses.enabled && tracking.days.first { $0.id == existing.id } == existing)
        #expect(tracking.days.count > 60 && !tracking.isWorking)
        let totals = WorkStatusReport.totals(statuses.segments, definitions: statuses.definitions,
            interval: WorkStatusReport.interval(containing: now, period: .day, calendar: calendar, dayStartMinute: 240))
        #expect(totals.count == 8 && totals.allSatisfy { $0.seconds > 0 })
        for day in tracking.days {
            let date = try #require(ChinaHolidayCalendar.date(day.id))
            let interval = WorkStatusReport.interval(containing: date.addingTimeInterval(12 * 3600), period: .day, calendar: calendar, dayStartMinute: 240)
            let work = WorkStatusReport.totals(statuses.segments, definitions: statuses.definitions, interval: interval).filter { $0.definition.isWorking }.reduce(0) { $0 + $1.seconds }
            #expect(abs(work - day.seconds) < 0.001)
        }
        let original = defaults.dictionaryRepresentation()
        try LocalPreviewWorkStatusScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier,
            localTestingEnabled: true, calendar: calendar, currencyCode: "CNY", now: now.addingTimeInterval(60))
        #expect(NSDictionary(dictionary: original).isEqual(to: defaults.dictionaryRepresentation()))
    }
    @Test func existingSegmentsAndNamesSurviveWhileMissingDatesGetSamples() throws {
        let defaults = store()
        var data = WorkStatusData()
        data.definitions[1].name = "我的工作状态"; data.definitions[1].isNameCustomized = true
        let start = now.addingTimeInterval(-86400)
        data.segments = [WorkStatusSegment(statusID: "focus", start: start, end: start.addingTimeInterval(120))]
        try defaults.persist([WorkStatusController.storageKey: JSONEncoder().encode(data)])
        try LocalPreviewWorkStatusScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.paidBundleIdentifier,
            localTestingEnabled: true, calendar: calendar, currencyCode: "CNY", now: now)
        let result = try JSONDecoder().decode(WorkStatusData.self, from: #require(defaults.data(forKey: WorkStatusController.storageKey)))
        #expect(result.definitions == data.definitions && result.segments.contains(data.segments[0]))
        try result.validate()
    }
    @Test func formalBuildOtherBundlesAndCorruptDataStayUntouched() throws {
        for (bundle, enabled) in [("com.mini.Paytick.Paytick", true), (LocalPreviewMode.bundleIdentifier, false), ("app.dayperk.documentation.export-options", true)] {
            let defaults = store()
            try LocalPreviewWorkStatusScenarios.install(defaults: defaults, bundleID: bundle, localTestingEnabled: enabled,
                calendar: calendar, currencyCode: "CNY", now: now)
            #expect(defaults.dictionaryRepresentation().isEmpty)
        }
        let defaults = store(); defaults.set(Data([1, 2]), forKey: WorkStatusController.storageKey)
        let before = defaults.dictionaryRepresentation()
        #expect(throws: (any Error).self) {
            try LocalPreviewWorkStatusScenarios.install(defaults: defaults, bundleID: LocalPreviewMode.bundleIdentifier,
                localTestingEnabled: true, calendar: calendar, currencyCode: "CNY", now: now)
        }
        #expect(NSDictionary(dictionary: before).isEqual(to: defaults.dictionaryRepresentation()))
    }
}
#endif
