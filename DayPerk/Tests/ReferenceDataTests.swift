import Foundation
import Testing
@testable import DayPerk

struct ReferenceDataTests {
    @Test func routesAreIndependentAndRequireHTTPS() throws {
        #expect(try ReferenceData.endpoint(nil, path: "test") == nil)
        #expect(try ReferenceData.endpoint("https://example.org/api", path: "holidays/CN/2027.json")?.absoluteString == "https://example.org/api/holidays/CN/2027.json")
        for address in ["http://example.org", "https://test@example.org", "https://example.org?q=1", "file:///tmp"] {
            #expect(throws: URLError.self) { try ReferenceData.endpoint(address, path: "test") }
        }
        #expect(!ReferenceData.supports(.custom))
    }

    private func england() throws -> RegionalPayrollPolicy {
        let catalog = PayrollCatalog.bundled
        let city = try #require(catalog.locations.first { $0.jurisdictions.contains("gb-ruk-tax") })
        return try #require(catalog.policy(id: city.id, on: "2026-12-21"))
    }

    @Test func incompleteDataFailsClosed() throws {
        let policy = try england()
        #expect(throws: URLError.self) {
            try ReferenceData.ukPolicy(policy, data: Data(#"{"details":{"body":"6 April 2026 to 5 April 2027"}}"#.utf8))
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["DAYPERK_LIVE_NETWORK_TESTS"] == "1"))
    func govUKProvidesCurrentRates() async throws {
        let policy = try await ReferenceData.refreshed(england(), day: "2026-12-21")
        #expect(policy.taxes.first { $0.id == "ukIncomeTax" }?.bands.map(\.rate) == [0.2, 0.4, 0.45])
        #expect(policy.contributions.first { $0.id == "nationalInsurance" }?.employeeFormula == "0.08 * clamp(base - 12570, 0, 37700) + 0.02 * max(0, base - 50270)")
        #expect(policy.contributions.first { $0.id == "studentLoan1" }?.floor == 26900)
    }
}
