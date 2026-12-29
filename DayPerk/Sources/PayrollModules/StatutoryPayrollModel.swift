import Foundation

struct TaxBand: Codable, Equatable, Identifiable {
    var lower: Double
    var rate: Double
    var id: Double { lower }
}

enum PayrollInputKind: String, Codable, CaseIterable {
    case choice, toggle, count, percent, amount, monthlyAmount
}

struct PayrollPersonalInput: Codable, Equatable, Identifiable {
    var id: String
    var kind: PayrollInputKind
    var options: [String] = []
    var defaultChoice: String?
    var defaultValue: Double?
    var minimum: Double?
    var maximum: Double?
    var required = false

    var label: String { L10n.text("payroll.input." + id) }
    var help: String? {
        let key = "payroll.input." + id + ".help"
        let text = L10n.text(key)
        return text == key ? nil : text
    }
    func optionLabel(_ option: String) -> String { L10n.text("payroll.option." + id + "." + option) }

    private enum CodingKeys: String, CodingKey { case id, kind, options, `default`, min, max, required }
    init(id: String, kind: PayrollInputKind, options: [String] = [], defaultChoice: String? = nil, defaultValue: Double? = nil,
         minimum: Double? = nil, maximum: Double? = nil, required: Bool = false) {
        self.id = id; self.kind = kind; self.options = options; self.defaultChoice = defaultChoice
        self.defaultValue = defaultValue; self.minimum = minimum; self.maximum = maximum; self.required = required
    }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(String.self, forKey: .id)
        kind = try v.decode(PayrollInputKind.self, forKey: .kind)
        options = try v.decodeIfPresent([String].self, forKey: .options) ?? []
        if kind == .choice { defaultChoice = try v.decodeIfPresent(String.self, forKey: .default) }
        else { defaultValue = try v.decodeIfPresent(Double.self, forKey: .default) }
        minimum = try v.decodeIfPresent(Double.self, forKey: .min)
        maximum = try v.decodeIfPresent(Double.self, forKey: .max)
        required = try v.decodeIfPresent(Bool.self, forKey: .required) ?? false
    }
    func encode(to encoder: Encoder) throws {
        var v = encoder.container(keyedBy: CodingKeys.self)
        try v.encode(id, forKey: .id); try v.encode(kind, forKey: .kind)
        if !options.isEmpty { try v.encode(options, forKey: .options) }
        if let defaultChoice { try v.encode(defaultChoice, forKey: .default) }
        if let defaultValue { try v.encode(defaultValue, forKey: .default) }
        try v.encodeIfPresent(minimum, forKey: .min); try v.encodeIfPresent(maximum, forKey: .max)
        if required { try v.encode(required, forKey: .required) }
    }
}

struct PayrollFunction: Codable, Equatable {
    var parameters: [String]
    var expression: String
    private enum CodingKeys: String, CodingKey { case parameters, expression }
    init(parameters: [String] = ["x"], expression: String) { self.parameters = parameters; self.expression = expression }
    init(from decoder: Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) { self.init(expression: text); return }
        let v = try decoder.container(keyedBy: CodingKeys.self)
        self.init(parameters: try v.decode([String].self, forKey: .parameters), expression: try v.decode(String.self, forKey: .expression))
    }
    func encode(to encoder: Encoder) throws {
        if parameters == ["x"] { var v = encoder.singleValueContainer(); try v.encode(expression); return }
        var v = encoder.container(keyedBy: CodingKeys.self)
        try v.encode(parameters, forKey: .parameters); try v.encode(expression, forKey: .expression)
    }
}

struct PayrollDeductionRule: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var amount: String
    var employer: String?
    var condition: String?
}

enum ContributionPeriod: String, Codable, CaseIterable, Identifiable {
    case year, month, week
    var id: String { rawValue }
    var count: Double { [Self.year: 1, .month: 12, .week: 52][self]! }
}

enum ContributionBonusMode: String, Codable {
    case spread, onePeriod, separate, exclude
}

struct ContributionAgeTier: Codable, Equatable {
    var fromAge: Double
    var employeeRate: Double
    var employerRate: Double
}

struct ContributionLookupRow: Codable, Equatable {
    var lower: Double
    var value: Double
}

struct ContributionAmountRow: Codable, Equatable {
    var lower: Double
    var employee: Double
    var employer: Double
}

struct ContributionRule: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var base: String?
    var condition: String?
    var period: ContributionPeriod = .year
    var bonus: ContributionBonusMode = .spread
    var bonusCeiling: Double?
    var annualCeiling: Double?
    var minimumBase: Double?
    var ceiling: Double?
    var floor: Double?
    var threshold: Double?
    var employeeRate: Double = 0
    var employerRate: Double = 0
    var employeeRateFormula: String?
    var employerRateFormula: String?
    var ageTiers: [ContributionAgeTier]?
    var standardBase: [ContributionLookupRow]?
    var amountTable: [ContributionAmountRow]?
    var employeeFormula: String?
    var employerFormula: String?
    var employeeFixed: Double?
    var employerFixed: Double?
    var employeeCap: Double?
    var employerCap: Double?

    init(id: String, name: String, employeeRate: Double, employerRate: Double, base: String? = nil, period: ContributionPeriod = .year,
         floor: Double? = nil, ceiling: Double? = nil) {
        self.id = id; self.name = name; self.employeeRate = employeeRate; self.employerRate = employerRate
        self.base = base; self.period = period; self.floor = floor; self.ceiling = ceiling
    }
}

enum TaxLevel: String, Codable {
    case national, state, local, other
}

struct TaxLayer: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var level: TaxLevel = .national
    var withheld = true
    var base: String?
    var statusInput: String?
    var allowance: Double = 0
    var allowanceByStatus: [String: Double]?
    var allowanceFormula: String?
    var taxableFormula: String?
    var bands: [TaxBand] = []
    var bandsByStatus: [String: [TaxBand]]?
    var formula: String?
    var credit: String?
    var condition: String?

    init(id: String, name: String, level: TaxLevel = .national, base: String? = nil, allowance: Double = 0, bands: [TaxBand] = []) {
        self.id = id; self.name = name; self.level = level; self.base = base; self.allowance = allowance; self.bands = bands
    }
}

extension ContributionRule {
    private enum CodingKeys: String, CodingKey {
        case id, name, base, condition, period, bonus, bonusCeiling, annualCeiling, minimumBase, ceiling, floor, threshold
        case employeeRate, employerRate, employeeRateFormula, employerRateFormula, ageTiers, standardBase, amountTable
        case employeeFormula, employerFormula, employeeFixed, employerFixed, employeeCap, employerCap
    }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(String.self, forKey: .id); name = try v.decode(String.self, forKey: .name)
        base = try v.decodeIfPresent(String.self, forKey: .base); condition = try v.decodeIfPresent(String.self, forKey: .condition)
        period = try v.decodeIfPresent(ContributionPeriod.self, forKey: .period) ?? .year
        bonus = try v.decodeIfPresent(ContributionBonusMode.self, forKey: .bonus) ?? .spread
        bonusCeiling = try v.decodeIfPresent(Double.self, forKey: .bonusCeiling)
        annualCeiling = try v.decodeIfPresent(Double.self, forKey: .annualCeiling)
        minimumBase = try v.decodeIfPresent(Double.self, forKey: .minimumBase)
        ceiling = try v.decodeIfPresent(Double.self, forKey: .ceiling)
        floor = try v.decodeIfPresent(Double.self, forKey: .floor)
        threshold = try v.decodeIfPresent(Double.self, forKey: .threshold)
        employeeRate = try v.decodeIfPresent(Double.self, forKey: .employeeRate) ?? 0
        employerRate = try v.decodeIfPresent(Double.self, forKey: .employerRate) ?? 0
        employeeRateFormula = try v.decodeIfPresent(String.self, forKey: .employeeRateFormula)
        employerRateFormula = try v.decodeIfPresent(String.self, forKey: .employerRateFormula)
        ageTiers = try v.decodeIfPresent([ContributionAgeTier].self, forKey: .ageTiers)
        standardBase = try v.decodeIfPresent([ContributionLookupRow].self, forKey: .standardBase)
        amountTable = try v.decodeIfPresent([ContributionAmountRow].self, forKey: .amountTable)
        employeeFormula = try v.decodeIfPresent(String.self, forKey: .employeeFormula)
        employerFormula = try v.decodeIfPresent(String.self, forKey: .employerFormula)
        employeeFixed = try v.decodeIfPresent(Double.self, forKey: .employeeFixed)
        employerFixed = try v.decodeIfPresent(Double.self, forKey: .employerFixed)
        employeeCap = try v.decodeIfPresent(Double.self, forKey: .employeeCap)
        employerCap = try v.decodeIfPresent(Double.self, forKey: .employerCap)
    }
}

extension TaxLayer {
    private enum CodingKeys: String, CodingKey {
        case id, name, level, withheld, base, statusInput, allowance, allowanceByStatus, allowanceFormula, taxableFormula
        case bands, bandsByStatus, formula, credit, condition
    }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(String.self, forKey: .id); name = try v.decode(String.self, forKey: .name)
        level = try v.decodeIfPresent(TaxLevel.self, forKey: .level) ?? .national
        withheld = try v.decodeIfPresent(Bool.self, forKey: .withheld) ?? true
        base = try v.decodeIfPresent(String.self, forKey: .base)
        statusInput = try v.decodeIfPresent(String.self, forKey: .statusInput)
        allowance = try v.decodeIfPresent(Double.self, forKey: .allowance) ?? 0
        allowanceByStatus = try v.decodeIfPresent([String: Double].self, forKey: .allowanceByStatus)
        allowanceFormula = try v.decodeIfPresent(String.self, forKey: .allowanceFormula)
        taxableFormula = try v.decodeIfPresent(String.self, forKey: .taxableFormula)
        bands = try v.decodeIfPresent([TaxBand].self, forKey: .bands) ?? []
        bandsByStatus = try v.decodeIfPresent([String: [TaxBand]].self, forKey: .bandsByStatus)
        formula = try v.decodeIfPresent(String.self, forKey: .formula)
        credit = try v.decodeIfPresent(String.self, forKey: .credit)
        condition = try v.decodeIfPresent(String.self, forKey: .condition)
    }
}

struct PayrollJurisdiction: Codable, Equatable {
    var id: String
    var name: String
    var validFrom: String
    var validThrough: String
    var taxYear: Int
    var taxYearStartMonth: Int = 1
    var taxYearStartDay: Int = 1
    var sources: [PolicySource]
    var assumptions: [String] = []
    var unverified: [String] = []
    var regularFormula: String?
    var values: [String: Double] = [:]
    var functions: [String: PayrollFunction] = [:]
    var inputs: [PayrollPersonalInput] = []
    var deductions: [PayrollDeductionRule] = []
    var contributions: [ContributionRule] = []
    var taxes: [TaxLayer] = []

    private enum CodingKeys: String, CodingKey {
        case id, name, validFrom, validThrough, taxYear, taxYearStartMonth, taxYearStartDay, sources, assumptions, unverified
        case regularFormula, values, functions, inputs, deductions, contributions, taxes
    }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(String.self, forKey: .id)
        name = try v.decodeIfPresent(String.self, forKey: .name) ?? id
        validFrom = try v.decode(String.self, forKey: .validFrom); validThrough = try v.decode(String.self, forKey: .validThrough)
        taxYear = try v.decode(Int.self, forKey: .taxYear)
        taxYearStartMonth = try v.decodeIfPresent(Int.self, forKey: .taxYearStartMonth) ?? 1
        taxYearStartDay = try v.decodeIfPresent(Int.self, forKey: .taxYearStartDay) ?? 1
        sources = try v.decode([PolicySource].self, forKey: .sources)
        assumptions = try v.decodeIfPresent([String].self, forKey: .assumptions) ?? []
        unverified = try v.decodeIfPresent([String].self, forKey: .unverified) ?? []
        regularFormula = try v.decodeIfPresent(String.self, forKey: .regularFormula)
        values = try v.decodeIfPresent([String: Double].self, forKey: .values) ?? [:]
        functions = try v.decodeIfPresent([String: PayrollFunction].self, forKey: .functions) ?? [:]
        inputs = try v.decodeIfPresent([PayrollPersonalInput].self, forKey: .inputs) ?? []
        deductions = try v.decodeIfPresent([PayrollDeductionRule].self, forKey: .deductions) ?? []
        contributions = try v.decodeIfPresent([ContributionRule].self, forKey: .contributions) ?? []
        taxes = try v.decodeIfPresent([TaxLayer].self, forKey: .taxes) ?? []
    }
}

struct PayrollCatalogLocation: Codable, Equatable, Identifiable {
    var id: String
    var country: PayrollRegion
    var subdivision: String
    var subdivisionName: String?
    var city: String
    var timeZone: String
    var currency: String
    var jurisdictions: [String]
    var employmentKind: PayrollEmploymentKind?
    var assumptions: [String]?
}
