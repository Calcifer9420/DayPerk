import Foundation

enum PayrollRuleRole: String, Codable, CaseIterable, Identifiable {
    case value, income, tax, contribution, employer, timeValue, grossTotal, cashTotal, timeValueTotal
    var id: Self { self }
    var title: String { L10n.text("rules.role." + rawValue) }
}

struct PayrollRuleParameter: Codable, Equatable, Identifiable {
    var editorID = UUID()
    var id: String
    var name: String
    var value: Decimal = 0
    var isRuleConstant = false
    var requiresInput = false

    init(id: String, name: String, value: Decimal = 0, isRuleConstant: Bool = false, requiresInput: Bool = false) {
        self.id = id; self.name = name; self.value = value; self.isRuleConstant = isRuleConstant; self.requiresInput = requiresInput
    }

    private enum CodingKeys: String, CodingKey { case editorID, id, name, value, isRuleConstant, requiresInput }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        editorID = try values.decodeIfPresent(UUID.self, forKey: .editorID) ?? UUID()
        id = try values.decode(String.self, forKey: .id); name = try values.decodeIfPresent(String.self, forKey: .name) ?? id
        value = try values.decodeIfPresent(Decimal.self, forKey: .value) ?? 0
        isRuleConstant = try values.decodeIfPresent(Bool.self, forKey: .isRuleConstant) ?? false
        requiresInput = try values.decodeIfPresent(Bool.self, forKey: .requiresInput) ?? false
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(editorID, forKey: .editorID); try values.encode(id, forKey: .id); try values.encode(name, forKey: .name)
        try values.encode(isRuleConstant, forKey: .isRuleConstant)
        try values.encode(requiresInput, forKey: .requiresInput)
        if !requiresInput { try values.encode(value, forKey: .value) }
    }
}

struct PayrollAtomicRule: Codable, Equatable, Identifiable {
    var editorID = UUID()
    var id: String
    var name: String
    var expression = "0"
    var role: PayrollRuleRole = .value
}

struct PayrollLedgerEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var date: String
    var tag: String
    var amount: Decimal
    var currency: String
    var unit = "money"
}

struct PayrollRuleProgram: Codable, Equatable {
    var parameters: [PayrollRuleParameter] = []
    var rules: [PayrollAtomicRule] = []
    private enum CodingKeys: String, CodingKey { case parameters, rules }
    init(parameters: [PayrollRuleParameter] = [], rules: [PayrollAtomicRule] = []) { self.parameters = parameters; self.rules = rules }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        parameters = try values.decodeIfPresent([PayrollRuleParameter].self, forKey: .parameters) ?? []
        rules = try values.decodeIfPresent([PayrollAtomicRule].self, forKey: .rules) ?? []
    }

    static let inputs: Set<String> = ["baseGross", "baseNet", "baseTax", "baseContributions", "baseTimeValue", "basicSalary", "annualBonus", "workdays", "dailyHours", "periods", "age", "resident", "year", "month", "today", "deduct", "overtimeMultiplier", "taxYear", "weekday", "isWorkday", "employmentStart", "workedHoursMonth", "overtimeHoursMonth"]
    static func validID(_ id: String) -> Bool { id.range(of: #"^[A-Za-z_][A-Za-z0-9_]{0,63}$"#, options: .regularExpression) != nil }
    static func failure(_ text: String) -> DayPerkInputError { DayPerkInputError(message: L10n.format("rules.invalid", text)) }

    func validate() throws {
        guard parameters.count <= 128, rules.count <= 128 else { throw Self.failure("limit") }
        let ids = parameters.map(\.id) + rules.map(\.id)
        guard Set(parameters.map(\.editorID)).count == parameters.count, Set(rules.map(\.editorID)).count == rules.count,
              Set(ids).count == ids.count, ids.allSatisfy({ $0 != PayrollTemplate.overtimeInputID && Self.validID($0) && !Self.inputs.contains($0) && !$0.hasPrefix("ledger_") }),
              parameters.allSatisfy({ !$0.name.isEmpty && $0.name.count <= 100 && !$0.value.isNaN && abs($0.value) <= 1_000_000_000_000 && !($0.isRuleConstant && $0.requiresInput) }),
              rules.allSatisfy({ !$0.name.isEmpty && $0.name.count <= 100 }) else { throw Self.failure("identifiers") }
        for role in [PayrollRuleRole.grossTotal, .cashTotal, .timeValueTotal] {
            guard rules.filter({ $0.role == role }).count <= 1 else { throw Self.failure(role.rawValue) }
        }
        var graph: [String: Set<String>] = [:]
        let allowed = Set(ids).union(Self.inputs)
        for rule in rules {
            let node = try PayrollExpression.parse(rule.expression)
            let refs = node.references
            guard refs.allSatisfy({ allowed.contains($0) || $0.range(of: #"^ledger_[A-Za-z][A-Za-z0-9_]*_(month|year|all|last12)$"#, options: .regularExpression) != nil }) else { throw Self.failure(rule.name + ": reference") }
            graph[rule.id] = refs.intersection(Set(rules.map(\.id)))
        }
        var visiting = Set<String>(), complete = Set<String>()
        func visit(_ id: String) throws {
            guard !complete.contains(id) else { return }
            guard visiting.insert(id).inserted else { throw Self.failure(id + ": cycle") }
            for dependency in graph[id] ?? [] { try visit(dependency) }
            visiting.remove(id); complete.insert(id)
        }
        for id in graph.keys { try visit(id) }
    }

    func evaluate(inputs: [String: Decimal]) throws -> [(PayrollAtomicRule, Decimal)] {
        try validate()
        var values = Dictionary(uniqueKeysWithValues: parameters.filter { !$0.requiresInput }.map { ($0.id, $0.value) })
        values.merge(inputs, uniquingKeysWith: { _, supplied in supplied })
        let nodes = try Dictionary(uniqueKeysWithValues: rules.map { ($0.id, try PayrollExpression.parse($0.expression)) })
        func resolve(_ id: String) throws -> Decimal {
            if let value = values[id] { return value }
            if let node = nodes[id] {
                let value = try node.evaluate(resolve: resolve)
                guard !value.isNaN, abs(value) <= 1_000_000_000_000_000 else { throw Self.failure(id + ": range") }
                values[id] = value; return value
            }
            if id.hasPrefix("ledger_") { return 0 }
            if let parameter = parameters.first(where: { $0.id == id && $0.requiresInput }) {
                throw DayPerkInputError(message: L10n.format("templates.required_input", parameter.name))
            }
            throw Self.failure(id + ": missing input")
        }
        return try rules.map { ($0, try resolve($0.id)) }
    }
}

indirect enum PayrollExpression {
    case number(Decimal), reference(String), call(String, [Self])
    var references: Set<String> {
        switch self {
        case .number: []
        case .reference(let id): [id]
        case .call(_, let nodes): nodes.reduce(into: Set<String>()) { $0.formUnion($1.references) }
        }
    }
    static let functions: [String: ClosedRange<Int>] = ["sum": 1...64, "min": 1...64, "max": 1...64, "abs": 1...1, "round": 1...2, "floor": 1...1, "ceil": 1...1, "if": 3...3, "clamp": 3...3, "tax": 3...63, "table": 3...63, "linear": 5...63, "days": 2...2, "months": 2...2]
    static func parse(_ expression: String, functions custom: [String: Int] = [:]) throws -> Self {
        guard !expression.isEmpty, expression.count <= 4096 else { throw PayrollRuleProgram.failure("expression length") }
        var parser = PayrollExpressionParser(text: Array(expression), custom: custom)
        let node = try parser.expression(minimum: 0, depth: 0)
        parser.spaces()
        guard parser.position == parser.text.count else { throw PayrollRuleProgram.failure("syntax") }
        return node
    }
    func evaluate(resolve: (String) throws -> Decimal) throws -> Decimal {
        switch self {
        case .number(let value): return value
        case .reference(let id): return try resolve(id)
        case .call(let op, let nodes):
            if op == "if" { return try nodes[0].evaluate(resolve: resolve) != 0 ? nodes[1].evaluate(resolve: resolve) : nodes[2].evaluate(resolve: resolve) }
            if op == "&&", try nodes[0].evaluate(resolve: resolve) == 0 { return 0 }
            if op == "||", try nodes[0].evaluate(resolve: resolve) != 0 { return 1 }
            let v = try nodes.map { try $0.evaluate(resolve: resolve) }
            var result: Decimal
            switch op {
            case "+", "sum": result = v.reduce(0, +)
            case "-": result = v[0] - v[1]
            case "*": result = v[0] * v[1]
            case "/": guard v[1] != 0 else { throw PayrollRuleProgram.failure("division by zero") }; result = v[0] / v[1]
            case "min": result = v.min()!
            case "max": result = v.max()!
            case "abs": result = abs(v[0])
            case "clamp": guard v[1] <= v[2] else { throw PayrollRuleProgram.failure("clamp") }; result = min(max(v[0], v[1]), v[2])
            case "==": result = v[0] == v[1] ? 1 : 0
            case "!=": result = v[0] != v[1] ? 1 : 0
            case ">": result = v[0] > v[1] ? 1 : 0
            case "<": result = v[0] < v[1] ? 1 : 0
            case ">=": result = v[0] >= v[1] ? 1 : 0
            case "<=": result = v[0] <= v[1] ? 1 : 0
            case "&&": result = v[0] != 0 && v[1] != 0 ? 1 : 0
            case "||": result = v[0] != 0 || v[1] != 0 ? 1 : 0
            case "round", "floor", "ceil":
                let digits = v.count == 2 ? NSDecimalNumber(decimal: v[1]).intValue : (op == "round" ? 2 : 0)
                guard (0...8).contains(digits), v.count != 2 || Decimal(digits) == v[1] else { throw PayrollRuleProgram.failure("precision") }
                var raw = v[0]; result = 0
                NSDecimalRound(&result, &raw, digits, op == "floor" ? .down : (op == "ceil" ? .up : .plain))
            case "tax":
                guard v.count % 2 == 1 else { throw PayrollRuleProgram.failure("tax bands") }
                result = 0
                for i in stride(from: 1, to: v.count, by: 2) {
                    let lower = v[i], rate = v[i + 1], upper = i + 2 < v.count ? v[i + 2] : max(lower, v[0])
                    guard lower >= 0, (0...1).contains(rate), upper >= lower, i == 1 || lower > v[i - 2] else { throw PayrollRuleProgram.failure("tax bands") }
                    result += max(0, min(v[0], upper) - lower) * rate
                }
            case "table":
                guard v.count % 2 == 1 else { throw PayrollRuleProgram.failure("table") }
                result = 0
                for i in stride(from: 1, to: v.count, by: 2) where v[0] >= v[i] { result = v[i + 1] }
            case "linear":
                guard v.count % 2 == 1 else { throw PayrollRuleProgram.failure("linear") }
                let points = stride(from: 1, to: v.count, by: 2).map { (v[$0], v[$0 + 1]) }
                result = points.last!.1
                if v[0] <= points[0].0 { result = points[0].1 }
                else if let index = points.indices.dropFirst().first(where: { v[0] <= points[$0].0 }) {
                    let (a, b) = (points[index - 1], points[index])
                    result = b.0 == a.0 ? b.1 : a.1 + (b.1 - a.1) * (v[0] - a.0) / (b.0 - a.0)
                }
            case "days", "months":
                func date(_ n: Decimal) throws -> Date {
                    let text = NSDecimalNumber(decimal: n).stringValue
                    guard text.count == 8, let date = ChinaHolidayCalendar.date(String(text.prefix(4)) + "-" + text.dropFirst(4).prefix(2) + "-" + text.suffix(2)) else { throw PayrollRuleProgram.failure("date") }
                    return date
                }
                var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
                result = Decimal(calendar.dateComponents([op == "days" ? .day : .month], from: try date(v[0]), to: try date(v[1])).value(for: op == "days" ? .day : .month) ?? 0)
            default: throw PayrollRuleProgram.failure(op)
            }
            guard !result.isNaN, abs(result) <= 1_000_000_000_000_000 else { throw PayrollRuleProgram.failure("numeric range") }
            return result
        }
    }
}

private struct PayrollExpressionParser {
    var text: [Character]
    var custom: [String: Int] = [:]
    var position = 0
    static let priorities = ["||": 1, "&&": 2, "==": 3, "!=": 3, ">=": 3, "<=": 3, ">": 3, "<": 3, "+": 4, "-": 4, "*": 5, "/": 5]
    mutating func spaces() { while position < text.count && text[position].isWhitespace { position += 1 } }
    mutating func take(_ token: String) -> Bool {
        spaces(); let value = Array(token)
        guard position + value.count <= text.count, Array(text[position..<(position + value.count)]) == value else { return false }
        position += value.count; return true
    }
    mutating func expression(minimum: Int, depth: Int) throws -> PayrollExpression {
        guard depth < 32 else { throw PayrollRuleProgram.failure("depth") }
        var node = try primary(depth: depth + 1)
        while true {
            spaces()
            let op = ["||", "&&", "==", "!=", ">=", "<=", ">", "<", "+", "-", "*", "/"].first { token in
                position + token.count <= text.count && String(text[position..<(position + token.count)]) == token
            }
            guard let op, let priority = Self.priorities[op], priority >= minimum else { break }
            position += op.count
            node = .call(op, [node, try expression(minimum: priority + 1, depth: depth + 1)])
        }
        return node
    }
    mutating func primary(depth: Int) throws -> PayrollExpression {
        spaces()
        if take("-") { return .call("-", [.number(0), try expression(minimum: 6, depth: depth + 1)]) }
        if take("+") { return try expression(minimum: 6, depth: depth + 1) }
        if take("(") {
            let value = try expression(minimum: 0, depth: depth + 1)
            guard take(")") else { throw PayrollRuleProgram.failure("parenthesis") }; return value
        }
        let start = position
        while position < text.count && (text[position].isASCII && (text[position].isLetter || text[position].isNumber || text[position] == "_" || text[position] == ".")) { position += 1 }
        guard position > start else { throw PayrollRuleProgram.failure("syntax") }
        let token = String(text[start..<position])
        if let number = Decimal(string: token, locale: Locale(identifier: "en_US_POSIX")), token.first?.isNumber == true || token.first == "." {
            guard token.allSatisfy({ $0.isNumber || $0 == "." }), token.filter({ $0 == "." }).count <= 1, !number.isNaN else { throw PayrollRuleProgram.failure("number") }
            return .number(number)
        }
        guard PayrollRuleProgram.validID(token) else { throw PayrollRuleProgram.failure("identifier") }
        guard take("(") else { return .reference(token) }
        guard let count = PayrollExpression.functions[token] ?? custom[token].map({ $0...$0 }) else { throw PayrollRuleProgram.failure("function " + token) }
        var args: [PayrollExpression] = []
        if !take(")") {
            repeat {
                guard args.count < 64 else { throw PayrollRuleProgram.failure("arguments") }
                args.append(try expression(minimum: 0, depth: depth + 1))
            } while take(",")
            guard take(")") else { throw PayrollRuleProgram.failure("arguments") }
        }
        guard count.contains(args.count) else { throw PayrollRuleProgram.failure("arguments") }
        return .call(token, args)
    }
}

extension PayrollLedgerEntry {
    private enum CodingKeys: String, CodingKey { case id, date, tag, amount, currency, unit }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(UUID.self, forKey: .id); date = try v.decode(String.self, forKey: .date)
        tag = try v.decode(String.self, forKey: .tag); amount = try v.decode(Decimal.self, forKey: .amount)
        currency = try v.decode(String.self, forKey: .currency)
        unit = try v.decodeIfPresent(String.self, forKey: .unit) ?? "money"
    }
}

extension PayrollAtomicRule {
    private enum CodingKeys: String, CodingKey { case editorID, id, name, expression, role }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        editorID = try v.decodeIfPresent(UUID.self, forKey: .editorID) ?? UUID()
        id = try v.decode(String.self, forKey: .id)
        name = try v.decodeIfPresent(String.self, forKey: .name) ?? id
        expression = try v.decodeIfPresent(String.self, forKey: .expression) ?? "0"
        role = try v.decodeIfPresent(PayrollRuleRole.self, forKey: .role) ?? .value
    }
}

extension PayrollRuleProgram {
    func nextID(_ prefix: String) -> String {
        let ids = Set(parameters.map(\.id) + rules.map(\.id)).union(Self.inputs)
        var number = 1
        while ids.contains(prefix + String(number)) { number += 1 }
        return prefix + String(number)
    }
}
