import Foundation
import Testing
@testable import DayPerk

struct CityPayrollPolicyRefreshTests {
    private var configuration: DayPerkConfiguration {
        DayPerkConfiguration(baseSalary: 10_000, housingAllowance: 500, workdaysPerMonth: 22,
            startTime: Date.createTime(hour: 9, minute: 0), endTime: Date.createTime(hour: 18, minute: 0),
            weekdays: [.monday, .tuesday, .wednesday, .thursday, .friday], overtimeMultiplier: 1,
            dateOverrides: [:], currency: .cny, payroll: PayrollDeductionConfiguration(), followsCurrentMonth: true)
    }

    @Test func citySelectionReplacesEveryRegionalBaseInsteadOfInheritingThePreviousCity() throws {
        var original = configuration
        original.payroll.policy.housingBaseMinimum = 99
        original.payroll.policy.housingBaseMaximum = 999
        original.payroll.policy.unemploymentBaseMinimum = 88
        original.payroll.policy.unemploymentBaseMaximum = 888
        let expected: [String: [Double]] = [
            "beijing": [2540, 36348, 7270, 36348],
            "shanghai": [2740, 37731, 7546, 37731],
            "guangzhou": [2680, 41697, 2680, 42933],
            "shenzhen": [2520, 48471, 2700, 48471],
            "hangzhou": [2660, 42151, 5122, 25611],
            "nanjing": [2660, 42400, 5025, 25127],
            "suzhou": [5025, 40600, 5025, 25127]
        ]
        for city in CityPayrollTemplates.all {
            let selected = city.applying(to: original), policy = selected.payroll.policy
            let bases = try #require(expected[city.id])
            #expect(policy.housingBaseMinimum == bases[0] && policy.housingBaseMaximum == bases[1])
            #expect(policy.unemploymentBaseMinimum == bases[2] && policy.unemploymentBaseMaximum == bases[3])
            #expect(selected.baseSalary == original.baseSalary && selected.housingAllowance == original.housingAllowance)
            #expect(selected.payroll.contributionBase == original.payroll.contributionBase)
            try DayPerkModel.validate(selected)
        }
    }

    @Test func southernUnemploymentUsesItsOwnFloorAndCap() throws {
        for (id, minimum, maximum) in [("guangzhou", 2680.0, 42933.0), ("shenzhen", 2700.0, 48471.0)] {
            let city = try #require(CityPayrollTemplates.all.first { $0.id == id })
            var payroll = city.applying(to: configuration).payroll
            payroll.isEnabled = true
            payroll.taxYear = 2026; payroll.taxMonth = 12
            payroll.contributionBase = 1000
            let low = PayrollCalculator.calculate(grossMonthlyIncome: 10_000, configuration: payroll)
            #expect(low.unemploymentInsurance == PayrollCalculator.money(minimum * 0.002))
            payroll.contributionBase = 100_000
            let high = PayrollCalculator.calculate(grossMonthlyIncome: 100_000, configuration: payroll)
            #expect(high.unemploymentInsurance == PayrollCalculator.money(maximum * 0.002))
        }
    }

    @Test func estimatedRatesAndEmployeeGroupsRemainExplicit() throws {
        let hangzhou = try #require(CityPayrollTemplates.all.first { $0.id == "hangzhou" })
        #expect(hangzhou.values["employerUnemployment"] == 1.5 && hangzhou.values["unemployment"] == 0.5)
        #expect(hangzhou.pending.contains("2026经办费率未直接核定"))
        let shenzhen = try #require(CityPayrollTemplates.all.first { $0.id == "shenzhen" })
        #expect(shenzhen.note.contains("存量职工") && shenzhen.note.contains("新参加工作或新调入"))
        #expect(shenzhen.pending.contains("测算"))
        for id in ["beijing", "shanghai", "hangzhou"] {
            let policy = try #require(CityPayrollTemplates.all.first { $0.id == id }).applying(to: configuration).payroll.policy
            #expect(policy.medicalIncludesMaternity == true)
        }
    }

    @Test func expiredHistoricalSourcesRemainExplicitAndCurrentHousingGuidanceIsTraceable() throws {
        for id in ["guangzhou", "shenzhen"] {
            let city = try #require(CityPayrollTemplates.all.first { $0.id == id })
            #expect(city.pending.contains("2021") && city.pending.contains("5年") && city.pending.contains("现行"))
        }
        let guangzhou = try #require(CityPayrollTemplates.all.first { $0.id == "guangzhou" })
        #expect(guangzhou.sources.contains { $0.url == "https://www.gz.gov.cn/gzzcwjk/gzdata/content/post_10983431.html" })
    }

    @Test func loadingStoredCustomPolicyAndConfirmedPayrollNeverAppliesANewTemplate() throws {
        let suite = "app.dayperk.tests.city-policy-" + UUID().uuidString
        let preferences = try #require(TemporaryTestDefaults(domain: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        var policy = PayrollPolicy()
        policy.cityTemplateID = "hangzhou"
        policy.medicalIncludesMaternity = true
        policy.employerUnemploymentRate = 0.007
        policy.unemploymentRate = 0.003
        policy.housingBaseMinimum = 3000
        let record = PayrollIncomeRecord(year: 2026, month: 11, isSalary: true, income: 10_000,
            paidTax: 200, employeeDeductions: 1000, deductionsConfirmed: true, housingFundConfirmed: true)
        let encodedPolicy = try JSONEncoder().encode(policy)
        let encodedRecords = try JSONEncoder().encode([record])
        preferences.set(encodedPolicy, forKey: "payrollPolicyV1")
        preferences.set(encodedRecords, forKey: "payrollIncomeRecords")
        let settings = PayrollDeductionSettings(defaults: preferences)
        #expect(settings.policy == policy && settings.records == [record])
        #expect(preferences.data(forKey: "payrollPolicyV1") == encodedPolicy)
        #expect(preferences.data(forKey: "payrollIncomeRecords") == encodedRecords)
    }
}
