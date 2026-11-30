import Foundation
import Testing
@testable import DayPerk

struct PayrollPostingTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }

    private func date(_ year: Int = 2026, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func settings() -> PayrollDeductionSettings {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("payday-" + UUID().uuidString))
        let value = PayrollDeductionSettings(defaults: store, calendar: calendar)
        value.employmentStartYear = 2026
        value.employmentStartMonth = 9
        return value
    }

    @Test func paydayPostsAtMidnightAndKeepsExistingRecords() throws {
        let value = settings()
        let actual = PayrollIncomeRecord(year: 2026, month: 10, isSalary: true, income: 12000, paidTax: 135, employeeDeductions: 1500)
        value.records = [actual]
        value.recordDueSalaries(gross: 15000, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2026, 11, 29, hour: 23))
        #expect(value.records == [actual])
        value.recordDueSalaries(gross: 15000, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2026, 11, 30))
        let november = try #require(value.records.first { $0.month == 11 })
        #expect(november.year == 2026 && november.income == 15000 && november.employeeDeductions > 0)
        #expect(november.personalHousingFund != nil && november.employerHousingFund != nil)
        #expect(value.records.first == actual)
        let posted = value.records
        value.recordDueSalaries(gross: 30000, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2026, 12, 1))
        #expect(value.records == posted)
        value.reloadFromStorage()
        #expect(value.records == posted)
    }

    @Test func reopeningCatchesUpMissedPaydaysAcrossTheNewYear() throws {
        let value = settings()
        let actual = PayrollIncomeRecord(year: 2026, month: 10, isSalary: true, income: 12000, paidTax: 135, employeeDeductions: 1500)
        let other = PayrollIncomeRecord(year: 2027, month: 2, isSalary: false, income: 500, paidTax: 0, employeeDeductions: 0)
        value.records = [actual, other]
        value.recordDueSalaries(gross: 15000, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2027, 1, 31),
            extraIncome: { $0 == 2026 ? [11: 500] : [:] }, unpaidLeave: { $0 == 2026 ? [12: 1000] : [:] })
        #expect(value.records.count == 5 && value.records[0] == actual && value.records[1] == other)
        #expect(value.records.first { $0.year == 2026 && $0.month == 11 }?.income == 15500)
        #expect(value.records.first { $0.year == 2026 && $0.month == 12 }?.income == 14000)
        let january = try #require(value.records.first { $0.isSalary && $0.year == 2027 && $0.month == 1 })
        var config = value.configuration
        config.taxYear = 2027
        config.taxMonth = 1
        config.records = []
        #expect(january.paidTax == PayrollCalculator.calculate(grossMonthlyIncome: 15000, configuration: config).individualIncomeTax)
    }

    @Test func holidayAdvanceCanPostTheNextMonthUsingTheWorkTimeZone() {
        let value = settings()
        let rule = PaydayRule(usesLastDay: false, day: 1, advanceOnRestDay: true)
        let plan = WorkPlan(dateOverrides: ["2026-11-02": false])
        let friday = date(2026, 10, 30)
        value.recordDueSalaries(gross: 15000, payday: rule, plan: plan, calendar: calendar, at: friday.addingTimeInterval(-1))
        #expect(value.records.map(\.month) == [10])
        value.recordDueSalaries(gross: 15000, payday: rule, plan: plan, calendar: calendar, at: friday)
        #expect(value.records.map(\.month) == [10, 11])
    }

    @Test func firstPostingUsesOnlyTheLatestDueMonthAndWaitsForEmployment() {
        let value = settings()
        value.recordDueSalaries(gross: 15000, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2026, 8, 31))
        #expect(value.records.isEmpty)
        value.recordDueSalaries(gross: 0, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2026, 12, 1))
        #expect(value.records.isEmpty)
        value.recordDueSalaries(gross: 15000, payday: PaydayRule(), plan: WorkPlan(), calendar: calendar, at: date(2026, 12, 1))
        #expect(value.records.map(\.month) == [11])
    }
}
