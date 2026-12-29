import Foundation
import Testing
@testable import DayPerk

struct BusinessDayContinuityTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private var plan: WorkPlan {
        WorkPlan(ratePerSecond: 2, dayStartMinute: 240)
    }

    @Test func continuousWorkStaysOnItsOriginalDayAcrossMultipleBoundaries() {
        var p = plan
        p.dayRates = ["2026-11-23": 2, "2026-11-24": 7]
        var state = WorkTrackingState()
        let start = date(23, 20), end = date(25, 8)
        state.setWorking(true, at: start, plan: p, calendar: calendar)
        for tick in [date(24, 4), date(24, 12), end] {
            state.accrue(until: tick, plan: p, calendar: calendar)
        }
        #expect(state.days.map(\.id) == ["2026-11-23"])
        #expect(state.days.first?.seconds == end.timeIntervalSince(start))
        #expect(state.days.first?.earned == end.timeIntervalSince(start) * 2)
        #expect(state.activeWorkday == "2026-11-23")
    }

    @Test func restartingAfterTheBoundaryUsesTheConfiguredProtectionWindow() throws {
        for limit in [1, 3, 10, 20, 300] {
            var p = plan
            p.automation.tapProtectionSeconds = limit
            for gap in [0.0, Double(limit), Double(limit) + 0.01] {
                var state = WorkTrackingState()
                let start = date(24, 3, 50), pause = date(24, 4, 10)
                state.setWorking(true, at: start, plan: p, calendar: calendar)
                state.setWorking(false, at: pause, plan: p, calendar: calendar)
                state = try JSONDecoder().decode(WorkTrackingState.self, from: JSONEncoder().encode(state))
                state.setWorking(true, at: pause.addingTimeInterval(gap), plan: p, calendar: calendar)
                state.accrue(until: pause.addingTimeInterval(gap + 60), plan: p, calendar: calendar)
                let sameDay = gap <= Double(limit)
                #expect(state.activeWorkday == (sameDay ? "2026-11-23" : "2026-11-24"))
                #expect(state.days.first?.seconds == (sameDay ? 1260 + gap : 1200))
                #expect(state.days.count == (sameDay ? 1 : 2))
                #expect(state.days.last?.earned == (sameDay ? (1260 + gap) * 2 : 120))
            }
        }
    }

    @Test func aPauseAcrossTheBoundaryKeepsTheDayWithoutBackfillingWhenBridgingIsDisabled() {
        for limit in [3, 20] {
            var p = plan
            p.automation.tapProtectionSeconds = limit
            p.automation.bridgeShortPauses = false
            for gap in [Double(limit), Double(limit) + 0.01] {
                var state = WorkTrackingState()
                let pause = date(24, 4).addingTimeInterval(-1)
                state.setWorking(true, at: pause.addingTimeInterval(-60), plan: p, calendar: calendar)
                state.setWorking(false, at: pause, plan: p, calendar: calendar)
                state.setWorking(true, at: pause.addingTimeInterval(gap), plan: p, calendar: calendar)
                state.accrue(until: pause.addingTimeInterval(gap + 60), plan: p, calendar: calendar)
                #expect(state.activeWorkday == (gap <= Double(limit) ? "2026-11-23" : "2026-11-24"))
                #expect(state.days.reduce(0) { $0 + $1.seconds } == 120)
            }
        }
    }

    @Test func clockOutUndoUsesTheSameWindowAcrossTheBoundary() {
        for limit in [3, 20] {
            var p = plan
            p.automation.tapProtectionSeconds = limit
            for gap in [Double(limit), Double(limit) + 0.01] {
                var state = WorkTrackingState()
                let pause = date(24, 4).addingTimeInterval(-1)
                state.setWorking(true, at: pause.addingTimeInterval(-60), plan: p, calendar: calendar)
                state.finishToday(at: pause, plan: p, calendar: calendar)
                state.setWorking(true, at: pause.addingTimeInterval(gap), plan: p, calendar: calendar)
                let sameDay = gap <= Double(limit)
                #expect(state.activeWorkday == (sameDay ? "2026-11-23" : "2026-11-24"))
                #expect((state.days.first?.settledAt == nil) == sameDay)
                #expect(state.days.first?.seconds == (sameDay ? 60 + gap : 60))
            }
        }
    }

    @Test func correctionAndClockOutTargetTheContinuingWorkday() throws {
        let suite = "app.dayperk.tests.continuity." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: suite))
        let controller = WorkTrackingController(defaults: defaults, calendar: calendar, observeSystem: false)
        defer { controller.shutdown(); defaults.removePersistentDomain(forName: suite) }
        let now = date(24, 5)
        controller.updatePlan(plan, at: date(23, 20))
        controller.setWorking(true, at: date(23, 20))
        try controller.correctToday(seconds: 600, at: now)
        controller.checkpoint(at: now.addingTimeInterval(60))
        #expect(controller.state.days.map(\.id) == ["2026-11-23"])
        #expect(controller.state.days.first?.seconds == 660)
        try controller.correctDay("2026-11-24", seconds: 120, at: now.addingTimeInterval(60))
        #expect(controller.state.days.first { $0.id == "2026-11-23" }?.seconds == 660)
        #expect(controller.state.days.first { $0.id == "2026-11-24" }?.seconds == 120)
        controller.finishToday(at: now.addingTimeInterval(120)) { _ in 1000 }
        let day = try #require(controller.state.days.first { $0.id == "2026-11-23" })
        #expect(day.seconds == 720 && day.expectedIncome == 1000)
        #expect(day.settledAt == now.addingTimeInterval(120))
    }

    @Test func aContinuousShiftLongerThanOneDayCanBeEditedWithoutTruncation() throws {
        let suite = "app.dayperk.tests.long-shift." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: suite))
        let controller = WorkTrackingController(defaults: defaults, calendar: calendar, observeSystem: false)
        defer { controller.shutdown(); defaults.removePersistentDomain(forName: suite) }
        controller.updatePlan(plan, at: date(23, 20))
        controller.setWorking(true, at: date(23, 20))
        controller.checkpoint(at: date(25, 8))
        let seconds = try #require(controller.state.days.first?.seconds)
        #expect(try WorkDurationInput.parse(WorkDurationInput.format(seconds)) == 36 * 3600)
        try controller.correctToday(seconds: 35 * 3600, at: date(25, 8))
        controller.checkpoint(at: date(25, 8, 1))
        #expect(controller.state.days.map(\.id) == ["2026-11-23"])
        #expect(abs(try #require(controller.state.days.first?.seconds) - 126060.0) < 0.001)
    }

    @Test func repricingUpdatesTheContinuingDayAndPreservesOtherHistory() {
        let history = WorkDayTotal(id: "2026-11-22", seconds: 60, earned: 100, ratePerSecond: 100 / 60)
        var state = WorkTrackingState(days: [history])
        state.setWorking(true, at: date(23, 20), plan: plan, calendar: calendar)
        state.accrue(until: date(24, 5), plan: plan, calendar: calendar)
        var changed = plan
        changed.ratePerSecond = 3
        changed.expectedIncomes["2026-11-23"] = 1000
        state.reprice(using: changed, at: date(24, 5), calendar: calendar)
        #expect(state.days[0].earned == history.earned && state.days[0].ratePerSecond == history.ratePerSecond)
        #expect(state.days[1].earned == 9 * 3600 * 3)
        #expect(state.days[1].expectedIncome == 1000)
    }

    @Test func monthEndAndDaylightSavingUseTheOriginalWorkdayAndElapsedTime() throws {
        for (zone, first, last) in [
            ("UTC", "2026-11-30T20:00:00Z", "2026-12-01T08:00:00Z"),
            ("America/Los_Angeles", "2026-03-08T04:00:00Z", "2026-03-08T13:00:00Z"),
            ("America/Los_Angeles", "2026-11-01T03:00:00Z", "2026-11-01T14:00:00Z"),
        ] {
            var c = calendar
            c.timeZone = try #require(TimeZone(identifier: zone))
            let first = try #require(ISO8601DateFormatter().date(from: first))
            let last = try #require(ISO8601DateFormatter().date(from: last))
            var state = WorkTrackingState()
            state.setWorking(true, at: first, plan: plan, calendar: c)
            state.accrue(until: last, plan: plan, calendar: c)
            #expect(state.days.map(\.id) == [plan.businessDayKey(first, calendar: c)])
            #expect(state.days.first?.seconds == last.timeIntervalSince(first))
            #expect(state.days.first?.earned == last.timeIntervalSince(first) * 2)
        }
    }

    @Test func relaunchPausesWithoutAddingOfflineTimeAndOldSnapshotsStillDecode() throws {
        let pause = date(24, 5)
        var state = WorkTrackingState()
        state.setWorking(true, at: date(23, 20), plan: plan, calendar: calendar)
        state.accrue(until: pause, plan: plan, calendar: calendar)
        var encoded = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        encoded.removeValue(forKey: "lastStoppedAt")
        state = try JSONDecoder().decode(WorkTrackingState.self, from: JSONSerialization.data(withJSONObject: encoded))
        state.recoverAfterRelaunch()
        #expect(!state.isWorking)
        let seconds = state.days.first?.seconds
        state.setWorking(true, at: pause.addingTimeInterval(11), plan: plan, calendar: calendar)
        #expect(state.activeWorkday == "2026-11-24")
        #expect(state.days.first?.seconds == seconds)
    }
}
