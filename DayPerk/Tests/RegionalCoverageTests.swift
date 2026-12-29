import Foundation
import Testing
@testable import DayPerk

private final class PayrollVectorResourceAnchor {}

struct RegionalCoverageTests {
    private static let bundledYears = [2026, 2027]
    private static let unitsPerUSDollar: [String: Double] = [
        "USD": 1, "CAD": 1.4, "EUR": 0.9, "GBP": 0.8, "AUD": 1.5, "NZD": 1.7, "SGD": 1.3, "HKD": 7.8, "MOP": 8,
        "JPY": 150, "KRW": 1400, "MYR": 4.5, "THB": 34, "VND": 26000, "PHP": 58, "IDR": 16000,
    ]

    @Test func everyLocationCountryHasAHolidaySourceForTheBundledYears() throws {
        let catalog = PayrollCatalog.bundled
        let calendar = RegionalHolidayCalendar(defaults: try #require(TemporaryTestDefaults(domain: "regional-coverage-\(UUID())")))
        #expect(!catalog.locations.isEmpty)
        for location in catalog.locations {
            let country = location.country.rawValue
            #expect(catalog.holidayProviders.contains { $0.country == country }, "\(location.id) 没有节假日来源")
            for year in Self.bundledYears {
                let days = calendar.days(country: country, subdivision: location.subdivision).filter { $0.date.hasPrefix("\(year)-") }
                #expect(days.count >= 5, "\(location.id) \(year) 只有 \(days.count) 个公众假期")
            }
        }
        for year in Self.bundledYears {
            #expect(ChinaHolidayCalendar.bundledPlans().contains { $0.year == year })
        }
    }

    @Test func bundledHolidaySnapshotsMatchTheirProviders() throws {
        let catalog = PayrollCatalog.bundled
        let url = try #require(Bundle.main.url(forResource: "RegionalHolidays", withExtension: "json"))
        let snapshots = try JSONDecoder().decode([RegionalHolidaySnapshot].self, from: Data(contentsOf: url))
        for provider in catalog.holidayProviders where provider.kind == "official-bundled" {
            for year in Self.bundledYears {
                let snapshot = try #require(snapshots.first { $0.country == provider.country && $0.year == year }, "\(provider.country) \(year)")
                #expect(RegionalHolidayCalendar.hasCurrentSource(snapshot), "\(provider.country) \(year)")
            }
        }
        #expect(snapshots.allSatisfy(RegionalHolidayCalendar.hasCurrentSource))
    }

    @Test func everyLocationProducesAPlausibleEstimateAtMiddleAndHighPay() throws {
        let catalog = PayrollCatalog.bundled
        let calculator = InternationalPayrollCalculator()
        for day in ["2026-06-30", "2027-03-31"] {
            for location in catalog.locations {
                let policy = try #require(catalog.policy(id: location.id, on: day), "\(location.id) \(day)")
                let rate = try #require(Self.unitsPerUSDollar[policy.currency], "\(policy.currency)")
                for monthly in [5000 * rate, 50000 * rate] {
                    var input = RegionalPayInput(amount: monthly, frequency: .monthly)
                    for spec in policy.inputs where spec.required { input.values[spec.id] = monthly * 0.05 }
                    let result = try calculator.estimate(input: input, policy: policy)
                    #expect(result.cashNet > 0 && result.cashNet < result.annualGross, "\(location.id) \(day) \(monthly): \(result.cashNet)")
                    #expect(result.annualTax > 0 || monthly < 6000 * rate, "\(location.id) \(day) \(monthly) 没有税")
                }
                var literal = RegionalPayInput(amount: 5000, frequency: .monthly)
                for spec in policy.inputs where spec.required { literal.values[spec.id] = 250 }
                let small = try calculator.estimate(input: literal, policy: policy)
                #expect(small.cashNet >= 0 && small.cashNet <= small.annualGross, "\(location.id) \(day) 5000")
            }
        }
    }

    @Test func publishedExamplesMatchTheCatalog() throws {
        let anchor = Bundle(for: PayrollVectorResourceAnchor.self)
        let url = try #require(anchor.url(forResource: "PayrollTestVectors", withExtension: "json"))
        let vectors = try JSONDecoder().decode([PayrollVector].self, from: Data(contentsOf: url))
        #expect(vectors.count >= 60)
        let catalog = PayrollCatalog.bundled
        let calculator = InternationalPayrollCalculator()
        for country in Set(catalog.locations.map(\.country)) {
            #expect(vectors.contains { vector in catalog.locations.contains { $0.id == vector.location && $0.country == country } }, "\(country.rawValue) 缺少手算样例")
        }
        for vector in vectors {
            let policy = try #require(catalog.policy(id: vector.location, on: vector.date ?? "2026-06-30"), "\(vector.location)")
            let frequency = try #require(PayFrequency(rawValue: vector.input.frequency))
            var input = RegionalPayInput(amount: vector.input.amount, frequency: frequency, annualBonus: vector.input.bonus ?? 0)
            for (key, value) in vector.input.personal ?? [:] {
                switch value {
                case .text(let choice): input.choices[key] = choice
                case .number(let number): input.values[key] = number
                }
            }
            let result = try calculator.estimate(input: input, policy: policy)
            var actual: [String: Double] = ["gross": result.annualGross, "withheldTax": result.withheldTax, "setAsideTax": result.setAsideTax,
                                            "cashNet": result.paycheckNet, "netAfterSetAside": result.cashNet]
            for line in result.frozenLines {
                actual[line.id] = line.employee
                actual[line.id + "_employer"] = line.employer
            }
            for tax in result.taxes { actual[tax.id] = tax.amount }
            for (key, expected) in vector.expect {
                let tolerance = max(vector.tolerance ?? 0.01, abs(expected) * (vector.relativeTolerance ?? 0))
                let value = actual[key]
                #expect(value.map { abs($0 - expected) <= tolerance } == true, "\(vector.location) \(key): 期望 \(expected)，实际 \(String(describing: value))；\(vector.source)")
            }
        }
    }
}

private struct PayrollVector: Decodable {
    enum PersonalValue: Decodable {
        case text(String), number(Double)
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self) { self = .text(text) } else { self = .number(try container.decode(Double.self)) }
        }
    }
    struct Input: Decodable {
        var amount: Double
        var frequency: String
        var bonus: Double?
        var personal: [String: PersonalValue]?
    }
    var location: String
    var date: String?
    var input: Input
    var expect: [String: Double]
    var tolerance: Double?
    var relativeTolerance: Double?
    var source: String
}

struct LiveHolidaySourceTests {
    static let enabled = ProcessInfo.processInfo.environment["DAYPERK_LIVE_NETWORK_TESTS"] == "1"
    static let networkCountries = PayrollCatalog.bundled.holidayProviders
        .filter { ["govuk", "japan", "hongkong", "france"].contains($0.kind) || HolidayFeed.supplementalURL($0.country) != nil }.map(\.country).sorted()

    @MainActor @Test(.enabled(if: enabled), arguments: networkCountries)
    func officialProviderServesThreeYears(country: String) async throws {
        let store = try #require(TemporaryTestDefaults(domain: "live-holidays-\(country)-\(UUID())"))
        let calendar = RegionalHolidayCalendar(defaults: store)
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = TimeZone(identifier: "UTC")!
        let now = Date()
        let year = civil.component(.year, from: now)
        await calendar.refresh(country: country, calendar: civil, now: now)
        calendar.reloadFromStorage()
        if country == "ES", calendar.errorMessage.contains("2027") {
            #expect(calendar.snapshots.contains { $0.country == country && $0.year == 2027 && $0.fetchedAt != now })
        } else {
            #expect(calendar.errorMessage.isEmpty, "\(country): \(calendar.errorMessage)")
        }
        for target in (year - 1)...(year + 1) {
            if country == "ES", target == 2027, calendar.errorMessage.contains("2027") { continue }
            let snapshot = try #require(calendar.snapshots.first { $0.country == country && $0.year == target && $0.fetchedAt == now }, "\(country) \(target)")
            try RegionalHolidayCalendar.validate(snapshot.holidays, country: country, year: target)
            if country == "IT", target >= 2026 {
                #expect(snapshot.holidays.contains { $0.date == "\(target)-10-04" && $0.counties == nil })
            }
            if country == "NL" { #expect(!snapshot.holidays.contains { $0.date == "\(target)-05-05" }) }
            #expect(snapshot.holidays.count >= 8, "\(country) \(target): \(snapshot.holidays.count)")
        }
    }

    @MainActor @Test(.enabled(if: enabled)) func mainlandChinaProviderServesThreeYears() async throws {
        let calendar = ChinaHolidayCalendar(defaults: try #require(TemporaryTestDefaults(domain: "live-holidays-CN-\(UUID())")))
        let now = Date()
        let year = ChinaHolidayCalendar.calendar.component(.year, from: now)
        _ = await calendar.refresh(overrides: [:], now: now)
        #expect(!calendar.hasRefreshFailures, "\(calendar.result)")
        for target in (year - 1)...(year + 1) {
            let plan = try #require(calendar.cache.plans[target])
            #expect(try plan.validated(for: target).days.count >= 8)
        }
        #expect(calendar.cache.updatedAt != nil)
    }
}
