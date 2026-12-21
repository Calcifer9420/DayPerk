import Foundation

enum ReferenceData {
    static func setting(_ key: String) -> String? {
        let value = ProcessInfo.processInfo.environment[key] ?? Bundle.main.object(forInfoDictionaryKey: key) as? String
        return value?.isEmpty == false ? value : nil
    }

    static let payroll = setting("DAYPERK_PAYROLL_BASE_URL")
    static let holidays = setting("DAYPERK_HOLIDAY_BASE_URL")

    static func endpoint(_ base: String?, path: String) throws -> URL? {
        guard let base else { return nil }
        guard let url = URL(string: base), url.scheme == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else { throw URLError(.badURL) }
        return url.appendingPathComponent(path)
    }

    static func holidayURL(_ country: String, _ year: Int) throws -> URL? {
        try endpoint(holidays, path: "holidays/\(country)/\(year).json")
    }

    private static func load(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url?.scheme == "https",
              http.url?.host == url.host, data.count <= 5_000_000 else { throw URLError(.badServerResponse) }
        return data
    }

    static func catalog() async throws -> PayrollCatalog {
        guard let url = try endpoint(payroll, path: "payroll/v2/catalog.json") else { throw URLError(.badURL) }
        let catalog = try JSONDecoder().decode(PayrollCatalog.self, from: await load(url))
        try catalog.validate()
        guard catalog.updated >= PayrollCatalog.bundled.updated else { throw URLError(.badServerResponse) }
        return catalog
    }

    static func supports(_ policy: RegionalPayrollPolicy) -> Bool {
        payroll != nil ? policy.country != .custom :
            policy.jurisdictionIDs.contains("gb-ruk-tax") && policy.taxYear == 2026 && policy.country == .unitedKingdom
    }

    static func refreshed(_ original: RegionalPayrollPolicy, day: String) async throws -> RegionalPayrollPolicy {
        guard supports(original) else { throw URLError(.unsupportedURL) }
        if payroll != nil {
            guard let policy = try await catalog().policy(id: original.id, on: day),
                  policy.country == original.country, policy.currency == original.currency,
                  policy.effectiveEmploymentKind == original.effectiveEmploymentKind,
                  policy.validFrom <= day, day <= policy.validThrough else { throw URLError(.badServerResponse) }
            return policy
        }
        let url = URL(string: "https://www.gov.uk/api/content/guidance/rates-and-thresholds-for-employers-2026-to-2027")!
        return try ukPolicy(original, data: await load(url))
    }

    static func ukPolicy(_ original: RegionalPayrollPolicy, data: Data) throws -> RegionalPayrollPolicy {
        struct Page: Decodable {
            struct Details: Decodable { let body: String }
            let details: Details
        }
        let body = try JSONDecoder().decode(Page.self, from: data).details.body
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let invalid = URLError(.cannotParseResponse)
        guard body.contains("6 April 2026 to 5 April 2027"), original.taxYear == 2026,
              original.jurisdictionIDs.contains("gb-ruk-tax"),
              let start = body.range(of: "England and Northern Ireland")?.upperBound,
              let end = body[start...].range(of: "Scotland")?.lowerBound,
              let tax = original.taxes.firstIndex(where: { $0.id == "ukIncomeTax" }),
              let ni = original.contributions.firstIndex(where: { $0.id == "nationalInsurance" }) else { throw invalid }
        let england = String(body[start..<end])
        func number(_ text: String, _ prefix: String, _ suffix: String) throws -> Double {
            guard let tail = text.range(of: prefix)?.upperBound,
                  let stop = text[tail...].range(of: suffix)?.lowerBound,
                  let value = Double(text[tail..<stop].replacingOccurrences(of: ",", with: "")),
                  value.isFinite, value > 0, value < 1_000_000 else { throw invalid }
            return value
        }
        let basic = try number(england, "Up to £", " ")
        let higher = try number(england, "Above £", " ")
        func threshold(_ label: String) throws -> Int {
            guard let start = body.range(of: label)?.upperBound,
                  let end = body[start...].range(of: " per year")?.lowerBound,
                  let amount = body[start..<end].split(separator: "£").last,
                  let value = Int(amount.replacingOccurrences(of: ",", with: "")), (1...999999).contains(value) else { throw invalid }
            return value
        }
        let floor = try threshold("Primary threshold £")
        let cap = try threshold("Upper earnings limit £")
        guard basic < higher, floor < cap, body.contains("Student loan deductions 9%"),
              let row = body.range(of: "Balance of earnings above upper earnings limit A 0% ")?.upperBound else { throw invalid }
        let rates = body[row...].split(separator: " ").prefix(2).compactMap { token -> Double? in
            guard token.last == "%", let value = Double(token.dropLast()), (0...100).contains(value) else { return nil }
            return value / 100
        }
        guard rates.count == 2 else { throw invalid }
        var result = original
        result.taxes[tax].bands = try zip(["Basic", "Higher", "Additional"], [0, basic, higher]).map { label, lower in
            let rate = try number(england, "\(label) tax rate ", "%")
            guard rate <= 100 else { throw invalid }
            return TaxBand(lower: lower, rate: rate / 100)
        }
        result.contributions[ni].employeeFormula = "\(rates[0]) * clamp(base - \(floor), 0, \(cap - floor)) + \(rates[1]) * max(0, base - \(cap))"
        for plan in [1, 2, 4, 5] {
            guard let index = result.contributions.firstIndex(where: { $0.id == "studentLoan\(plan)" }) else { continue }
            result.contributions[index].floor = try number(body, "threshold for student loan plan \(plan) £", " per year")
        }
        result.unverified.removeAll { $0.hasPrefix("2026-27 student loan repayment thresholds") }
        try result.validate()
        return result
    }
}
