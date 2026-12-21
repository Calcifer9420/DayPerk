import Foundation
import Testing
@testable import DayPerk

struct AnnualBonusTaxTests {
    private func configuration(grossBonus: Double = 30_000) -> PayrollDeductionConfiguration {
        var value = PayrollDeductionConfiguration(taxMonth: 1, taxYear: 2026, includeAnnualBonus: true,
            annualBonusBase: grossBonus, annualBonusMonths: 1)
        value.policy.pensionRate = 0
        value.policy.medicalRate = 0
        value.policy.unemploymentRate = 0
        value.policy.personalMedicalFixed = 0
        value.housingFundRate = 0
        return value
    }

    @Test func combinedBonusUsesUnusedAnnualAllowanceEvenWithoutSalary() {
        var value = configuration(grossBonus: 10_000)
        value.annualBonusTaxMethod = .combined
        let lowSalary = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 4_000, configuration: value)
        #expect(lowSalary.separateTax == 300 && lowSalary.combinedTax == 0)
        let bonusOnly = PayrollCalculator.calculate(grossMonthlyIncome: 0, configuration: value)
        #expect(bonusOnly.annualBonusGross == 10_000 && bonusOnly.annualBonusTax == 0)
        #expect(bonusOnly.monthlyBonusAccrual == 833.33)
        value.employmentStartMonth = 10
        let lateHire = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 9_000, configuration: value)
        #expect(lateHire.combinedTax == 0)
    }

    @Test func selectionChangesOnlyBonusTaxAndRetainsTheSeparateTaxCliff() {
        var value = configuration(grossBonus: 36_001)
        let comparison = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 3_000, configuration: value)
        #expect(comparison.separateTax == 3_390.1)
        #expect(comparison.combinedTax == 360.03)
        let separate = PayrollCalculator.calculate(grossMonthlyIncome: 3_000, configuration: value)
        value.annualBonusTaxMethod = .combined
        let combined = PayrollCalculator.calculate(grossMonthlyIncome: 3_000, configuration: value)
        #expect(separate.annualBonusTax == 3_390.1 && combined.annualBonusTax == 360.03)
        #expect(combined.individualIncomeTax == separate.individualIncomeTax)
        #expect(combined.housingFund == separate.housingFund && combined.employeeSocialInsurance == separate.employeeSocialInsurance)
        #expect(combined.trackedMonthlyIncome == 3_000 + 2_970.08)
    }

    @Test func annualComparisonUsesRecordsBeforeTheCurrentEmployerAndDoesNotSubtractWithholdingAgain() {
        var value = configuration()
        value.employmentStartMonth = 7
        value.employmentStartYear = 2026
        value.monthlySpecialAdditionalDeduction = 1_000
        value.records = [
            PayrollIncomeRecord(year: 2026, month: 1, isSalary: true, income: 20_000, paidTax: 50,
                employeeDeductions: 1_000, specialAdditionalDeduction: 2_000, basicDeduction: 5_000, otherDeduction: 500),
            PayrollIncomeRecord(year: 2026, month: 4, isSalary: false, income: 10_000, paidTax: 2_000, employeeDeductions: 0),
            PayrollIncomeRecord(year: 2025, month: 1, isSalary: true, income: 900_000, paidTax: 100_000, employeeDeductions: 0)
        ]
        let original = value.records
        let comparison = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 10_000, configuration: value)
        #expect(comparison.combinedTax == 1_775)
        value.records[0].paidTax = 10_000
        #expect(PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 10_000, configuration: value) == comparison)
        #expect(original[0].paidTax == 50)
        value.taxMonth = 12
        #expect(PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 10_000, configuration: value) == comparison)
    }

    @Test func annualComparisonProjectsOnlyEmployedMonthsAndUsesOvertimeAndUnpaidLeave() {
        var value = configuration(grossBonus: 20_000)
        value.estimatedExtraIncomeByMonth = [12: 5_000]
        value.estimatedUnpaidLeaveByMonth = [11: 1_000]
        #expect(PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 7_000, configuration: value).combinedTax == 1_440)
        value.employmentStartYear = 2027
        #expect(PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 7_000, configuration: value).combinedTax == 0)
        value.employmentStartYear = 2025
        value.employmentStartMonth = 10
        #expect(PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 7_000, configuration: value).combinedTax == 1_440)
    }

    @Test func bonusAndSalaryNeverDisappearAfterThePublishedPolicyEnds() {
        var value = configuration()
        value.taxYear = 2028
        let comparison = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 10_000, configuration: value)
        #expect(comparison.separateTax == nil && comparison.selectedMethod == .combined)
        #expect(comparison.combinedTax == 3_000)
        let result = PayrollCalculator.calculate(grossMonthlyIncome: 10_000, configuration: value)
        #expect(result.annualBonusGross == 30_000 && result.annualBonusTax == 3_000)
        #expect(result.monthlyBonusAccrual == 2_250)
        #expect(value.annualBonusTaxMethod == .separate)
        value.includeAnnualBonus = false
        #expect(PayrollCalculator.calculate(grossMonthlyIncome: 10_000, configuration: value).annualBonusGross == 0)
    }

    @Test func disabledTaxDeductionsRetainGrossBonusInBothMethodsAndAfter2027() {
        for year in [2026, 2028] {
            for method in AnnualBonusTaxMethod.allCases {
                var value = configuration()
                value.taxYear = year
                value.annualBonusTaxMethod = method
                value.isEnabled = false
                let comparison = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: 20_000, configuration: value)
                let result = PayrollCalculator.calculate(grossMonthlyIncome: 20_000, configuration: value)
                #expect(comparison.selectedTax == 0 && comparison.combinedTax == 0)
                #expect(result.annualBonusGross == 30_000 && result.monthlyBonusAccrual == 2_500)
                #expect(result.netMonthlyIncome == 20_000)
            }
        }
    }

    @Test func invalidAmountsCannotProduceNegativeOrNonfiniteBonusResults() {
        for invalid in [Double.nan, .infinity, -.infinity, -100] {
            var value = configuration()
            value.annualBonusBase = invalid
            #expect(PayrollCalculator.annualBonusGross(for: value) == 0)
            value = configuration()
            value.annualBonusMonths = invalid
            #expect(PayrollCalculator.annualBonusGross(for: value) == 0)
            value = configuration()
            value.annualBonusTaxMethod = .combined
            let result = PayrollCalculator.calculate(grossMonthlyIncome: invalid, configuration: value)
            #expect([result.netMonthlyIncome, result.annualBonusGross, result.annualBonusTax, result.monthlyBonusAccrual]
                .allSatisfy { $0.isFinite && $0 >= 0 })
        }
    }

    @MainActor @Test func legacyPreferencesKeepSeparateTaxAndTheChoicePersistsAndReloads() throws {
        let name = "app.dayperk.tests.bonus-method." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = PayrollDeductionSettings(defaults: defaults)
        #expect(settings.annualBonusTaxMethod == .separate)
        #expect(defaults.object(forKey: "payrollAnnualBonusTaxMethod") == nil)
        settings.annualBonusTaxMethod = .combined
        #expect(PayrollDeductionSettings(defaults: defaults).configuration.annualBonusTaxMethod == .combined)
        defaults.set("separate", forKey: "payrollAnnualBonusTaxMethod")
        settings.reloadFromStorage()
        #expect(settings.annualBonusTaxMethod == .separate)
    }

    @MainActor @Test func backupRestoresTheChoiceAcceptsOlderArchivesAndRejectsAnUnknownMethod() throws {
        let name = "app.dayperk.tests.bonus-backup." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let legacy = try AppDataBackup.create(defaults: defaults, backgroundURL: image)
        defaults.set("combined", forKey: "payrollAnnualBonusTaxMethod")
        let selected = try AppDataBackup.create(defaults: defaults, backgroundURL: image)
        #expect(try AppDataBackup.validate(selected)["payrollAnnualBonusTaxMethod"] as? String == "combined")
        defaults.set("invalid", forKey: "payrollAnnualBonusTaxMethod")
        let corrupt = try AppDataBackup.create(defaults: defaults, backgroundURL: image)
        #expect(try AppDataBackup.inspect(corrupt).skipped == ["payrollAnnualBonusTaxMethod"])
        try AppDataBackup.restore(selected, defaults: defaults, domain: name, backgroundURL: image)
        #expect(PayrollDeductionSettings(defaults: defaults).annualBonusTaxMethod == .combined)
        try AppDataBackup.restore(legacy, defaults: defaults, domain: name, backgroundURL: image)
        #expect(PayrollDeductionSettings(defaults: defaults).annualBonusTaxMethod == .separate)
    }

    @Test func theSevenLanguagesExplainTheMethodAndThePolicyCutoff() throws {
        let keys = ["bonus.tax_method", "bonus.tax_method.separate", "bonus.tax_method.combined", "bonus.separate_tax",
                    "bonus.combined_tax", "bonus.selected_tax", "bonus.comparison_help", "bonus.policy_after_2027", "bonus.policy_through_2027"]
        for language in ["zh-Hans", "zh-Hant", "en", "ja", "ko", "de", "fr"] {
            let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: language + ".lproj"))
            let data = try Data(contentsOf: url)
            let values = try #require(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String])
            #expect(keys.allSatisfy { !(values[$0] ?? "").isEmpty })
            #expect(values["bonus.policy_after_2027"]?.contains("2028") == true)
        }
    }
}
