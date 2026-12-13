import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct DailyOvertimeFormulaTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func formulaUsesOnlyTheWholeOvertimePaymentAndStaysCompactInEveryLanguage() throws {
        let manager = LocalizationManager.shared, language = manager.currentLanguage
        defer { manager.setLanguage(language) }
        for foreign in [false, true] {
            for deduct in [false, true] {
                try OvertimeTimeValueTests().withIncomeModel(foreign: foreign, deduct: deduct) { model, _ in
                    let key = model.businessTodayKey
                    try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                    let basis = model.currentTimeValueBasis
                    let daily = basis.overtimeNet
                    let minutes = Double(model.configuration.referenceMinutes(for: key))
                    #expect(abs(model.minuteRate - daily / minutes) < 0.000001)
                    #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(daily)) < 0.011)
                    for selected in AppLanguage.allCases where selected != .system {
                        manager.setLanguage(selected)
                        let formula = model.rateExplanation
                        let highlight = try #require(model.rateOvertimeHighlight)
                        #expect(formula.components(separatedBy: "\n").count == 2)
                        #expect(formula.contains(highlight))
                        #expect(!formula.contains(model.currency.formatAmount(basis.ordinary)))
                        #expect(!highlight.hasPrefix("+"))
                        #expect(formula.components(separatedBy: "÷").count == 3)
                        #expect(highlight.contains(L10n.text("time_value.overtime_equivalent")))
                        #expect(highlight.contains(model.currency.formatAmount(abs(basis.overtimeNet))))
                        #expect(!formula.contains(L10n.text("time_value.incremental_tax")))
                        #expect(!formula.contains(L10n.text("time_value.overtime_help")))
                    }
                    try model.saveCalendar(overrides: [key: true], overtime: [:], days: [:], requests: [], changed: [key])
                    #expect(model.rateOvertimeHighlight == nil)
                    #expect(!model.rateExplanation.contains(L10n.text("time_value.overtime_equivalent")))
                }
            }
        }
    }
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func registeringRestDayOvertimeKeepsTheOrdinaryWorkdayDivisorAndExcludesFixedBenefits() throws {
        let benefits = [WithdrawableBenefit(name: "固定福利", monthlyAmount: 500)]
        let settings: [String: Any] = ["dayperkBaseSalary": 10000.0,
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "独立加班测试", monthlySalary: 12000, workdaysPerMonth: 23)),
            "payrollIncludeAnnualBonus": true, "payrollAnnualBonusBase": 12000.0, "payrollAnnualBonusMonths": 1.0,
            "dayperkWithdrawableBenefitsV2": try JSONEncoder().encode(["CN:CNY": benefits])]
        try OvertimeTimeValueTests().withIncomeModel(foreign: false, additionalPreferences: settings, updateWorkday: false) { model, _ in
            let key = model.businessTodayKey, parts = key.split(separator: "-").compactMap { Int($0) }
            let before = model.currentMonthWorkdays
            let day = model.businessDate
            let overtimeDate = model.businessPlan.isScheduledWorkday(day, calendar: model.workCalendar)
                ? model.workCalendar.nextDate(after: day, matching: DateComponents(weekday: 1), matchingPolicy: .nextTime)!
                : day
            let overtimeKey = WorkPlan.dayKey(overtimeDate, calendar: model.workCalendar)
            let ordinaryDays = model.businessPlan.regularWorkdays(year: parts[0], month: parts[1], calendar: model.workCalendar)
            for multiplier in [1.0, 2, 1.5] {
                try model.applyDayArrangement(.overtime, on: overtimeDate, multiplier: multiplier)
                #expect(model.currentMonthWorkdays == before)
                #expect(model.businessPlan.regularWorkdays(year: parts[0], month: parts[1], calendar: model.workCalendar) == ordinaryDays)
                var config = model.payroll.configuration
                config.isEnabled = false; config.taxYear = parts[0]; config.taxMonth = parts[1]
                let basis = model.chinaTimeValueBasis(configuration: config, multiplier: multiplier, isOvertime: true)
                #expect(basis.isOvertime && basis.ordinary == 13500)
                #expect(abs(basis.dailyTotal - 10000 / Double(before) * multiplier) < 0.000001)
                #expect(model.overtimeDates[overtimeKey] == multiplier)
                if overtimeKey == key {
                    #expect(!model.rateExplanation.contains("+"))
                    #expect(!model.rateExplanation.contains(model.currency.formatAmount(13500)))
                }
            }
        }
    }

}
