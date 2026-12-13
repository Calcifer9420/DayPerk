import Foundation
import Testing
@testable import DayPerk

@MainActor struct WorkStatusModelRecoveryTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.work-status-model-recovery"))
    func midnightBusinessBoundaryKeepsItsClockOutMarkerUntilTheRealPlanIsReady() throws {
        try #require(Bundle.main.bundleIdentifier == "app.dayperk.tests.work-status-model-recovery")
        let settingsFile = UserDataStore.directory.appendingPathComponent("settings.plist")
        if !FileManager.default.fileExists(atPath: settingsFile.path) {
            try FileManager.default.createDirectory(at: UserDataStore.directory, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: [String: String](), format: .binary, options: 0).write(to: settingsFile)
        }
        let before = UserDataStore.shared.dictionaryRepresentation()
        defer {
            try? UserDataStore.shared.replace(with: before)
            PayrollDeductionSettings.shared.reloadFromStorage()
            MoneyDisplaySettings.shared.reloadFromStorage()
        }
        let now = Date()
        let zone = try #require(TimeZone.knownTimeZoneIdentifiers.compactMap(TimeZone.init(identifier:)).first { zone in
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
            return calendar.component(.hour, from: now) == 2
        })
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let clockOut = try #require(calendar.date(bySettingHour: 0, minute: 30, second: 0, of: now))
        let key = WorkPlan(dayStartMinute: 0).businessDayKey(now, calendar: calendar)
        #expect(WorkPlan().businessDayKey(now, calendar: calendar) != key)
        var status = WorkStatusData()
        status.enabled = true
        status.segments = [WorkStatusSegment(statusID: "work", start: clockOut.addingTimeInterval(-1800), end: clockOut)]
        status.clockOutGap = WorkStatusClockOut(start: clockOut, businessDay: key)
        var tracking = WorkTrackingState()
        tracking.days = [WorkDayTotal(id: key, seconds: 1800, earned: 1800, ratePerSecond: 1, settledAt: clockOut)]
        tracking.lastWorkday = key; tracking.lastStoppedAt = clockOut
        let values: [String: Any] = ["dayperkDayStartMinute": 0, "dayperkWorkTimeZone": zone.identifier,
            "dayperkPayrollRegion": PayrollRegion.china.rawValue, "dayperkBaseSalary": 10000.0,
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "隔离测试", monthlySalary: 10000, workdaysPerMonth: 22, currency: "CNY")),
            "manualWorkTrackingV1": try JSONEncoder().encode(tracking),
            WorkStatusController.storageKey: try JSONEncoder().encode(status)]
        for importing in [false, true] {
            try UserDataStore.shared.replace(with: values)
            PayrollDeductionSettings.shared.reloadFromStorage()
            let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: importing)
            defer { model.tracking.discardForRestore(); model.shortcuts.stop() }
            #expect(model.tracking.plan.dayStartMinute == 0)
            #expect(model.workCalendar.timeZone.identifier == zone.identifier)
            #expect(model.workStatus.data.clockOutGap == status.clockOutGap)
            #expect(!model.workStatus.currentStatusActive)
            let persisted = try JSONDecoder().decode(WorkStatusData.self,
                from: #require(UserDataStore.shared.data(forKey: WorkStatusController.storageKey)))
            #expect(persisted.clockOutGap == status.clockOutGap)
            model.tracking.plan.ratePerSecond = 1
            model.tracking.setWorking(true, at: now, origin: .clockOut)
            #expect(model.workStatus.data.clockOutGap == nil)
            #expect(model.workStatus.data.segments.filter { $0.statusID == "rest" }.map(\.seconds) == [now.timeIntervalSince(clockOut)])
        }
    }
}
