import AppKit
import Foundation

enum PanelLayoutMode: Hashable { case locked, details }

struct PanelMeasurement: Equatable {
    let mode: PanelLayoutMode
    let height: CGFloat
}

struct TimeValueBasis {
    var ordinary: Double
    var overtimeGross: Double = 0
    var overtimeTax: Double = 0
    var overtimeNet: Double = 0
    var referenceWorkdays: Int = 1
    var isOvertime = false
    var total: Double { max(0, isOvertime ? overtimeNet * Double(referenceWorkdays) : ordinary) }
    var dailyTotal: Double { referenceWorkdays > 0 ? total / Double(referenceWorkdays) : 0 }
}

struct WithdrawableBenefit: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name = ""
    var monthlyAmount: Double = 0
    var includeInRate = true
    var showInEstimate = true
    var usesHousingFundAmount = false
    var displayName: String { usesHousingFundAmount && name.isEmpty ? L10n.text("ui.housing_fund.397c8572") : name }
    var isConfigured: Bool { !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && monthlyAmount > 0 }

    enum CodingKeys: String, CodingKey { case id, name, monthlyAmount, includeInRate, showInEstimate, usesHousingFundAmount }
    init(id: String = UUID().uuidString, name: String = "", monthlyAmount: Double = 0,
         includeInRate: Bool = true, showInEstimate: Bool = true, usesHousingFundAmount: Bool = false) {
        self.id = id; self.name = name; self.monthlyAmount = monthlyAmount
        self.includeInRate = includeInRate; self.showInEstimate = showInEstimate
        self.usesHousingFundAmount = usesHousingFundAmount
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "legacy"
        name = try c.decode(String.self, forKey: .name)
        monthlyAmount = try c.decode(Double.self, forKey: .monthlyAmount)
        includeInRate = try c.decode(Bool.self, forKey: .includeInRate)
        showInEstimate = try c.decode(Bool.self, forKey: .showInEstimate)
        usesHousingFundAmount = try c.decodeIfPresent(Bool.self, forKey: .usesHousingFundAmount) ?? false
    }

    func validate() throws {
        guard monthlyAmount.isFinite, monthlyAmount >= 0, monthlyAmount <= 1_000_000_000,
              !id.isEmpty, id.count <= 100, name.count <= 80,
              monthlyAmount == 0 || usesHousingFundAmount || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DayPerkInputError(message: L10n.text("ui.enter_a_benefit_name_and_a_valid_no.cef26c0d"))
        }
    }

    static func validate(_ values: [Self], region: PayrollRegion) throws {
        guard values.count <= 50, Set(values.map(\.id)).count == values.count,
              values.filter(\.usesHousingFundAmount).count <= (region == .china ? 1 : 0) else {
            throw DayPerkInputError(message: L10n.text("benefits.invalid_list"))
        }
        for value in values { try value.validate() }
    }
}

extension DayPerkModel {
    func withdrawableBenefits(region: PayrollRegion, currency: String) -> [WithdrawableBenefit] {
        regional.withdrawableBenefits(region: region, currency: currency)
    }
    var withdrawableBenefits: [WithdrawableBenefit] { withdrawableBenefits(region: regional.region, currency: activeCurrencyCode) }
    var benefitForEstimate: Double {
        estimateBenefits.reduce(0) { $0 + $1.monthlyAmount }
    }
    var estimateBenefits: [WithdrawableBenefit] { withdrawableBenefits.filter { $0.isConfigured && $0.showInEstimate } }
    var takeHomeEstimateFormula: String {
        func money(_ amount: Double) -> String {
            WorkReportPresentation.money(currency.formatAmount(amount), showcase: privacy.isStatisticsShowcaseEnabled,
                unlocked: true, privacyEnabled: privacy.isPrivacyModeEnabled)
        }
        let net = configuredTakeHome
        guard benefitForEstimate > 0 else { return money(net) }
        let title = estimateBenefits.count == 1 ? estimateBenefits[0].displayName : L10n.text("benefits.title")
        return money(net) + " + " + title + " " + money(benefitForEstimate) + " = " + money(net + benefitForEstimate)
    }
    func chinaTrackingBasis(gross: Double, configuration: PayrollDeductionConfiguration) -> Double {
        let basis = PayrollCalculator.trackingBasis(gross: gross, configuration: configuration, includeHousingFund: false)
        let benefits = withdrawableBenefits(region: .china, currency: activeCurrencyCode)
        let original = basis.salary + basis.bonus + benefits.filter { $0.isConfigured && $0.includeInRate }.reduce(0) { $0 + $1.monthlyAmount }
        guard activePayrollTemplate?.program.rules.isEmpty == false else { return original }
        if activePayrollTemplate?.calculationMode == "rules" {
            return (try? ruleAdjustedAmounts(gross: gross, net: gross, basis: gross + benefits.filter { $0.isConfigured && $0.includeInRate }.reduce(0) { $0 + $1.monthlyAmount }, tax: 0, contributions: 0).timeValue) ?? 0
        }
        let raw = MainlandChinaPayrollModule(configuration: configuration).monthly(gross: gross)
        return (try? ruleAdjustedAmounts(gross: gross, net: raw.netMonthlyIncome, basis: original, tax: raw.individualIncomeTax, contributions: raw.employeeSocialInsurance + raw.housingFund).timeValue) ?? 0
    }
    var overtimePayRule: OvertimePayRule {
        let saved = overtimePayRules[overtimePayRuleKey(currency: activeCurrencyCode)]
        if let saved, (try? saved.validate()) != nil { return saved }
        return OvertimePayRule(basis: usesChinaPayroll ? .fixedDays : .monthlyWorkdays)
    }

    var overtimePayRules: [String: OvertimePayRule] {
        UserDataStore.shared.data(forKey: OvertimePayRule.storageKey)
            .flatMap { try? JSONDecoder().decode([String: OvertimePayRule].self, from: $0) } ?? [:]
    }

    func overtimePayRuleKey(currency: String) -> String { regional.region.rawValue + ":" + currency }

    func overtimeRulesData(saving rule: OvertimePayRule, currency: String) throws -> Data {
        var rules = overtimePayRules
        rules[overtimePayRuleKey(currency: currency)] = rule
        try OvertimePayRule.validateDictionary(rules)
        return try JSONEncoder().encode(rules)
    }

    func overtimeBaseRate(for key: String) -> Double {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return 0 }
        return overtimePayRule.baseRatePerSecond(monthlyBasic: usesChinaPayroll ? baseSalary : regionalMonthlyBasicGross,
            regularWorkdays: workdays(year: parts[0], month: parts[1]),
            referenceSeconds: Double(configuration.referenceMinutes(for: key)) * 60)
    }

    func chinaTimeValueBasis(configuration: PayrollDeductionConfiguration, multiplier: Double, isOvertime: Bool = false,
                             for key: String? = nil) -> TimeValueBasis {
        let day = key ?? businessTodayKey
        var ordinaryConfig = configuration
        ordinaryConfig.estimatedExtraIncomeByMonth[ordinaryConfig.taxMonth] = nil
        var result = PayrollCalculator.timeValueBasis(ordinary: chinaTrackingBasis(gross: profile.monthlySalary, configuration: ordinaryConfig),
            gross: profile.monthlySalary,
            overtimeGross: isOvertime ? overtimeBaseRate(for: day) * Double(self.configuration.referenceMinutes(for: day)) * 60 * multiplier : nil,
            configuration: configuration, referenceWorkdays: max(1, workdays(year: configuration.taxYear, month: configuration.taxMonth)))
        if isOvertime, activePayrollTemplate?.program.rules.isEmpty == false {
            let raw = MainlandChinaPayrollModule(configuration: ordinaryConfig).monthly(gross: profile.monthlySalary)
            let custom = activePayrollTemplate?.calculationMode == "rules"
            let net = custom ? profile.monthlySalary : raw.netMonthlyIncome
            let contributions = custom ? 0 : raw.employeeSocialInsurance + raw.housingFund
            let tax = custom ? 0 : raw.individualIncomeTax
            let overtimeNet = custom ? result.overtimeGross : result.overtimeNet
            let overtimeTax = custom ? 0 : result.overtimeTax
            if let before = try? ruleAdjustedAmounts(gross: profile.monthlySalary, net: net, basis: net, for: day, tax: tax, contributions: contributions),
               let after = try? ruleAdjustedAmounts(gross: profile.monthlySalary + result.overtimeGross, net: net + overtimeNet, basis: net + overtimeNet, for: day, tax: tax + overtimeTax, contributions: contributions) {
                result.overtimeGross = after.gross - before.gross
                result.overtimeNet = configuration.isEnabled ? after.cash - before.cash : result.overtimeGross
                result.overtimeTax = result.overtimeGross - result.overtimeNet
            } else { result.overtimeNet = 0 }
        }
        return result
    }
    func updateBenefitOptions(id: String, includeInRate: Bool? = nil, showInEstimate: Bool? = nil) {
        var values = withdrawableBenefits
        guard let i = values.firstIndex(where: { $0.id == id }) else { return }
        if let includeInRate { values[i].includeInRate = includeInRate }
        if let showInEstimate { values[i].showInEstimate = showInEstimate }
        do { try saveBenefits(values, region: regional.region, currency: activeCurrencyCode); actionError = nil }
        catch { actionError = error.localizedDescription }
    }
    var panelLayoutMode: PanelLayoutMode {
        access.isDataLocked ? .locked : .details
    }
    var measuredPanelHeight: CGFloat? {
        panelMeasurement?.mode == panelLayoutMode ? panelMeasurement?.height : nil
    }
    var preferredPanelHeight: CGFloat {
        measuredPanelHeight ?? (access.isDataLocked ? 560 : 636)
    }
    func recordPanelMeasurement(_ measurement: PanelMeasurement) {
        guard measurement.mode == panelLayoutMode, measurement.height.isFinite, measurement.height >= 100,
              measurement != panelMeasurement else { return }
        panelMeasurement = measurement
    }
    func updateBenefitOptions(includeInRate: Bool? = nil, showInEstimate: Bool? = nil) {
        guard let first = withdrawableBenefits.first else { return }
        updateBenefitOptions(id: first.id, includeInRate: includeInRate, showInEstimate: showInEstimate)
    }
}

extension RegionalPayEstimate {
    func monthlyTimeValueBasis(deduct: Bool, benefit: WithdrawableBenefit) -> Double {
        monthlyTimeValueBasis(deduct: deduct, benefits: [benefit])
    }
    func monthlyTimeValueBasis(deduct: Bool, benefits: [WithdrawableBenefit]) -> Double {
        (deduct ? cashNet : annualGross) / 12 + benefits.filter { $0.isConfigured && $0.includeInRate }.reduce(0) { $0 + $1.monthlyAmount }
    }
}
