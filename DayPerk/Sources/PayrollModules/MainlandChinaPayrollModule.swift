import Foundation

struct MainlandChinaPayrollModule {
    var configuration: PayrollDeductionConfiguration
    func monthly(gross: Double) -> PayrollBreakdown {
        PayrollCalculator.calculate(grossMonthlyIncome: gross, configuration: configuration)
    }
}
