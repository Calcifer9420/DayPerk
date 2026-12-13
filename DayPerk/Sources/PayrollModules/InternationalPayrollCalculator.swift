import Foundation

private final class ParsedExpression {
    let node: PayrollExpression
    init(_ node: PayrollExpression) { self.node = node }
}

struct StatutoryFormulaEvaluator {
    private static let cache = NSCache<NSString, ParsedExpression>()
    let functions: [String: PayrollFunction]
    private let arities: [String: Int]
    private let cacheScope: String

    init(functions: [String: PayrollFunction]) {
        self.functions = functions
        let counts = functions.mapValues(\.parameters.count)
        arities = counts
        cacheScope = counts.keys.sorted().map { $0 + String(counts[$0]!) }.joined(separator: ",")
    }

    func parse(_ text: String) throws -> PayrollExpression {
        let key = (cacheScope + "|" + text) as NSString
        if let cached = Self.cache.object(forKey: key) { return cached.node }
        let node = try PayrollExpression.parse(text, functions: arities)
        Self.cache.setObject(ParsedExpression(node), forKey: key)
        return node
    }

    func value(_ text: String, _ variables: [String: Double], _ local: [String: Double] = [:]) throws -> Double {
        let result = try evaluate(parse(text), variables: variables, local: local, depth: 0)
        guard result.isFinite else { throw PayrollRuleProgram.failure(text) }
        return result
    }

    private func evaluate(_ node: PayrollExpression, variables: [String: Double], local: [String: Double], depth: Int) throws -> Double {
        guard depth < 64 else { throw PayrollRuleProgram.failure("depth") }
        switch node {
        case .number(let value): return NSDecimalNumber(decimal: value).doubleValue
        case .reference(let id):
            guard let value = local[id] ?? variables[id] else { throw PayrollRuleProgram.failure(id + ": missing input") }
            return value
        case .call(let op, let nodes):
            func arg(_ index: Int) throws -> Double { try evaluate(nodes[index], variables: variables, local: local, depth: depth + 1) }
            if op == "if" { return try arg(0) != 0 ? arg(1) : arg(2) }
            if op == "&&" { return try arg(0) != 0 && arg(1) != 0 ? 1 : 0 }
            if op == "||" { return try arg(0) != 0 || arg(1) != 0 ? 1 : 0 }
            let v = try nodes.indices.map(arg)
            if PayrollExpression.functions[op] == nil, let function = functions[op] {
                var scope = local
                for (name, value) in zip(function.parameters, v) { scope[name] = value }
                return try evaluate(parse(function.expression), variables: variables, local: scope, depth: depth + 1)
            }
            switch op {
            case "+", "sum": return v.reduce(0, +)
            case "-": return v[0] - v[1]
            case "*": return v[0] * v[1]
            case "/":
                guard v[1] != 0 else { throw PayrollRuleProgram.failure("division by zero") }
                return v[0] / v[1]
            case "min": return v.min()!
            case "max": return v.max()!
            case "abs": return abs(v[0])
            case "clamp": return min(max(v[0], v[1]), v[2])
            case "==": return v[0] == v[1] ? 1 : 0
            case "!=": return v[0] != v[1] ? 1 : 0
            case ">": return v[0] > v[1] ? 1 : 0
            case "<": return v[0] < v[1] ? 1 : 0
            case ">=": return v[0] >= v[1] ? 1 : 0
            case "<=": return v[0] <= v[1] ? 1 : 0
            case "floor": return Foundation.floor(v[0] + 1e-9)
            case "ceil": return Foundation.ceil(v[0] - 1e-9)
            case "round":
                let scale = pow(10, v.count == 2 ? v[1] : 2)
                return Foundation.floor(v[0] * scale + 0.5) / scale
            case "tax":
                return Self.progressive(v[0], bands: stride(from: 1, to: v.count - 1, by: 2).map { TaxBand(lower: v[$0], rate: v[$0 + 1]) })
            case "table":
                var result = 0.0
                for i in stride(from: 1, to: v.count - 1, by: 2) where v[0] >= v[i] { result = v[i + 1] }
                return result
            case "linear":
                let points = stride(from: 1, to: v.count - 1, by: 2).map { (v[$0], v[$0 + 1]) }
                if v[0] <= points[0].0 { return points[0].1 }
                for (a, b) in zip(points, points.dropFirst()) where v[0] <= b.0 {
                    return b.0 == a.0 ? b.1 : a.1 + (b.1 - a.1) * (v[0] - a.0) / (b.0 - a.0)
                }
                return points.last!.1
            default: throw PayrollRuleProgram.failure(op)
            }
        }
    }

    static func progressive(_ income: Double, bands: [TaxBand]) -> Double {
        bands.enumerated().reduce(0) { result, item in
            let upper = item.offset + 1 < bands.count ? bands[item.offset + 1].lower : .greatestFiniteMagnitude
            return result + max(0, min(income, upper) - item.element.lower) * item.element.rate
        }
    }
}

struct InternationalPayrollCalculator {
    func estimate(input: RegionalPayInput, policy: RegionalPayrollPolicy) throws -> RegionalPayEstimate {
        try estimate(input: input, policy: policy, frozenContributions: nil)
    }

    func estimate(input: RegionalPayInput, policy: RegionalPayrollPolicy, frozenContributions: [PayrollAmountLine]?) throws -> RegionalPayEstimate {
        try policy.validate()
        try input.validate(limit: frozenContributions == nil ? 1e12 : 1e18)
        let formulas = StatutoryFormulaEvaluator(functions: policy.functions)
        var variables = policy.values
        for spec in policy.inputs {
            switch spec.kind {
            case .choice:
                let chosen = input.choices[spec.id] ?? spec.defaultChoice
                guard let chosen, let index = spec.options.firstIndex(of: chosen) else {
                    throw DayPerkInputError(message: L10n.format("templates.required_input", spec.label))
                }
                variables[spec.id] = Double(index)
                for option in spec.options { variables[spec.id + "_" + option] = option == chosen ? 1 : 0 }
            default:
                guard let value = input.values[spec.id] ?? (spec.required ? nil : spec.defaultValue ?? 0) else {
                    throw DayPerkInputError(message: L10n.format("templates.required_input", spec.label))
                }
                variables[spec.id] = min(max(value, spec.minimum ?? 0), spec.maximum ?? .greatestFiniteMagnitude)
            }
        }
        if variables["age"] == nil { variables["age"] = input.age }
        let periods = input.frequency.periods(hoursPerWeek: input.hoursPerWeek)
        variables["package"] = input.annualBase
        variables["periods"] = periods
        variables["regular"] = try policy.regularFormula.map { try formulas.value($0, variables) } ?? input.annualBase
        variables["bonus"] = input.annualBonus
        variables["gross"] = variables["regular"]! + input.annualBonus
        var deductions: [PayrollAmountLine] = []
        for rule in policy.deductions {
            var line = PayrollAmountLine(id: rule.id, name: rule.name, employee: 0, employer: 0, kind: .deduction)
            if let frozen = frozenContributions?.first(where: { $0.id == rule.id && $0.kind == .deduction }) { line = frozen }
            else if try rule.condition.map({ try formulas.value($0, variables) != 0 }) ?? true {
                line.employee = max(0, try formulas.value(rule.amount, variables))
                line.employer = max(0, try rule.employer.map { try formulas.value($0, variables) } ?? 0)
            }
            variables[rule.id] = line.employee; variables[rule.id + "_employer"] = line.employer
            deductions.append(line)
        }
        var contributions: [PayrollAmountLine] = []
        for rule in policy.contributions {
            let line = try frozenContributions?.first(where: { $0.id == rule.id && $0.kind == .contribution })
                ?? contribution(rule, variables: variables, formulas: formulas)
            variables[rule.id] = line.employee; variables[rule.id + "_employer"] = line.employer
            contributions.append(line)
        }
        var taxes: [PayrollTaxLine] = []
        for layer in policy.taxes {
            let result = try tax(layer, policy: policy, variables: variables, formulas: formulas)
            variables[layer.id] = result.amount
            variables[layer.id + "_taxable"] = result.taxable
            variables[layer.id + "_base"] = result.base
            taxes.append(PayrollTaxLine(id: layer.id, name: layer.name, level: layer.level, amount: result.amount, withheld: layer.withheld))
        }
        return RegionalPayEstimate(annualGross: variables["gross"]!, deductions: deductions, contributions: contributions, taxes: taxes)
    }

    private func contribution(_ rule: ContributionRule, variables: [String: Double], formulas: StatutoryFormulaEvaluator) throws -> PayrollAmountLine {
        var line = PayrollAmountLine(id: rule.id, name: rule.name, employee: 0, employer: 0, kind: .contribution)
        if let condition = rule.condition, try formulas.value(condition, variables) == 0 { return line }
        let periods = rule.period.count
        let annual = max(0, try formulas.value(rule.base ?? "gross", variables))
        let bonus = rule.bonus == .spread ? 0 : min(variables["bonus"] ?? 0, annual)
        let regular = (annual - bonus) / periods
        var employeeRate = rule.employeeRate, employerRate = rule.employerRate
        for tier in rule.ageTiers ?? [] where (variables["age"] ?? 0) >= tier.fromAge {
            employeeRate = tier.employeeRate; employerRate = tier.employerRate
        }
        if let formula = rule.employeeRateFormula { employeeRate = try formulas.value(formula, variables) }
        if let formula = rule.employerRateFormula { employerRate = try formulas.value(formula, variables) }
        func amounts(_ x: Double) throws -> (Double, Double) {
            guard x > 0 else { return (0, 0) }
            var base = x
            if let rows = rule.standardBase { base = rows.last { x >= $0.lower }?.value ?? 0 }
            base = max(base, rule.minimumBase ?? 0)
            if let ceiling = rule.ceiling { base = min(base, ceiling) }
            let subject = max(0, base - (rule.floor ?? 0))
            var employee: Double, employer: Double
            if let rows = rule.amountTable {
                let row = rows.last { x >= $0.lower }
                employee = row?.employee ?? 0; employer = row?.employer ?? 0
            } else {
                employee = try rule.employeeFormula.map { try formulas.value($0, variables, ["base": base, "subject": subject, "rate": employeeRate]) } ?? subject * employeeRate
                employer = try rule.employerFormula.map { try formulas.value($0, variables, ["base": base, "subject": subject, "rate": employerRate]) } ?? subject * employerRate
            }
            if let threshold = rule.threshold, x < threshold { employee = 0 }
            if let fixed = rule.employeeFixed { employee = fixed }
            if let fixed = rule.employerFixed { employer = fixed }
            if let cap = rule.employeeCap { employee = min(employee, cap) }
            if let cap = rule.employerCap { employer = min(employer, cap) }
            return (max(0, employee), max(0, employer))
        }
        let ordinary = try amounts(regular)
        line.employee = ordinary.0 * periods; line.employer = ordinary.1 * periods
        if bonus > 0 {
            switch rule.bonus {
            case .onePeriod:
                let peak = try amounts(regular + bonus)
                line.employee += peak.0 - ordinary.0; line.employer += peak.1 - ordinary.1
            case .separate:
                var subject = min(bonus, rule.bonusCeiling ?? .greatestFiniteMagnitude)
                if let annualCeiling = rule.annualCeiling {
                    subject = min(subject, max(0, annualCeiling - min(regular, rule.ceiling ?? .greatestFiniteMagnitude) * periods))
                }
                line.employee += subject * employeeRate; line.employer += subject * employerRate
            case .spread, .exclude: break
            }
        }
        return line
    }

    private func tax(_ layer: TaxLayer, policy: RegionalPayrollPolicy, variables: [String: Double], formulas: StatutoryFormulaEvaluator) throws -> (amount: Double, taxable: Double, base: Double) {
        if let condition = layer.condition, try formulas.value(condition, variables) == 0 { return (0, 0, 0) }
        let base = try formulas.value(layer.base ?? "gross", variables)
        let statusInput = layer.statusInput ?? "filingStatus"
        let status = policy.inputs.first { $0.id == statusInput && $0.kind == .choice }.flatMap { spec in
            variables[spec.id].flatMap { spec.options.indices.contains(Int($0)) ? spec.options[Int($0)] : nil }
        }
        let allowance = try layer.allowanceFormula.map { try formulas.value($0, variables, ["base": base]) }
            ?? status.flatMap { layer.allowanceByStatus?[$0] } ?? layer.allowance
        let taxable = try layer.taxableFormula.map { try formulas.value($0, variables, ["base": base, "allowance": allowance]) } ?? max(0, base - allowance)
        let bands = status.flatMap { layer.bandsByStatus?[$0] } ?? layer.bands
        let bandTax = StatutoryFormulaEvaluator.progressive(taxable, bands: bands)
        let scope = ["base": base, "allowance": allowance, "taxable": taxable, "bandTax": bandTax]
        let tax = try layer.formula.map { try formulas.value($0, variables, scope) } ?? bandTax
        var withTax = scope; withTax["tax"] = tax
        let credit = try layer.credit.map { try formulas.value($0, variables, withTax) } ?? 0
        return (PayrollCalculator.money(max(0, tax - credit)), taxable, base)
    }
}
