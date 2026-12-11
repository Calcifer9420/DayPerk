import Foundation

enum OvertimePayBasis: String, Codable, CaseIterable, Identifiable {
    case fixedDays, monthlyWorkdays, daily
    var id: Self { self }
}

struct OvertimePayRule: Codable, Equatable {
    static let storageKey = "dayperkOvertimePayRulesV1"
    var basis: OvertimePayBasis = .fixedDays
    var fixedDays: Double = 21.75
    var standardDailyHours: Double = 8
    var dailyAmount: Double = 0

    private enum CodingKeys: String, CodingKey {
        case basis, fixedDays, standardDailyHours, dailyAmount, hourlyAmount
    }

    func validate() throws {
        guard fixedDays.isFinite, fixedDays > 0, fixedDays <= 366,
              standardDailyHours.isFinite, standardDailyHours > 0, standardDailyHours <= 24,
              dailyAmount.isFinite, dailyAmount >= 0, dailyAmount <= 24_000_000_000 else {
            throw DayPerkInputError(message: L10n.text("ui.invalid_payroll_input.99b18220"))
        }
    }

    static func validateDictionary(_ rules: [String: Self]) throws {
        guard rules.count <= 4096 else { throw CocoaError(.propertyListReadCorrupt) }
        for (key, rule) in rules {
            let parts = key.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, PayrollRegion(rawValue: String(parts[0])) != nil,
                  parts[1].range(of: #"^[A-Z]{3}$"#, options: .regularExpression) != nil else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            try rule.validate()
        }
    }

    func baseRatePerSecond(monthlyBasic: Double, regularWorkdays: Int, referenceSeconds: Double) -> Double {
        guard (try? validate()) != nil else { return 0 }
        let rate: Double
        switch basis {
        case .fixedDays:
            guard monthlyBasic.isFinite, monthlyBasic >= 0 else { return 0 }
            rate = monthlyBasic / fixedDays / standardDailyHours / 3600
        case .monthlyWorkdays:
            guard monthlyBasic.isFinite, monthlyBasic >= 0, regularWorkdays > 0,
                  referenceSeconds.isFinite, referenceSeconds > 0 else { return 0 }
            rate = monthlyBasic / Double(regularWorkdays) / referenceSeconds
        case .daily:
            rate = dailyAmount / standardDailyHours / 3600
        }
        return rate.isFinite && rate >= 0 ? rate : 0
    }
}

extension OvertimePayRule {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try values.decode(String.self, forKey: .basis)
        fixedDays = try values.decodeIfPresent(Double.self, forKey: .fixedDays) ?? 21.75
        let hours = try values.decodeIfPresent(Double.self, forKey: .standardDailyHours) ?? 8
        standardDailyHours = hours
        let oldHourly = try values.decodeIfPresent(Double.self, forKey: .hourlyAmount)
        if let oldHourly, !oldHourly.isFinite || oldHourly < 0 || oldHourly > 1_000_000_000 {
            throw DecodingError.dataCorruptedError(forKey: .hourlyAmount, in: values, debugDescription: "无效的旧版加班时薪")
        }
        let migratedDaily = oldHourly.map { hourly in
            guard let amount = Decimal(string: String(hourly)), let duration = Decimal(string: String(hours)) else { return hourly * hours }
            let result = NSDecimalNumber(decimal: amount * duration).doubleValue
            return result.isFinite ? result : hourly * hours
        }
        if raw == "hourly" {
            guard let oldHourly else {
                throw DecodingError.keyNotFound(CodingKeys.hourlyAmount, .init(codingPath: values.codingPath, debugDescription: "旧版加班时薪缺失"))
            }
            basis = .daily
            dailyAmount = migratedDaily ?? oldHourly * hours
        } else {
            guard let decodedBasis = OvertimePayBasis(rawValue: raw) else {
                throw DecodingError.dataCorruptedError(forKey: .basis, in: values, debugDescription: "无效的加班计薪方式")
            }
            basis = decodedBasis
            dailyAmount = try values.decodeIfPresent(Double.self, forKey: .dailyAmount) ?? migratedDaily ?? 0
        }
        try validate()
    }

    func encode(to encoder: Encoder) throws {
        try validate()
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(basis, forKey: .basis)
        try values.encode(fixedDays, forKey: .fixedDays)
        try values.encode(standardDailyHours, forKey: .standardDailyHours)
        try values.encode(dailyAmount, forKey: .dailyAmount)
    }
}
