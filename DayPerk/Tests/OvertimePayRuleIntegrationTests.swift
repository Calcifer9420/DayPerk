import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimePayRuleIntegrationTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func eachSavedRuleDrivesBothTheWholeDayBudgetAndActualOvertimePay() throws {
        for foreign in [false, true] {
            try OvertimeTimeValueTests().withIncomeModel(foreign: foreign, overtimeRule: nil) { model, now in
                #expect(model.overtimePayRule.basis == (foreign ? .monthlyWorkdays : .fixedDays))
                #expect(model.overtimePayRule.fixedDays == 21.75 && model.overtimePayRule.standardDailyHours == 8)
                let key = model.businessTodayKey
                let history = try #require(model.tracking.state.days.first { $0.id != key })
                let reference = Double(model.configuration.referenceMinutes(for: key)) * 60
                try model.tracking.correctToday(seconds: reference / 4, at: now)
                try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                for rule in [OvertimePayRule(), OvertimePayRule(basis: .monthlyWorkdays), OvertimePayRule(basis: .daily, dailyAmount: 1604)] {
                    var configuration = model.configuration
                    configuration.overtimePayRule = rule
                    if foreign { try model.saveWorkConfiguration(configuration) }
                    else { try model.saveConfiguration(configuration) }
                    #expect(model.configuration.overtimePayRule == rule)
                    let basic = foreign ? model.regionalMonthlyBasicGross : model.baseSalary
                    let rate: Double
                    switch rule.basis {
                    case .fixedDays: rate = basic / 21.75 / 8 / 3600
                    case .monthlyWorkdays: rate = basic / Double(model.currentMonthWorkdays) / reference
                    case .daily: rate = 1604 / 8 / 3600
                    }
                    let expected = rate * reference * 2
                    #expect(abs(model.currentTimeValueBasis.overtimeGross - expected) < 0.000001)
                    #expect(abs(model.minuteRate - rate * 2 * 60) < 0.000001)
                    #expect(abs(model.today.earned - expected / 4) < 0.000001)
                    #expect(abs(model.monthEarned - history.earned - expected / 4) < 0.000001)
                    #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(expected)) < 0.011)
                    #expect(abs(model.breakdown.overtimeGross - PayrollCalculator.money(expected / 4)) < 0.011)
                    #expect(model.tracking.state.days.first { $0.id == history.id } == history)
                }
                model.finishToday()
                var changed = model.configuration
                changed.overtimePayRule = OvertimePayRule(basis: .daily, dailyAmount: 987.2)
                if foreign { try model.saveWorkConfiguration(changed) } else { try model.saveConfiguration(changed) }
                #expect(model.isTodaySettled)
                #expect(abs(model.breakdown.overtimeGross - PayrollCalculator.money(reference / 4 / 3600 * 123.4 * 2)) < 0.011)
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func fixedAndCustomDailyRatesKeepTheirHourlyEquivalentWhenReferenceHoursChange() throws {
        for rule in [OvertimePayRule(), OvertimePayRule(basis: .daily, dailyAmount: 1604)] {
            try OvertimeTimeValueTests().withIncomeModel(foreign: false, overtimeRule: rule) { model, now in
                let key = model.businessTodayKey
                try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                try model.tracking.correctToday(seconds: 3600, at: now)
                model.refreshPayroll()
                let gross = model.breakdown.overtimeGross
                let rate = model.minuteRate
                let before = model.tracking.state.days.first { $0.id != key }
                let shift = DayWorkSchedule(startMinute: 540, endMinute: 780, breakMode: .totalHours, breakMinutes: 0)
                _ = try model.correctWorkSchedules(from: now, through: now, schedule: shift)
                #expect(abs(model.minuteRate - rate) < 0.000001)
                #expect(abs(model.breakdown.overtimeGross - gross) < 0.011)
                #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(rate * 240)) < 0.011)
                #expect(model.tracking.state.days.first { $0.id != key } == before)
            }
        }
    }
}
