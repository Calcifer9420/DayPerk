import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimeComponentBasisTests {
    private func roundedTax(_ amount: Decimal) -> Double {
        var input = amount, rounded = Decimal()
        NSDecimalRound(&rounded, &input, 2, .plain)
        return NSDecimalNumber(decimal: rounded).doubleValue
    }

    private func configuration(month: Int = 1) -> PayrollDeductionConfiguration {
        var value = PayrollDeductionConfiguration()
        value.taxYear = 2026; value.taxMonth = month; value.employmentStartYear = 2026; value.employmentStartMonth = 1
        value.policy.pensionRate = 0; value.policy.medicalRate = 0; value.policy.unemploymentRate = 0
        value.policy.socialBaseMinimum = 0; value.policy.housingBaseMinimum = 0
        value.housingFundRate = 0
        return value
    }

    @Test func registeredOvertimeReplacesTheOrdinaryBudgetAndUsesOnlyBasicPay() {
        var config = configuration()
        config.includeAnnualBonus = true; config.annualBonusBase = 12000; config.annualBonusMonths = 1
        let ordinary = PayrollCalculator.trackingBasis(gross: 12000, configuration: config, includeHousingFund: false)
        #expect(ordinary.salary == 11790 && ordinary.bonus == 970)
        for (multiplier, expected, expectedTax) in [(1.0, 9700.0, 15.0), (2, 19400, 30), (1.75, 16975, 26.25), (0.5, 4850, 7.5)] {
            let basis = PayrollCalculator.timeValueBasis(ordinary: 13260, gross: 12000, overtimeGross: 500 * multiplier,
                                                        configuration: config, referenceWorkdays: 20)
            #expect(abs(basis.total - expected) < 0.000001)
            #expect(abs(basis.overtimeTax - expectedTax) < 0.000001)
            #expect(abs(basis.overtimeGross - 500 * multiplier) < 0.000001)
        }
        let regular = PayrollCalculator.timeValueBasis(ordinary: 13260, gross: 12000, overtimeGross: nil,
            configuration: config, referenceWorkdays: 20)
        let registeredOneTimes = PayrollCalculator.timeValueBasis(ordinary: 13260, gross: 12000, overtimeGross: 500,
            configuration: config, referenceWorkdays: 20)
        #expect(!regular.isOvertime && regular.total == 13260 && regular.dailyTotal == 663 && regular.overtimeGross == 0)
        #expect(registeredOneTimes.isOvertime && registeredOneTimes.dailyTotal == 485 && registeredOneTimes.total == 9700)
        config.isEnabled = false
        let untaxed = PayrollCalculator.timeValueBasis(ordinary: 13500, gross: 12000, overtimeGross: 1000, configuration: config, referenceWorkdays: 20)
        #expect(untaxed.total == 20000 && untaxed.overtimeTax == 0)
    }

    @Test func onlyTheSelectedMonthGetsThePremiumAndActualRecordsNeverOverrideTheSimulation() {
        var config = configuration(month: 12)
        let projected = PayrollCalculator.timeValueBasis(ordinary: 12345, gross: 12000, overtimeGross: 1000, configuration: config, referenceWorkdays: 20)
        #expect(projected.overtimeTax == 100 && projected.overtimeNet == 900 && projected.total == 18000)
        config.taxMonth = 3
        config.records = [PayrollIncomeRecord(year: 2026, month: 1, isSalary: true, income: 50000, paidTax: 2000, employeeDeductions: 0),
            PayrollIncomeRecord(year: 2026, month: 3, isSalary: true, income: 8000, paidTax: 80, employeeDeductions: 0)]
        let original = config.records
        let actual = PayrollCalculator.timeValueBasis(ordinary: 7777, gross: 12000, overtimeGross: 1000, configuration: config, referenceWorkdays: 20)
        #expect(actual.ordinary == 7777 && actual.overtimeNet == 900 && actual.overtimeTax == 100)
        #expect(config.records == original)
    }

    @Test func combinedBonusTaxChangesAreChargedToThePremiumWithoutMultiplyingTheBonus() {
        var config = configuration(month: 12)
        config.includeAnnualBonus = true; config.annualBonusBase = 120000; config.annualBonusMonths = 1
        config.annualBonusTaxMethod = .combined
        let ordinary = PayrollCalculator.trackingBasis(gross: 4500, configuration: config, includeHousingFund: false)
        #expect(ordinary.salary + ordinary.bonus == 13760)
        let basis = PayrollCalculator.timeValueBasis(ordinary: 13760, gross: 4500, overtimeGross: 450, configuration: config, referenceWorkdays: 20)
        #expect(basis.overtimeGross == 450 && basis.overtimeTax == 3.75 && basis.overtimeNet == 446.25)
        #expect(basis.total == 8925)
    }

    @Test func theWholeDailyOvertimePayDoesNotArtificiallyCrossTheMonthlyTaxBracket() {
        var config = configuration()
        let basis = PayrollCalculator.timeValueBasis(ordinary: 38950, gross: 40000, overtimeGross: 1000,
            configuration: config, referenceWorkdays: 20)
        #expect(basis.overtimeGross == 1000 && basis.overtimeTax == 30 && basis.overtimeNet == 970)
        #expect(basis.dailyTotal == 970 && basis.total == 19400)
        config.isEnabled = false
        let untaxed = PayrollCalculator.timeValueBasis(ordinary: 40000, gross: 40000, overtimeGross: 1000,
            configuration: config, referenceWorkdays: 20)
        #expect(untaxed.overtimeGross == 1000 && untaxed.overtimeTax == 0 && untaxed.overtimeNet == 1000)
        #expect(untaxed.dailyTotal == 1000)
        let noDays = PayrollCalculator.timeValueBasis(ordinary: 40000, gross: 40000, overtimeGross: 1000,
            configuration: config, referenceWorkdays: 0)
        #expect(noDays.overtimeGross == 0 && noDays.dailyTotal == 0)
    }

    @Test func theWholeTaxableOvertimeAmountUsesTheTaxBracketAfterOtherOvertimeInTheSameMonth() {
        var config = configuration()
        config.estimatedExtraIncomeByMonth[1] = 48000
        let original = config.estimatedExtraIncomeByMonth
        let rule = OvertimePayRule()
        let gross = rule.baseRatePerSecond(monthlyBasic: 100000, regularWorkdays: 23, referenceSeconds: 23400) * 23400 * 2
        let basis = PayrollCalculator.timeValueBasis(ordinary: 100800, gross: 100800, overtimeGross: gross,
            configuration: config, referenceWorkdays: 23)
        #expect(abs(gross - 100000 / 21.75 / 8 * 6.5 * 2) < 0.000001)
        #expect(abs(basis.overtimeTax - 1474.25) < 0.000001)
        #expect(abs(basis.overtimeNet - 5997.01) < 0.000001)
        #expect(abs(basis.dailyTotal - 5997.01) < 0.000001)
        #expect(config.estimatedExtraIncomeByMonth == original)
        config.isEnabled = false
        let untaxed = PayrollCalculator.timeValueBasis(ordinary: 100800, gross: 100800, overtimeGross: gross,
            configuration: config, referenceWorkdays: 23)
        #expect(untaxed.overtimeTax == 0 && abs(untaxed.dailyTotal - gross) < 0.000001)
        let zero = PayrollCalculator.timeValueBasis(ordinary: 100800, gross: 100800, overtimeGross: 0,
            configuration: config, referenceWorkdays: 23)
        #expect(zero.isOvertime && zero.total == 0 && zero.dailyTotal == 0)
    }

    @Test func virtualTaxCalculationsReuseTheOrdinaryContributionDeductions() throws {
        var policy = RegionalPayrollPolicy.custom
        policy.currency = "USD"
        policy.taxes[0].bands = [TaxBand(lower: 0, rate: 0.2)]
        policy.taxes[0].base = "gross - extraDeduction - own"
        policy.contributions = [ContributionRule(id: "own", name: "固定缴费", employeeRate: 0.1, employerRate: 0)]
        var input = RegionalPayInput(); input.amount = 1000; input.annualBonus = 1200
        let calculator = InternationalPayrollCalculator(), before = try calculator.estimate(input: input, policy: policy)
        input.amount = 2000
        let after = try calculator.estimate(input: input, policy: policy, frozenContributions: before.contributions)
        #expect(before.nationalTax == 2376 && after.nationalTax == 4776)
        #expect(after.employeeContributions == before.employeeContributions && after.employeeContributions == 1320)
        #expect(abs((after.cashNet - before.cashNet) / 12 - 800) < 0.000001)
        let sg = try #require(PayrollCatalog.bundled.policies.first { $0.id == "sg-singapore" })
        input.amount = 800; input.annualBonus = 0
        let cpf = try calculator.estimate(input: input, policy: sg)
        input.amount = 400
        #expect(try calculator.estimate(input: input, policy: sg).employeeContributions == 0)
        let lower = try calculator.estimate(input: input, policy: sg, frozenContributions: cpf.contributions)
        #expect(lower.employeeContributions == cpf.employeeContributions)
        input.amount = 9e11
        let high = try calculator.estimate(input: input, policy: policy)
        input.amount *= 99999
        #expect(throws: (any Error).self) { try calculator.estimate(input: input, policy: policy) }
        let virtual = try calculator.estimate(input: input, policy: policy, frozenContributions: high.contributions)
        #expect(virtual.cashNet.isFinite && virtual.cashNet > high.cashNet)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func foreignBonusAndBenefitsStayFixedAndAustralianPackagesExcludeEmployerSuper() throws {
        var policy = RegionalPayrollPolicy.custom
        policy.currency = "USD"
        policy.taxes[0].bands = [TaxBand(lower: 0, rate: 0.2)]
        policy.taxes[0].base = "gross - extraDeduction - own"
        policy.contributions = [ContributionRule(id: "own", name: "固定缴费", employeeRate: 0.1, employerRate: 0)]
        var input = RegionalPayInput(); input.amount = 1000; input.annualBonus = 1200
        let settings: [String: Any] = ["dayperkRegionalPolicy": try JSONEncoder().encode(policy),
            "dayperkRegionalPayInput": try JSONEncoder().encode(input), "payrollIncludeAnnualBonus": true,
            "dayperkWithdrawableBenefitsV2": try JSONEncoder().encode(["CUSTOM:USD": [WithdrawableBenefit(name: "固定提取", monthlyAmount: 50)]])]
        try OvertimeTimeValueTests().withIncomeModel(foreign: true, deduct: true, additionalPreferences: settings) { model, _ in
            let basis = try model.regionalTimeValueBasis(multiplier: 2, isOvertime: true)
            let days = model.currentMonthWorkdays, premium = 2000 / Double(days)
            let annualTaxBefore = roundedTax(Decimal(11880) * Decimal(string: "0.2")!)
            let annualTaxAfter = roundedTax((Decimal(11880) + Decimal(2000) / Decimal(days)) * Decimal(string: "0.2")!)
            let tax = annualTaxAfter - annualTaxBefore, net = premium - tax
            #expect(abs(basis.ordinary - 842) < 0.000001 && abs(basis.overtimeGross - premium) < 0.000001)
            #expect(abs(basis.overtimeTax - tax) < 0.000001 && abs(basis.overtimeNet - net) < 0.000001)
            #expect(abs(basis.total - net * Double(days)) < 0.000001)
        }
        var au = try #require(PayrollCatalog.bundled.policies.first { $0.country == .australia })
        au.timeZone = "UTC"
        input.amount = 11200; input.values["includesSuper"] = 1
        let auSettings: [String: Any] = ["dayperkPayrollRegion": PayrollRegion.australia.rawValue,
            "dayperkRegionalPolicy": try JSONEncoder().encode(au), "dayperkRegionalPayInput": try JSONEncoder().encode(input),
            "payrollIncludeAnnualBonus": true, "dayperkWithdrawableBenefitsV2": try JSONEncoder().encode(["AU:AUD": [WithdrawableBenefit(name: "固定提取", monthlyAmount: 50)]])]
        try OvertimeTimeValueTests().withIncomeModel(foreign: true, additionalPreferences: auSettings) { model, now in
            let basis = try model.regionalTimeValueBasis(multiplier: 2, isOvertime: true)
            #expect(abs(model.regionalMonthlyBasicGross - 10000) < 0.000001)
            #expect(abs(basis.ordinary - 10150) < 0.000001 && abs(basis.total - 20000) < 0.000001)
            let key = model.businessTodayKey
            try model.tracking.correctToday(seconds: model.tracking.plan.scheduledReferenceSeconds(for: key), at: now)
            try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
            #expect(abs(model.breakdown.overtimeGross - 20000 / Double(model.currentMonthWorkdays)) < 0.011)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func oneForeignDayOfOvertimeCrossesTheAnnualTaxBandOnlyOnceAndUsesThatDatesWorkdays() throws {
        var policy = RegionalPayrollPolicy.custom
        policy.currency = "USD"
        policy.taxes[0].bands = [TaxBand(lower: 0, rate: 0.1), TaxBand(lower: 120100, rate: 0.3)]
        var input = RegionalPayInput(); input.amount = 10000
        let settings: [String: Any] = ["dayperkRegionalPolicy": try JSONEncoder().encode(policy),
            "dayperkRegionalPayInput": try JSONEncoder().encode(input)]
        try OvertimeTimeValueTests().withIncomeModel(foreign: true, deduct: true, additionalPreferences: settings) { model, _ in
            for key in ["2026-01-15", "2026-02-15"] {
                let month = key.contains("-01-") ? 1 : 2
                let days = model.workdays(year: 2026, month: month)
                let premium = 20000 / Double(days)
                let decimalPremium = Decimal(20000) / Decimal(days)
                let annualTaxBefore = roundedTax(Decimal(120000) * Decimal(string: "0.1")!)
                let annualTaxAfter = roundedTax(Decimal(120100) * Decimal(string: "0.1")!
                    + (decimalPremium - 100) * Decimal(string: "0.3")!)
                let tax = annualTaxAfter - annualTaxBefore
                let basis = try model.regionalTimeValueBasis(multiplier: 2, isOvertime: true, for: key)
                #expect(basis.referenceWorkdays == days)
                #expect(abs(basis.ordinary - 9000) < 0.000001)
                #expect(abs(basis.overtimeGross - premium) < 0.000001)
                #expect(abs(basis.overtimeTax - tax) < 0.000001)
                #expect(abs(basis.overtimeNet - premium + tax) < 0.000001)
                #expect(abs(basis.dailyTotal - (premium - tax)) < 0.000001)
            }
        }
    }

    @Test func weightedCurrentDayMigratesOnceWhileUntouchedHistoryAndCurrenciesRemainFrozen() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 12))!
        let old = WorkDayTotal(id: "2026-12-05", seconds: 100, earned: 200, ratePerSecond: 1, expectedIncome: 800,
            overtimeMultiplier: 2, grossRatePerSecond: 1, referenceSeconds: 800, currencyCode: "CNY", settledAt: now, timeValueSeconds: 200)
        let today = WorkDayTotal(id: "2026-12-06", seconds: 100, earned: 205, manualAdjustment: 5, ratePerSecond: 1,
            currencyCode: "CNY", settledAt: now, timeValueSeconds: 200)
        var plan = WorkPlan(ratePerSecond: 1.5, overtimeDates: [today.id: 2], ratesIncludeOvertime: true)
        var state = WorkTrackingState(days: [old, today])
        state.reprice(using: plan, at: now, calendar: calendar)
        #expect(state.days[0] == old && state.days[1].seconds == 100 && state.days[1].timeValueSeconds == nil)
        #expect(state.days[1].earned == 155 && state.days[1].manualAdjustment == 5)
        let once = state
        state.reprice(using: plan, at: now, calendar: calendar)
        #expect(state == once)
        plan.dayRates[old.id] = 2
        state.reprice(using: plan, at: now, calendar: calendar, refreshHistory: true)
        #expect(state.days[0].timeValueSeconds == nil && state.days[0].earned == 200)
        var foreign = today; foreign.currencyCode = "USD"
        state = WorkTrackingState(days: [foreign])
        state.reprice(using: plan, at: now, calendar: calendar)
        #expect(state.days[0] == foreign)
        let restored = try JSONDecoder().decode(WorkTrackingState.self, from: JSONEncoder().encode(once))
        #expect(restored == once)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func theFirstRefreshFixesSettledTodaysOldGrossSnapshotWithoutChangingPastDays() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(), key = WorkPlan.dayKey(now, calendar: calendar), oldKey = WorkPlan.dayKey(now.addingTimeInterval(-86400), calendar: calendar)
        let old = WorkDayTotal(id: oldKey, seconds: 100, earned: 500, ratePerSecond: 5, expectedIncome: 800,
            overtimeMultiplier: 0, grossRatePerSecond: 2, referenceSeconds: 32400, currencyCode: "CNY", settledAt: now.addingTimeInterval(-86400))
        let current = WorkDayTotal(id: key, seconds: 100, overtimeSeconds: 100, earned: 200, ratePerSecond: 1,
            expectedIncome: 2000, overtimeMultiplier: 2, grossRatePerSecond: 2, referenceSeconds: 32400,
            currencyCode: "CNY", settledAt: now, timeValueSeconds: 200)
        let settings: [String: Any] = ["dayperkBaseSalary": 10000.0,
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "旧版迁移", monthlySalary: 12000, workdaysPerMonth: 22)),
            "dayperkWorkdayOverrides": try JSONEncoder().encode([key: true]), "dayperkOvertimeDates": try JSONEncoder().encode([key: 2.0]),
            "manualWorkTrackingV1": try JSONEncoder().encode(WorkTrackingState(days: [old, current]))]
        try OvertimeTimeValueTests().withIncomeModel(foreign: false, additionalPreferences: settings, updateWorkday: false) { model, _ in
            #expect(model.today.timeValueSeconds == nil && model.today.seconds == 100)
            let rate = model.dailyTimeValueRate(monthlyBasis: 10000, for: key)
            #expect(abs(model.breakdown.overtimeGross - PayrollCalculator.money(200 * rate)) < 0.011)
            #expect(model.tracking.state.days.first { $0.id == oldKey } == old)
        }
    }
}
