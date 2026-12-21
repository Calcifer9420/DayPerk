import Foundation
import Testing
@testable import DayPerk

struct RewardGoalAccrualTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }
    private var plan: WorkPlan {
        WorkPlan(startMinute: 540, endMinute: 1080, breakPeriods: [WorkBreak(startMinute: 720, endMinute: 780)])
    }
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func formed(_ full: Double = 800, at now: Date, plan: WorkPlan? = nil, day: WorkDayTotal = WorkDayTotal(id: "2026-12-01")) -> Double {
        RewardGoalAccrual.expectedIncome(full, for: day, businessDay: "2026-12-01", plan: plan ?? self.plan, calendar: calendar, at: now)
    }

    @Test func anUnclosedCurrentDayNeverAwardsExpectedIncome() {
        for hour in [8, 9, 10, 12, 17, 18, 20, 23] {
            #expect(formed(at: date(1, hour)) == 0)
        }
    }

    @Test func clockOutUsesTheFinalExpectedIncomeWithoutProratingAgain() {
        let settled = WorkDayTotal(id: "2026-12-01", settledAt: date(1, 10))
        #expect(formed(at: date(1, 10), day: settled) == 800)
        #expect(formed(at: date(1, 18), day: settled) == 800)
    }

    @Test func legacyHistoricalRecordsWithoutAClockOutTimestampRemainAvailable() {
        #expect(formed(at: date(1, 9), day: WorkDayTotal(id: "2026-11-30")) == 800)
    }

    @Test func futureDatedRecordsDoNotAwardIncomeEvenIfMarkedSettled() {
        let future = WorkDayTotal(id: "2026-12-02", settledAt: date(1, 10))
        #expect(formed(at: date(1, 10), day: future) == 0)
    }

    @Test func unpaidLeaveUsesTheAlreadyReducedFinalExpectedIncome() {
        var value = plan
        value.leaveDays["2026-12-01"] = LeaveDay(morning: .unpaid, boundaryMinute: 720)
        let settled = WorkDayTotal(id: "2026-12-01", settledAt: date(1, 18))
        #expect(formed(400, at: date(1, 18), plan: value, day: settled) == 400)
        #expect(formed(400, at: date(1, 17), plan: value) == 0)
    }

    @Test func overnightShiftsUseTheirBusinessDayAndWaitForClockOut() {
        let value = WorkPlan(startMinute: 1320, endMinute: 360)
        #expect(formed(700, at: date(2, 3), plan: value) == 0)
        let settled = WorkDayTotal(id: "2026-12-01", settledAt: date(2, 6))
        #expect(formed(700, at: date(2, 6), plan: value, day: settled) == 700)
    }

    @Test func daylightSavingChangesCannotCreateTransientIncome() throws {
        var c = calendar; c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let first = try #require(c.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 1, minute: 30)))
        let second = first.addingTimeInterval(3600)
        let value = WorkPlan(startMinute: 1320, endMinute: 360)
        let day = WorkDayTotal(id: "2026-10-31")
        #expect(RewardGoalAccrual.expectedIncome(800, for: day, businessDay: day.id, plan: value, calendar: c, at: first) == 0)
        #expect(RewardGoalAccrual.expectedIncome(800, for: day, businessDay: day.id, plan: value, calendar: c, at: second) == 0)
    }

    @Test func invalidIncomeDoesNotBecomeARewardBalance() {
        let settled = WorkDayTotal(id: "2026-12-01", settledAt: date(1, 18))
        for amount in [Double.nan, .infinity, -.infinity, -100, 0] {
            #expect(formed(amount, at: date(1, 18), day: settled) == 0)
        }
    }
}
