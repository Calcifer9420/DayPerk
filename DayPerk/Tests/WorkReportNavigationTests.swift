import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct WorkReportNavigationTests {
    private func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    @Test func dayAndWeekNavigationFollowCalendarTimeAcrossDaylightSavingAndYearChanges() throws {
        let calendar = calendar("America/Los_Angeles")
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12)))
        let next = WorkReportPeriod.day.shiftedDate(day, by: 1, calendar: calendar)
        #expect(calendar.component(.day, from: next) == 8 && calendar.component(.hour, from: next) == 12)
        #expect(next.timeIntervalSince(day) == 23 * 3600)
        #expect(WorkReportPeriod.day.shiftedDate(next, by: -1, calendar: calendar) == day)
        let week = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 12)))
        let nextWeek = WorkReportPeriod.week.shiftedDate(week, by: 1, calendar: calendar)
        #expect(nextWeek.timeIntervalSince(week) == 167 * 3600)
        #expect(WorkReportPeriod.week.shiftedDate(nextWeek, by: -1, calendar: calendar) == week)
        let yearEnd = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 12)))
        let january = WorkReportPeriod.week.shiftedDate(yearEnd, by: 1, calendar: calendar)
        #expect(calendar.component(.year, from: january) == 2027 && calendar.component(.day, from: january) == 4)
    }

    @Test func monthsDoNotSkipShortMonthsOrDriftAtMonthEnd() throws {
        let calendar = calendar("Asia/Shanghai")
        for year in [2026, 2028] {
            let january = try #require(calendar.date(from: DateComponents(year: year, month: 1, day: 31, hour: 12)))
            let february = WorkReportPeriod.month.shiftedDate(january, by: 1, calendar: calendar)
            let march = WorkReportPeriod.month.shiftedDate(february, by: 1, calendar: calendar)
            #expect(calendar.component(.month, from: february) == 2 && calendar.component(.day, from: february) == 1)
            #expect(calendar.component(.month, from: march) == 3 && calendar.component(.day, from: march) == 1)
            #expect(WorkReportPeriod.month.shiftedDate(march, by: -1, calendar: calendar) == february)
            let report = WorkReport.make(days: [], containing: february, period: .month, calendar: calendar)
            #expect(report.days.count == (year == 2028 ? 29 : 28))
        }
        let december = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31)))
        let january = WorkReportPeriod.month.shiftedDate(december, by: 1, calendar: calendar)
        #expect(calendar.component(.year, from: january) == 2027 && calendar.component(.month, from: january) == 1)
    }

    @Test func allNavigationLabelsAreLocalized() throws {
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for action in ["previous", "next", "current"] {
                for period in WorkReportPeriod.allCases {
                    let key = "report." + action + "." + period.rawValue
                    #expect(bundle.localizedString(forKey: key, value: "missing", table: "Localizable") != "missing")
                }
            }
        }
    }
}

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.report-navigation"))
struct WorkReportNavigationNativeTests {
    @Test func overtimeTotalsSkipOrdinaryDaysAndRespectFrozenRatesAndExclusions() throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        defer {
            try? UserDataStore.shared.replace(with: saved)
            MoneyDisplaySettings.shared.reloadFromStorage()
        }
        let regular = WorkDayTotal(id: "2020-03-03", seconds: 3600, currencyCode: "CNY")
        let overtime = WorkDayTotal(id: "2020-03-04", seconds: 3600, overtimeSeconds: 3600,
            overtimeMultiplier: 2, grossRatePerSecond: 0.1, currencyCode: "CNY")
        let data = try JSONEncoder().encode(WorkTrackingState(days: [regular, overtime]))
        try UserDataStore.shared.replace(with: ["dayperkBaseSalary": 10000, "manualWorkTrackingV1": data])
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        defer { model.tracking.discardForRestore(); model.shortcuts.stop() }
        model.currency.setCurrency(.cny)
        model.tracking.restorePastRecordSnapshots([regular, overtime], before: "2020-04-01")
        #expect(model.overtimeIncomeByMonth(year: 2020) == [3: 720])
        #expect(model.overtimeIncomeByMonth(year: 2020, excludingDay: overtime.id).isEmpty)
        #expect(model.overtimeIncomeByMonth(year: 2020, refreshHistory: true).isEmpty)
    }

    @Test func nativeButtonsNavigateEachReportAndReturnToTheCurrentPeriodWithoutChangingRecords() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let manager = LocalizationManager.shared, previousLanguage = LocalizationManager.shared.currentLanguage
        try UserDataStore.shared.replace(with: ["dayperkBaseSalary": 10000])
        manager.setLanguage(.chinese)
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            MoneyDisplaySettings.shared.reloadFromStorage(); AppearanceSettings.shared.reloadFromStorage()
            manager.setLanguage(previousLanguage)
        }
        let records = model.tracking.state.days
        model.appearance.selectStyle(.postImpressionism)
        for period in WorkReportPeriod.allCases {
            let probe = ReportNavigationFrames()
            let host = NSHostingView(rootView: WorkStatisticsView(model: model, period: period).buttonStyle(BrewButtonStyle())
                .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                    GeometryReader { geometry in
                        let _ = { probe.values = anchors.mapValues { geometry[$0] } }()
                        Color.clear.allowsHitTesting(false)
                    }
                })
            host.sizingOptions = []; host.safeAreaRegions = []
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 1000, height: 1000), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.contentView = nil; window.close() }
            window.orderFront(nil)
            try await settle(host)
            func click(_ id: String) throws {
                let frame = try #require(probe.values[id])
                let point = CGPoint(x: frame.midX, y: host.isFlipped ? frame.midY : host.bounds.height - frame.midY)
                let location = host.convert(point, to: nil)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                        eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)))
                }
            }
            func range() throws -> Data {
                var frame = try #require(probe.values["report-date-range"])
                if !host.isFlipped { frame.origin.y = host.bounds.height - frame.maxY }
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: frame))
                host.cacheDisplay(in: frame, to: bitmap)
                return try #require(bitmap.representation(using: .png, properties: [:]))
            }
            let original = try range()
            try click("report-previous")
            try await settle(host)
            #expect(try range() != original)
            try click("report-next")
            try await settle(host)
            #expect(try range() == original)
            try click("report-next")
            try await settle(host)
            #expect(try range() != original)
            try click("report-current")
            try await settle(host)
            #expect(try range() == original)
            #expect(window.frame.maxX < 0 && !window.isKeyWindow)
        }
        #expect(model.tracking.state.days == records)
    }

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
    }
}

@MainActor private final class ReportNavigationFrames {
    var values: [String: CGRect] = [:]
}
