import Foundation
import Testing
@testable import DayPerk

struct WorkStatusControlTests {
    @Test func legacyLimitAndArchivedActivitiesSurviveNewDefaultAndBackup() throws {
        let fixture = try StatusFixture()
        var old = WorkStatusData()
        old.definitions.removeAll { $0.id == "work" }
        old.definitions[0].archived = true
        old.selectedID = "busy"
        while old.definitions.count < 201 {
            old.definitions.append(WorkStatusDefinition(id: UUID().uuidString, name: "自定义", colorHex: "123456"))
        }
        old.segments = [WorkStatusSegment(statusID: "focus", start: fixture.at(0), end: fixture.at(3))]
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "handoffSeconds")
        json.removeValue(forKey: "allowsDirectWorkToggle")
        fixture.defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: WorkStatusController.storageKey)
        let controller = WorkStatusController(defaults: fixture.defaults)
        #expect(controller.data.definitions.count == 202)
        #expect(controller.data.definitions.first?.id == "work")
        #expect(controller.data.definitions.first { $0.id == "focus" }?.archived == true)
        #expect(controller.data.segments == old.segments)
        #expect(controller.data.effectiveHandoffSeconds == 10)
        #expect(controller.data.clockOutGap == nil)
        #expect(controller.canDirectlySetWorking)
        controller.setHandoffSeconds(7.5, at: fixture.at(3))
        controller.setAllowsDirectWorkToggle(false, at: fixture.at(3))
        let archive = try AppDataBackup.create(defaults: fixture.defaults, backgroundURL: fixture.missingImage)
        let values = try AppDataBackup.validate(archive)
        let restored = try JSONDecoder().decode(WorkStatusData.self, from: #require(values[WorkStatusController.storageKey] as? Data))
        #expect(restored == controller.data)
        #expect(restored.effectiveHandoffSeconds == 7.5)
        #expect(!restored.effectiveAllowsDirectWorkToggle)
    }

    @Test func bothDefaultsAllowNamesAndColorsWhileProtectingTypesAndDeletion() throws {
        let fixture = try StatusFixture()
        for id in ["work", "rest"] {
            #expect(throws: DayPerkInputError.self) { try fixture.statuses.remove(id) }
            try fixture.statuses.saveDefinition(id: id, name: "用户改名", colorHex: "ABCDEF80", isWorking: id == "rest")
            let definition = try #require(fixture.statuses.data.definitions.first { $0.id == id })
            #expect(definition.name == "用户改名" && definition.isNameCustomized == true)
            #expect(definition.isWorking == (id == "work"))
            #expect(definition.colorHex == "ABCDEF80")
        }
        fixture.statuses.setHandoffSeconds(.infinity)
        fixture.statuses.setHandoffSeconds(-1)
        fixture.statuses.setHandoffSeconds(3601)
        #expect(fixture.statuses.data.effectiveHandoffSeconds == 10)
        try fixture.statuses.data.validate()
    }

    @Test func sameCategoryHandoffReassignsOnlyTheCurrentDefaultSegment() throws {
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        f.tracking.setWorking(true, at: f.at(0))
        f.pulse(1 ... 8)
        f.statuses.select("busy", at: f.at(8))
        f.pulse(9 ... 12)
        #expect(f.statuses.recordedSegments(at: f.at(12)).map(\.statusID) == ["busy"])
        #expect(f.statuses.recordedSegments(at: f.at(12)).map(\.seconds) == [12])
        f.tracking.setWorking(false, at: f.at(12))
        #expect(f.statuses.data.selectedID == "rest")
        try f.statuses.saveDefinition(name: "午休", colorHex: "CCAA55", isWorking: false, at: f.at(12))
        let lunch = try #require(f.statuses.data.available.last?.id)
        f.pulse(13 ... 18)
        f.statuses.select(lunch, at: f.at(18))
        f.pulse(19 ... 22)
        #expect(f.statuses.recordedSegments(at: f.at(22)).map(\.statusID) == ["busy", lunch])
        #expect(f.statuses.recordedSegments(at: f.at(22)).map(\.seconds) == [12, 10])
        #expect(!f.tracking.state.isWorking)
        f.statuses.select("meaningful", at: f.at(22))
        f.pulse(23 ... 25)
        #expect(f.statuses.recordedSegments(at: f.at(25)).map(\.statusID) == ["busy", lunch, "meaningful"])
        #expect(f.statuses.recordedSegments(at: f.at(25)).map(\.seconds) == [12, 10, 3])
        #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 15)
    }

    @Test func expiredAndDisabledHandoffAndCrossCategoryChangesKeepTheirActualBoundaries() throws {
        for window in [0.0, 5.0] {
            let f = try StatusFixture()
            f.statuses.setHandoffSeconds(window, at: f.at(0))
            f.statuses.setEnabled(true, at: f.at(0))
            f.tracking.setWorking(true, at: f.at(0))
            f.pulse(1 ... 8)
            f.statuses.select("busy", at: f.at(8))
            f.pulse(9 ... 10)
            #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.statusID) == ["work", "busy"])
            #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.seconds) == [8, 2])
        }
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        f.tracking.setWorking(true, at: f.at(0))
        f.pulse(1 ... 3)
        f.statuses.select("rest", at: f.at(3))
        f.pulse(4 ... 5)
        #expect(f.statuses.recordedSegments(at: f.at(5)).map(\.statusID) == ["work", "rest"])
        #expect(f.statuses.recordedSegments(at: f.at(5)).map(\.seconds) == [3, 2])
    }

    @Test func aNewDefaultHandoffNeverRenamesAnEarlierWorkSession() throws {
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        f.tracking.setWorking(true, at: f.at(0))
        f.pulse(1 ... 3)
        f.tracking.setWorking(false, at: f.at(3))
        f.pulse(4 ... 5)
        f.tracking.setWorking(true, at: f.at(5))
        f.pulse(6 ... 8)
        f.statuses.select("busy", at: f.at(8))
        f.pulse(9 ... 10)
        #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.statusID) == ["work", "rest", "busy"])
        #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.seconds) == [3, 2, 5])
        #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 8)
    }

    @Test func disabledRecordingPreservesTheOriginalShortSessionProtectionAndPauseBridge() throws {
        let f = try StatusFixture()
        f.statuses.setAllowsDirectWorkToggle(false, at: f.at(0))
        f.tracking.setWorking(true, at: f.at(0))
        f.tracking.setWorking(false, at: f.at(4))
        #expect(f.tracking.state.days.isEmpty)
        f.tracking.setWorking(true, at: f.at(8))
        f.tracking.checkpoint(at: f.at(12))
        #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 12)
        #expect(f.statuses.recordedSegments(at: f.at(12)).isEmpty)
    }

    @Test func shortManualAndCaffeineSessionsSurviveRestartOnlyWhenStatusRecordingIsEnabled() throws {
        for enabled in [false, true] {
            for source in ["manual", "caffeine"] {
                let f = try StatusFixture()
                f.statuses.setEnabled(enabled, at: f.at(0))
                if source == "manual" {
                    f.tracking.setWorking(true, at: f.at(0))
                } else {
                    f.tracking.plan.linkCaffeine = true
                    f.tracking.plan.automation.caffeineStartsWork = true
                    f.tracking.setCaffeine(true, at: f.at(0))
                    #expect(f.tracking.errorMessage == nil)
                }
                f.pulse(1 ... 3)
                f.statuses.checkpoint(at: f.at(3))
                #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 3)
                if enabled {
                    #expect(f.tracking.state.sessionStartedAt == nil && f.tracking.state.sessionBaseline == nil)
                    var legacySession = f.tracking.state
                    legacySession.sessionStartedAt = f.at(0)
                    legacySession.sessionBaseline = []
                    f.defaults.set(try JSONEncoder().encode(legacySession), forKey: "manualWorkTrackingV1")
                }
                f.recreateControllers()
                #expect(!f.tracking.state.isWorking)
                #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == (enabled ? 3 : 0))
                #expect(f.statuses.recordedSegments(at: f.at(8)).reduce(0) { $0 + $1.seconds } == (enabled ? 3 : 0))
            }
        }
    }

    @Test func initialImportedSelectionSurvivesWithoutFillingTheUnknownGap() throws {
        let f = try StatusFixture()
        var saved = WorkStatusData()
        saved.enabled = true
        saved.selectedID = "busy"
        saved.segments = [WorkStatusSegment(statusID: "busy", start: f.at(0), end: f.at(3))]
        f.defaults.set(try JSONEncoder().encode(saved), forKey: WorkStatusController.storageKey)
        let restored = WorkStatusController(defaults: f.defaults)
        restored.updateWorking(true, onDuty: true, businessDay: "2027-01-15", isInitialSnapshot: true, at: f.at(100))
        restored.updateWorking(true, onDuty: true, businessDay: "2027-01-15", at: f.at(102))
        #expect(restored.data.selectedID == "busy")
        #expect(restored.recordedSegments(at: f.at(102)).map(\.seconds) == [3, 2])
    }

    @Test func manualRestrictionsAllowStatusAutomationAndClockOutButKeepLegacyControlsWhenDisabled() throws {
        let f = try StatusFixture()
        f.statuses.setAllowsDirectWorkToggle(false, at: f.at(0))
        #expect(f.statuses.canDirectlySetWorking)
        f.statuses.setEnabled(true, at: f.at(0))
        #expect(!f.statuses.canDirectlySetWorking)
        f.tracking.setWorking(true, at: f.at(0))
        #expect(!f.tracking.state.isWorking)
        #expect(f.tracking.errorMessage != nil)
        f.statuses.select("work", at: f.at(0))
        #expect(f.tracking.state.isWorking)
        f.pulse(1 ... 4)
        f.statuses.select("busy", at: f.at(4))
        f.tracking.setWorking(false, at: f.at(4), origin: .automation)
        #expect(f.statuses.data.selectedID == "rest")
        f.tracking.setWorking(true, at: f.at(4), origin: .automation)
        #expect(f.statuses.data.selectedID == "work")
        f.pulse(5 ... 8)
        f.tracking.finishToday(at: f.at(8))
        #expect(!f.statuses.currentStatusActive)
        f.tracking.setWorking(true, at: f.at(10), origin: .clockOut)
        #expect(f.statuses.currentStatusActive && f.tracking.state.isWorking)
        f.statuses.setEnabled(false, at: f.at(10))
        f.tracking.setWorking(false, at: f.at(11))
        #expect(!f.tracking.state.isWorking)
    }

    @Test func clockOutGapIsAddedOnlyWhenWorkResumesOnTheSameBusinessDay() throws {
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        f.tracking.setWorking(true, at: f.at(0))
        f.pulse(1 ... 3)
        f.tracking.finishToday(at: f.at(3))
        #expect(!f.statuses.currentStatusActive)
        let finished = f.statuses.recordedSegments(at: f.at(3))
        f.tracking.checkpoint(at: f.at(5))
        #expect(f.statuses.recordedSegments(at: f.at(5)) == finished)
        f.statuses.select("rest", at: f.at(5))
        #expect(!f.statuses.currentStatusActive)
        f.tracking.setWorking(true, at: f.at(8), origin: .clockOut)
        f.pulse(9 ... 10)
        #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.statusID) == ["work", "rest", "work"])
        #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.seconds) == [3, 5, 2])
        #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 5)
        try f.statuses.data.validate()
    }

    @Test func disablingOrCrossingBusinessDaysNeverBackfillsTheClockOutGap() throws {
        for boundary in ["disable", "nextDay"] {
            let f = try StatusFixture()
            f.statuses.setEnabled(true, at: f.at(0))
            f.tracking.setWorking(true, at: f.at(0))
            f.pulse(1 ... 3)
            f.tracking.finishToday(at: f.at(3))
            if boundary == "disable" {
                f.statuses.setEnabled(false, at: f.at(4))
                f.statuses.setEnabled(true, at: f.at(6))
            }
            let resume = boundary == "nextDay" ? 86_400.0 : 8
            f.tracking.setWorking(true, at: f.at(resume), origin: .clockOut)
            f.tracking.checkpoint(at: f.at(resume + 2))
            #expect(!f.statuses.recordedSegments(at: f.at(resume + 2)).contains { $0.statusID == "rest" })
            #expect(f.statuses.recordedSegments(at: f.at(resume + 2)).map(\.seconds) == [3, 2])
        }
    }

    @Test func explicitClockOutSurvivesSameDayRestartAndBackupAndIsConsumedOnce() throws {
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        f.tracking.setWorking(true, at: f.at(0))
        f.pulse(1 ... 3)
        f.tracking.finishToday(at: f.at(3))
        let marker = try #require(f.statuses.data.clockOutGap)
        #expect(marker.start == f.at(3))
        let archive = try AppDataBackup.create(defaults: f.defaults, backgroundURL: f.missingImage)
        let validated = try AppDataBackup.validate(archive)
        let restored = try JSONDecoder().decode(WorkStatusData.self, from: #require(validated[WorkStatusController.storageKey] as? Data))
        #expect(restored.clockOutGap == marker)
        f.recreateControllers()
        f.tracking.stateDidChange?(f.tracking.state, f.at(5))
        #expect(!f.statuses.currentStatusActive)
        #expect(f.statuses.data.clockOutGap == marker)
        f.tracking.setWorking(true, at: f.at(8), origin: .clockOut)
        f.pulse(9 ... 10)
        #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.statusID) == ["work", "rest", "work"])
        #expect(f.statuses.recordedSegments(at: f.at(10)).map(\.seconds) == [3, 5, 2])
        #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 5)
        let persisted = try JSONDecoder().decode(WorkStatusData.self, from: #require(f.defaults.data(forKey: WorkStatusController.storageKey)))
        #expect(persisted.clockOutGap == nil)
        #expect(persisted.segments.filter { $0.statusID == "rest" }.map(\.seconds) == [5])
        f.recreateControllers()
        f.tracking.setWorking(true, at: f.at(12), origin: .clockOut)
        #expect(f.statuses.recordedSegments(at: f.at(12)).filter { $0.statusID == "rest" }.map(\.seconds) == [5])
    }

    @Test func missingClockOutMarkersNeverInferOfflineBreaksAndInvalidMarkersFailBackupValidation() throws {
        let f = try StatusFixture()
        var saved = WorkStatusData()
        saved.enabled = true
        saved.segments = [WorkStatusSegment(statusID: "work", start: f.at(0), end: f.at(3))]
        f.defaults.set(try JSONEncoder().encode(saved), forKey: WorkStatusController.storageKey)
        f.recreateStatuses()
        f.tracking.setWorking(true, at: f.at(8))
        f.pulse(9 ... 10)
        #expect(!f.statuses.recordedSegments(at: f.at(10)).contains { $0.statusID == "rest" })
        for marker in [WorkStatusClockOut(start: f.at(2), businessDay: "2027-01-15"),
                       WorkStatusClockOut(start: f.at(4), businessDay: "2027-02-30")] {
            saved.clockOutGap = marker
            #expect(throws: DayPerkInputError.self) { try saved.validate() }
            f.defaults.set(try JSONEncoder().encode(saved), forKey: WorkStatusController.storageKey)
            let archive = try AppDataBackup.create(defaults: f.defaults, backgroundURL: f.missingImage)
            #expect(try AppDataBackup.inspect(archive).skipped == [WorkStatusController.storageKey])
        }
        saved.clockOutGap = WorkStatusClockOut(start: Date(timeIntervalSince1970: .infinity), businessDay: "2027-01-15")
        #expect(throws: DayPerkInputError.self) { try saved.validate() }
    }

    @Test func completedTransactionsNotifyOnceAndSystemPauseSelectsDefaultRest() throws {
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        var snapshots: [(WorkTrackingState, Date)] = []
        let original = f.tracking.stateDidChange
        f.tracking.stateDidChange = { state, date in snapshots.append((state, date)); original?(state, date) }
        f.tracking.setWorking(true, at: f.at(0))
        #expect(snapshots.count == 1)
        #expect(snapshots[0].0.isWorking && snapshots[0].0.activeWorkday != nil && snapshots[0].1 == f.at(0))
        f.pulse(1 ... 3)
        f.statuses.select("busy", at: f.at(3))
        f.tracking.plan.automation.pauseOnSystemLock = true
        snapshots.removeAll()
        f.tracking.suspend(at: f.at(4))
        #expect(snapshots.count == 1)
        #expect(!f.tracking.state.isWorking && f.statuses.data.selectedID == "rest")
        #expect(f.statuses.recordedSegments(at: f.at(4)).map(\.seconds) == [4])
        #expect(f.tracking.state.days.reduce(0) { $0 + $1.seconds } == 4)
        snapshots.removeAll()
        var calendar = f.calendar
        calendar.timeZone = TimeZone(secondsFromGMT: 3600)!
        f.tracking.updateCalendar(calendar, at: f.at(5))
        #expect(snapshots.count == 1 && snapshots[0].1 == f.at(5))
        snapshots.removeAll()
        f.tracking.updatePlan(f.tracking.plan, at: f.at(6))
        #expect(snapshots.count == 1 && snapshots[0].1 == f.at(6))
        snapshots.removeAll()
        f.tracking.resumeImportedControls(at: f.at(7))
        #expect(snapshots.count == 1 && snapshots[0].1 == f.at(7))
    }

    @Test func caffeineLinkBypassesTheManualGateAndUsesDefaultWorkWithoutReentry() throws {
        let f = try StatusFixture()
        f.statuses.setEnabled(true, at: f.at(0))
        f.statuses.setAllowsDirectWorkToggle(false, at: f.at(0))
        f.tracking.plan.linkCaffeine = true
        f.tracking.plan.automation.caffeineStartsWork = true
        f.tracking.setCaffeine(true, at: f.at(0))
        defer { f.tracking.setCaffeine(false, at: f.at(2), triggerAutomation: false) }
        #expect(f.tracking.errorMessage == nil)
        #expect(f.tracking.state.isWorking)
        #expect(f.statuses.data.selectedID == "work")
        f.tracking.checkpoint(at: f.at(2))
        #expect(f.statuses.recordedSegments(at: f.at(2)).map(\.seconds) == [2])
    }
}

private final class StatusFixture {
    let domain = "app.dayperk.tests.status-control." + UUID().uuidString
    let defaults: UserDefaults
    var tracking: WorkTrackingController
    var statuses: WorkStatusController
    var calendar: Calendar
    let start = Date(timeIntervalSince1970: 1_800_001_200)
    var missingImage: URL { FileManager.default.temporaryDirectory.appendingPathComponent(domain + ".png") }

    init() throws {
        defaults = try #require(TemporaryTestDefaults(domain: domain))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        self.calendar = calendar
        tracking = WorkTrackingController(defaults: defaults, calendar: calendar, observeSystem: false)
        tracking.plan = WorkPlan(weekdays: Set(1 ... 7), startMinute: 0, endMinute: 1439, ratePerSecond: 1, dayStartMinute: 0)
        statuses = WorkStatusController(defaults: defaults)
        connect()
    }

    deinit {
        tracking.stateDidChange = nil
        tracking.allowsDirectWorkControl = nil
        tracking.shouldBridgePause = nil
        statuses.workingRequested = nil
        tracking.discardForRestore()
        defaults.removePersistentDomain(forName: domain)
    }

    func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    func pulse(_ seconds: ClosedRange<Int>) {
        for second in seconds { tracking.checkpoint(at: at(Double(second))) }
    }
    func recreateStatuses() {
        statuses.workingRequested = nil
        statuses = WorkStatusController(defaults: defaults)
        connect()
    }
    func recreateControllers() {
        let plan = tracking.plan
        tracking.stateDidChange = nil
        tracking.allowsDirectWorkControl = nil
        tracking.shouldBridgePause = nil
        tracking.discardForRestore()
        tracking = WorkTrackingController(defaults: defaults, calendar: calendar, observeSystem: false)
        tracking.plan = plan
        recreateStatuses()
    }
    private func connect() {
        let controller = statuses
        let tracker = tracking
        statuses.workingRequested = { [weak tracker] enabled, date in tracker?.setWorkingForStatus(enabled, at: date) }
        tracking.allowsDirectWorkControl = { [weak controller] in controller?.canDirectlySetWorking ?? true }
        tracking.shouldBridgePause = { [weak controller] in controller?.data.enabled != true }
        tracking.stateDidChange = { [weak controller, weak tracker] state, date in
            guard let tracker else { return }
            let key = state.workdayKey(at: date, plan: tracker.plan, calendar: tracker.calendar)
            let settled = state.isSettled(at: date, plan: tracker.plan, calendar: tracker.calendar)
            controller?.updateWorking(state.isWorking, onDuty: state.activeWorkday == key && !settled,
                                      businessDay: key, clockedOut: settled, at: date)
        }
    }
}
