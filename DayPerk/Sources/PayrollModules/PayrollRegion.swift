import Combine
import Foundation

enum PayrollRegion: String, CaseIterable, Codable, Identifiable {
    case china = "CN", hongKong = "HK", macau = "MO", singapore = "SG", australia = "AU", unitedStates = "US", canada = "CA", unitedKingdom = "GB", japan = "JP", southKorea = "KR", newZealand = "NZ", germany = "DE", france = "FR", netherlands = "NL", spain = "ES", italy = "IT", malaysia = "MY", thailand = "TH", vietnam = "VN", philippines = "PH", indonesia = "ID", custom = "CUSTOM"
    var id: String { rawValue }
    var name: String { L10n.text("payroll.region." + rawValue) }
    var currencyCode: String {
        [Self.china: "CNY", .hongKong: "HKD", .macau: "MOP", .singapore: "SGD", .australia: "AUD", .unitedStates: "USD", .canada: "CAD", .unitedKingdom: "GBP", .japan: "JPY", .southKorea: "KRW", .newZealand: "NZD", .germany: "EUR", .france: "EUR", .netherlands: "EUR", .spain: "EUR", .italy: "EUR", .malaysia: "MYR", .thailand: "THB", .vietnam: "VND", .philippines: "PHP", .indonesia: "IDR", .custom: "EUR"][self]!
    }
}

enum PayFrequency: String, Codable, CaseIterable, Identifiable {
    case hourly = "Hourly", weekly = "Weekly", fortnightly = "Every two weeks", semimonthly = "Twice a month", monthly = "Monthly", annual = "Annual"
    var id: String { rawValue }
    func periods(hoursPerWeek: Double) -> Double {
        switch self {
        case .hourly: return 52 * hoursPerWeek
        case .weekly: return 52
        case .fortnightly: return 26
        case .semimonthly: return 24
        case .monthly: return 12
        case .annual: return 1
        }
    }
}

enum PayrollEmploymentKind: String, Codable, CaseIterable, Identifiable {
    case employee = "Employee", domesticWorker = "Migrant domestic worker", selfEmployed = "Self-employed"
    var id: String { rawValue }
}

struct PolicySource: Codable, Equatable, Identifiable {
    var title: String
    var url: String
    var id: String { url }
}

extension RegionalPayrollPolicy {
    func refreshedFromCatalog(_ catalog: PayrollCatalog = .bundled, on date: Date = Date()) -> Self {
        let today = WorkPlan.dayKey(date, calendar: Calendar(identifier: .gregorian))
        return catalog.policy(id: id, on: today) ?? self
    }
    func isOutdated(on dayKey: String) -> Bool { country != .custom && !validThrough.isEmpty && dayKey > validThrough }
    var withheldTaxCollection: Bool { taxes.allSatisfy(\.withheld) }
}

struct RegionalPayrollPolicy: Codable, Equatable, Identifiable {
    var id: String
    var country: PayrollRegion
    var city: String
    var subdivision: String
    var subdivisionName = ""
    var currency: String
    var timeZone: String
    var taxYear: Int
    var taxYearStartMonth: Int = 1
    var taxYearStartDay: Int = 1
    var validFrom: String
    var validThrough: String
    var sources: [PolicySource]
    var assumptions: [String]
    var unverified: [String] = []
    var employmentKind: PayrollEmploymentKind?
    var jurisdictionIDs: [String] = []
    var regularFormula: String?
    var values: [String: Double] = [:]
    var functions: [String: PayrollFunction] = [:]
    var inputs: [PayrollPersonalInput] = []
    var deductions: [PayrollDeductionRule] = []
    var contributions: [ContributionRule] = []
    var taxes: [TaxLayer] = []
    var effectiveEmploymentKind: PayrollEmploymentKind { employmentKind ?? .employee }

    static let customDeductionInput = "extraDeduction"
    static var custom: Self {
        Self(id: "custom", country: .custom, city: "Custom", subdivision: "", currency: "EUR", timeZone: TimeZone.current.identifier,
             taxYear: Calendar(identifier: .gregorian).component(.year, from: Date()), validFrom: "", validThrough: "", sources: [], assumptions: [],
             inputs: [PayrollPersonalInput(id: customDeductionInput, kind: .amount, defaultValue: 0)],
             taxes: [TaxLayer(id: "incomeTax", name: "ui.income_tax.de2ae4a1", base: "gross - " + customDeductionInput, bands: [TaxBand(lower: 0, rate: 0)])])
    }

    static let reservedNames: Set<String> = ["base", "taxable", "bandTax", "tax", "allowance", "subject", "rate", "package", "regular", "bonus", "gross", "periods", "x"]

    var declaredNames: [String] {
        Array(values.keys) + Array(functions.keys) + inputs.map(\.id) + deductions.flatMap { [$0.id, $0.id + "_employer"] }
            + contributions.flatMap { [$0.id, $0.id + "_employer"] } + taxes.flatMap { [$0.id, $0.id + "_taxable", $0.id + "_base"] }
    }

    func validate() throws {
        let invalid = DayPerkInputError(message: L10n.text("ui.invalid_payroll_configuration.5fb47440"))
        var numbers = Array(values.values)
        numbers += taxes.flatMap { [$0.allowance] + ($0.allowanceByStatus.map { Array($0.values) } ?? []) }
        for rule in contributions {
            numbers += [rule.employeeRate, rule.employerRate] + [rule.bonusCeiling, rule.annualCeiling, rule.minimumBase, rule.ceiling, rule.floor, rule.threshold,
                rule.employeeFixed, rule.employerFixed, rule.employeeCap, rule.employerCap].compactMap { $0 }
            numbers += (rule.ageTiers ?? []).flatMap { [$0.fromAge, $0.employeeRate, $0.employerRate] }
            numbers += (rule.standardBase ?? []).flatMap { [$0.lower, $0.value] }
            numbers += (rule.amountTable ?? []).flatMap { [$0.lower, $0.employee, $0.employer] }
        }
        numbers += inputs.compactMap { $0.defaultValue }
        guard numbers.allSatisfy({ $0.isFinite && $0 >= 0 && $0 < 1e15 }), TimeZone(identifier: timeZone) != nil,
              currency.count == 3, SupportedCurrency(rawValue: currency) != nil,
              sources.allSatisfy({ URL(string: $0.url)?.scheme == "https" }),
              !id.isEmpty, taxes.count <= 40, contributions.count <= 60, deductions.count <= 40, inputs.count <= 60, functions.count <= 40, values.count <= 400,
              (2020 ... 2100).contains(taxYear), (1 ... 12).contains(taxYearStartMonth), (1 ... 31).contains(taxYearStartDay) else { throw invalid }
        let names = declaredNames
        guard Set(names).count == names.count, names.allSatisfy({ PayrollRuleProgram.validID($0) && !Self.reservedNames.contains($0) && PayrollExpression.functions[$0] == nil }) else { throw invalid }
        for spec in inputs where spec.kind == .choice {
            guard !spec.options.isEmpty, Set(spec.options).count == spec.options.count, spec.required || spec.defaultChoice.map(spec.options.contains) == true,
                  spec.options.allSatisfy({ PayrollRuleProgram.validID(spec.id + "_" + $0) }) else { throw invalid }
        }
        for bands in taxes.flatMap({ [$0.bands] + ($0.bandsByStatus.map { Array($0.values) } ?? []) }) {
            guard bands.count <= 40, bands.allSatisfy({ $0.rate.isFinite && $0.lower.isFinite && $0.lower >= 0 && (0 ... 1).contains($0.rate) }),
                  bands.map(\.lower) == bands.map(\.lower).sorted(), Set(bands.map(\.lower)).count == bands.count else {
                throw DayPerkInputError(message: L10n.text("ui.tax_bands_must_be_ordered_and_rates.c1de98c3"))
            }
        }
        guard contributions.allSatisfy({ $0.employeeRate <= 1 && $0.employerRate <= 1 && ($0.ceiling ?? .greatestFiniteMagnitude) >= ($0.minimumBase ?? 0) }) else {
            throw DayPerkInputError(message: L10n.text("ui.contribution_rates_or_limits_are_in.90d75771"))
        }
        let evaluator = StatutoryFormulaEvaluator(functions: functions)
        var formulas = [regularFormula].compactMap { $0 } + functions.values.map(\.expression)
        formulas += deductions.flatMap { [$0.amount, $0.employer, $0.condition].compactMap { $0 } }
        formulas += contributions.flatMap { [$0.base, $0.condition, $0.employeeRateFormula, $0.employerRateFormula, $0.employeeFormula, $0.employerFormula].compactMap { $0 } }
        formulas += taxes.flatMap { [$0.base, $0.allowanceFormula, $0.taxableFormula, $0.formula, $0.credit, $0.condition].compactMap { $0 } }
        for formula in formulas { _ = try evaluator.parse(formula) }
    }
}

struct RegionalPayInput: Codable, Equatable {
    var amount: Double = 0
    var frequency: PayFrequency = .monthly
    var hoursPerWeek: Double = 40
    var annualBonus: Double = 0
    var values: [String: Double] = [:]
    var choices: [String: String] = [:]
    var annualBase: Double { amount * frequency.periods(hoursPerWeek: hoursPerWeek) }
    var age: Double {
        get { values["age"] ?? 35 }
        set { values["age"] = newValue }
    }
    var isTaxResident: Bool { (values["resident"] ?? 1) != 0 }

    func validate(limit: Double = 1e12) throws {
        guard amount.isFinite, amount >= 0, amount < limit,
              [annualBonus, hoursPerWeek].allSatisfy({ $0.isFinite && $0 >= 0 && $0 < 1e12 }), hoursPerWeek <= 168,
              values.count <= 80, choices.count <= 80, values.values.allSatisfy({ $0.isFinite && abs($0) < 1e12 }),
              (0 ... 120).contains(age) else { throw DayPerkInputError(message: L10n.text("ui.invalid_payroll_input.99b18220")) }
    }

    func adapted(to policy: RegionalPayrollPolicy) -> Self {
        var copy = self
        for spec in policy.inputs where spec.kind == .choice {
            if let value = copy.choices[spec.id], !spec.options.contains(value) { copy.choices[spec.id] = nil }
        }
        return copy
    }
}

enum PayrollLineKind: String, Codable {
    case deduction, contribution
}

struct PayrollAmountLine: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var employee: Double
    var employer: Double
    var kind: PayrollLineKind = .contribution
}

struct PayrollTaxLine: Identifiable, Equatable {
    var id: String
    var name: String
    var level: TaxLevel
    var amount: Double
    var withheld: Bool
}

struct RegionalPayEstimate {
    var annualGross: Double
    var deductions: [PayrollAmountLine] = []
    var contributions: [PayrollAmountLine]
    var taxes: [PayrollTaxLine] = []
    var withheldTax: Double { taxes.filter(\.withheld).reduce(0) { $0 + $1.amount } }
    var setAsideTax: Double { taxes.filter { !$0.withheld }.reduce(0) { $0 + $1.amount } }
    var annualTax: Double { withheldTax + setAsideTax }
    var employeeDeductions: Double { deductions.reduce(0) { $0 + $1.employee } }
    var employeeContributions: Double { contributions.reduce(0) { $0 + $1.employee } }
    var employerContributions: Double { (contributions + deductions).reduce(0) { $0 + $1.employer } }
    var paycheckNet: Double { max(0, annualGross - withheldTax - employeeContributions - employeeDeductions) }
    var cashNet: Double { max(0, paycheckNet - setAsideTax) }
    var frozenLines: [PayrollAmountLine] { deductions + contributions }
}

final class RegionalPayrollSettings: ObservableObject {
    @Published private(set) var region: PayrollRegion
    @Published private(set) var input: RegionalPayInput
    @Published private(set) var selectedPolicy: RegionalPayrollPolicy
    @Published private(set) var benefits: [String: WithdrawableBenefit]
    @Published private(set) var benefitLists: [String: [WithdrawableBenefit]]
    private(set) var benefitStorageError: Error?
    @Published private(set) var timeZoneID: String
    @Published private(set) var manualCalendars: [String: [String: Bool]]
    private let defaults: any UserDataPreferences

    init(defaults: any UserDataPreferences = UserDataStore.shared) {
        self.defaults = defaults
        region = PayrollRegion(rawValue: defaults.string(forKey: "dayperkPayrollRegion") ?? "CN") ?? .china
        input = defaults.data(forKey: "dayperkRegionalPayInput").flatMap { try? JSONDecoder().decode(RegionalPayInput.self, from: $0) } ?? RegionalPayInput()
        selectedPolicy = (defaults.data(forKey: "dayperkRegionalPolicy").flatMap { try? JSONDecoder().decode(RegionalPayrollPolicy.self, from: $0) } ?? .custom).refreshedFromCatalog()
        manualCalendars = defaults.data(forKey: "dayperkRegionalDateOverrides").flatMap { try? JSONDecoder().decode([String: [String: Bool]].self, from: $0) } ?? [:]
        benefits = defaults.data(forKey: "dayperkWithdrawableBenefits").flatMap { try? JSONDecoder().decode([String: WithdrawableBenefit].self, from: $0) } ?? [:]
        benefitLists = [:]
        if let data = defaults.data(forKey: "dayperkWithdrawableBenefitsV2") {
            do {
                let values = try JSONDecoder().decode([String: [WithdrawableBenefit]].self, from: data)
                for (key, list) in values {
                    guard let raw = key.split(separator: ":").first, let country = PayrollRegion(rawValue: String(raw)) else {
                        throw CocoaError(.propertyListReadCorrupt)
                    }
                    try WithdrawableBenefit.validate(list, region: country)
                }
                benefitLists = values
            } catch { benefitStorageError = error }
        }
        timeZoneID = defaults.string(forKey: "dayperkWorkTimeZone") ?? TimeZone.current.identifier
    }

    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        c.firstWeekday = 2
        return c
    }

    func reloadSelectedPolicy() {
        region = PayrollRegion(rawValue: defaults.string(forKey: "dayperkPayrollRegion") ?? "CN") ?? .china
        input = defaults.data(forKey: "dayperkRegionalPayInput").flatMap { try? JSONDecoder().decode(RegionalPayInput.self, from: $0) } ?? RegionalPayInput()
        selectedPolicy = (defaults.data(forKey: "dayperkRegionalPolicy").flatMap { try? JSONDecoder().decode(RegionalPayrollPolicy.self, from: $0) } ?? .custom).refreshedFromCatalog()
        timeZoneID = defaults.string(forKey: "dayperkWorkTimeZone") ?? "Asia/Shanghai"
    }

    static func benefitKey(region: PayrollRegion, currency: String) -> String { region.rawValue + ":" + currency }
    func benefit(region: PayrollRegion, currency: String) -> WithdrawableBenefit {
        let value = benefits[Self.benefitKey(region: region, currency: currency)] ?? WithdrawableBenefit()
        return (try? value.validate()) != nil ? value : WithdrawableBenefit()
    }
    var benefit: WithdrawableBenefit { benefit(region: region, currency: selectedPolicy.currency) }
    func saveBenefit(_ value: WithdrawableBenefit) throws {
        try value.validate()
        let currency = selectedPolicy.currency
        var list = withdrawableBenefits(region: region, currency: currency)
        if let i = list.firstIndex(where: { !$0.usesHousingFundAmount }) { list[i] = value }
        else { list.append(value) }
        try saveBenefits(list, region: region, currency: currency)
    }
    func withdrawableBenefits(region: PayrollRegion, currency: String) -> [WithdrawableBenefit] {
        let key = Self.benefitKey(region: region, currency: currency)
        if let saved = benefitLists[key] { return saved }
        var values: [WithdrawableBenefit] = []
        if let legacy = benefits[key], legacy.isConfigured, (try? legacy.validate()) != nil { values.append(legacy) }
        return values
    }

    func migrateHousingFundIncome(monthlyAmount: Double, currency: String) throws {
        let key = Self.benefitKey(region: .china, currency: currency)
        var values = withdrawableBenefits(region: .china, currency: currency)
        if benefitLists[key] == nil,
           defaults.bool(forKey: "includeHousingFundInRate") || defaults.bool(forKey: "includeHousingFundInEstimate") {
            values.insert(WithdrawableBenefit(id: "housing-fund",
                includeInRate: defaults.bool(forKey: "includeHousingFundInRate"),
                showInEstimate: defaults.bool(forKey: "includeHousingFundInEstimate"), usesHousingFundAmount: true), at: 0)
        }
        guard values.contains(where: \.usesHousingFundAmount) else { return }
        values = values.map { item in
            guard item.usesHousingFundAmount else { return item }
            var fixed = item
            fixed.monthlyAmount = monthlyAmount
            if fixed.name.isEmpty { fixed.name = L10n.text("ui.housing_fund_employee_employer.d802d0be") }
            fixed.usesHousingFundAmount = false
            return fixed
        }
        try saveBenefits(values, region: .china, currency: currency)
    }
    func saveBenefits(_ values: [WithdrawableBenefit], region: PayrollRegion, currency: String) throws {
        if let benefitStorageError { throw benefitStorageError }
        guard currency.count == 3, currency.allSatisfy(\.isUppercase) else { throw CocoaError(.validationMissingMandatoryProperty) }
        try WithdrawableBenefit.validate(values, region: region)
        let key = Self.benefitKey(region: region, currency: currency)
        var next = benefitLists, legacy = benefits
        next[key] = values
        legacy[key] = values.first { !$0.usesHousingFundAmount } ?? WithdrawableBenefit(id: "legacy")
        let changes: [String: Any] = ["dayperkWithdrawableBenefitsV2": try JSONEncoder().encode(next),
            "dayperkWithdrawableBenefits": try JSONEncoder().encode(legacy)]
        try defaults.persist(changes)
        benefitLists = next; benefits = legacy
    }

    var calendarKey: String { region.rawValue + ":" + selectedPolicy.subdivision }
    var manualOverrides: [String: Bool] { manualCalendars[calendarKey] ?? [:] }
    func updateOverrides(_ value: [String: Bool], persist: Bool = true) {
        manualCalendars[calendarKey] = value
        if persist { defaults.set(try? JSONEncoder().encode(manualCalendars), forKey: "dayperkRegionalDateOverrides") }
    }

    func save(region: PayrollRegion, input: RegionalPayInput, policy: RegionalPayrollPolicy, timeZoneID: String) throws {
        try policy.validate()
        try input.validate()
        guard TimeZone(identifier: timeZoneID) != nil, region == .china || policy.country == region else { throw DayPerkInputError(message: L10n.text("ui.invalid_payroll_input_or_time_zone.1e7fd3fe")) }
        let encodedInput = try JSONEncoder().encode(input), encodedPolicy = try JSONEncoder().encode(policy)
        try defaults.persist(["dayperkRegionalPayInput": encodedInput, "dayperkRegionalPolicy": encodedPolicy,
                              "dayperkPayrollRegion": region.rawValue, "dayperkWorkTimeZone": timeZoneID])
        self.region = region; self.input = input; selectedPolicy = policy; self.timeZoneID = timeZoneID
    }
}


private struct LegacyContributionRule: Decodable {
    var id: String
    var name: String
    var employeeRate: Double
    var employerRate: Double
    var floor: Double?
    var ceiling: Double?
    var deductibleShare: Double?
    var employeeMonthlyAmount: Double?
    var employerMonthlyAmount: Double?
}

private enum LegacyPolicyKeys: String, CodingKey {
    case taxBands, taxAllowance, regionalBands, regionalAllowance, contributions
}

extension RegionalPayrollPolicy {
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(String.self, forKey: .id)
        country = PayrollRegion(rawValue: try v.decode(String.self, forKey: .country)) ?? .custom
        city = try v.decode(String.self, forKey: .city)
        subdivision = try v.decode(String.self, forKey: .subdivision)
        subdivisionName = try v.decodeIfPresent(String.self, forKey: .subdivisionName) ?? ""
        currency = try v.decode(String.self, forKey: .currency)
        timeZone = try v.decode(String.self, forKey: .timeZone)
        taxYear = try v.decode(Int.self, forKey: .taxYear)
        taxYearStartMonth = try v.decodeIfPresent(Int.self, forKey: .taxYearStartMonth) ?? 1
        taxYearStartDay = try v.decodeIfPresent(Int.self, forKey: .taxYearStartDay) ?? 1
        validFrom = try v.decode(String.self, forKey: .validFrom)
        validThrough = try v.decode(String.self, forKey: .validThrough)
        sources = try v.decodeIfPresent([PolicySource].self, forKey: .sources) ?? []
        assumptions = try v.decodeIfPresent([String].self, forKey: .assumptions) ?? []
        unverified = try v.decodeIfPresent([String].self, forKey: .unverified) ?? []
        employmentKind = try v.decodeIfPresent(PayrollEmploymentKind.self, forKey: .employmentKind)
        jurisdictionIDs = try v.decodeIfPresent([String].self, forKey: .jurisdictionIDs) ?? []
        regularFormula = try v.decodeIfPresent(String.self, forKey: .regularFormula)
        values = try v.decodeIfPresent([String: Double].self, forKey: .values) ?? [:]
        functions = try v.decodeIfPresent([String: PayrollFunction].self, forKey: .functions) ?? [:]
        inputs = try v.decodeIfPresent([PayrollPersonalInput].self, forKey: .inputs) ?? []
        deductions = try v.decodeIfPresent([PayrollDeductionRule].self, forKey: .deductions) ?? []
        taxes = try v.decodeIfPresent([TaxLayer].self, forKey: .taxes) ?? []
        let legacy = try decoder.container(keyedBy: LegacyPolicyKeys.self)
        if legacy.contains(.taxBands) && !v.contains(.taxes) {
            try migrateLegacy(legacy)
            if let current = PayrollCatalog.bundled.policy(id: id, on: WorkPlan.dayKey(Date(), calendar: Calendar(identifier: .gregorian))) { self = current }
        } else {
            contributions = try v.decodeIfPresent([ContributionRule].self, forKey: .contributions) ?? []
        }
    }

    static func migratedIdentifier(_ raw: String) -> String {
        var text = String(raw.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "_" }.prefix(60))
        if text.first.map({ !$0.isLetter }) ?? true { text = "c_" + text }
        return reservedNames.contains(text) || PayrollExpression.functions[text] != nil ? "c_" + text : text
    }

    private mutating func migrateLegacy(_ legacy: KeyedDecodingContainer<LegacyPolicyKeys>) throws {
        let old = try legacy.decodeIfPresent([LegacyContributionRule].self, forKey: .contributions) ?? []
        inputs = [PayrollPersonalInput(id: Self.customDeductionInput, kind: .amount, defaultValue: 0)]
        var deductible = [Self.customDeductionInput]
        contributions = old.map { rule in
            let id = Self.migratedIdentifier(rule.id)
            let monthly = rule.employeeMonthlyAmount != nil || rule.employerMonthlyAmount != nil
            var item = ContributionRule(id: id, name: rule.name, employeeRate: rule.employeeRate, employerRate: rule.employerRate,
                period: monthly ? .month : .year, floor: rule.floor.map { monthly ? $0 / 12 : $0 }, ceiling: rule.ceiling.map { monthly ? $0 / 12 : $0 })
            item.employeeFixed = rule.employeeMonthlyAmount; item.employerFixed = rule.employerMonthlyAmount
            if let share = rule.deductibleShare, share > 0 { deductible.append(share == 1 ? id : String(share) + " * " + id) }
            return item
        }
        let base = "gross - " + deductible.joined(separator: " - ")
        taxes = [TaxLayer(id: "incomeTax", name: "ui.income_tax.de2ae4a1", base: base,
                          allowance: try legacy.decodeIfPresent(Double.self, forKey: .taxAllowance) ?? 0,
                          bands: try legacy.decodeIfPresent([TaxBand].self, forKey: .taxBands) ?? [])]
        let regional = try legacy.decodeIfPresent([TaxBand].self, forKey: .regionalBands) ?? []
        if !regional.isEmpty {
            taxes.append(TaxLayer(id: "regionalTax", name: "ui.regional_income_tax.10b35ff3", level: .state, base: base,
                                  allowance: try legacy.decodeIfPresent(Double.self, forKey: .regionalAllowance) ?? 0, bands: regional))
        }
    }
}

private enum LegacyInputKeys: String, CodingKey {
    case age, dependants, isTaxResident, annualExtraDeduction, declaredMonthlySocialBase, previousYearGrossIncome
    case includesEmployerBenefit, hasPrivateHospitalCover, cpfStatus, kiwiSaverEnabled, eligibleForIETC, hasChildren
    case paysChurchTax, childrenUnder25
}

extension RegionalPayInput {
    enum CodingKeys: String, CodingKey { case amount, frequency, hoursPerWeek, annualBonus, values, choices }

    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        amount = try v.decodeIfPresent(Double.self, forKey: .amount) ?? amount
        frequency = try v.decodeIfPresent(PayFrequency.self, forKey: .frequency) ?? frequency
        hoursPerWeek = try v.decodeIfPresent(Double.self, forKey: .hoursPerWeek) ?? hoursPerWeek
        annualBonus = try v.decodeIfPresent(Double.self, forKey: .annualBonus) ?? annualBonus
        values = try v.decodeIfPresent([String: Double].self, forKey: .values) ?? [:]
        choices = try v.decodeIfPresent([String: String].self, forKey: .choices) ?? [:]
        let legacy = try decoder.container(keyedBy: LegacyInputKeys.self)
        func number(_ key: LegacyInputKeys, as id: String) throws {
            if values[id] == nil, let value = try legacy.decodeIfPresent(Double.self, forKey: key) { values[id] = value }
        }
        func flag(_ key: LegacyInputKeys, as id: String) throws {
            if values[id] == nil, let value = try legacy.decodeIfPresent(Bool.self, forKey: key) { values[id] = value ? 1 : 0 }
        }
        try number(.age, as: "age"); try number(.dependants, as: "dependants")
        try flag(.isTaxResident, as: "resident"); try number(.annualExtraDeduction, as: RegionalPayrollPolicy.customDeductionInput)
        try number(.declaredMonthlySocialBase, as: "declaredMonthlyBase"); try number(.previousYearGrossIncome, as: "previousYearGross")
        try flag(.includesEmployerBenefit, as: "includesSuper"); try flag(.hasPrivateHospitalCover, as: "privateHospitalCover")
        try flag(.eligibleForIETC, as: "ietcEligible"); try flag(.hasChildren, as: "parent")
        try flag(.paysChurchTax, as: "churchMember"); try number(.childrenUnder25, as: "children")
        if values["kiwiSaverRate"] == nil, try legacy.decodeIfPresent(Bool.self, forKey: .kiwiSaverEnabled) == false { values["kiwiSaverRate"] = 0 }
        if choices["cpfStatus"] == nil, let status = try legacy.decodeIfPresent(String.self, forKey: .cpfStatus) {
            choices["cpfStatus"] = status == "pr-third" ? "prThird" : status
        }
    }
}
