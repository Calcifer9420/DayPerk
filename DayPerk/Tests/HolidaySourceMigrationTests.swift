import Foundation
import Testing
@testable import DayPerk

struct HolidaySourceMigrationTests {
    private func defaults() throws -> UserDefaults {
        try #require(TemporaryTestDefaults(domain: "holiday-source-migration-" + UUID().uuidString))
    }

    @Test func legacyAndMismatchedSourceCachesCannotOverrideTheReplacementCalendar() throws {
        let defaults = try defaults()
        let manual = Data(#"{"2026-05-01":true}"#.utf8)
        defaults.set(manual, forKey: "dayperkRegionalDateOverrides")
        let bad = RegionalHoliday(date: "2026-01-03", name: "Legacy cached date", localName: "Legacy cached date", countryCode: "SG", types: ["Public"])
        let wrongSource = RegionalHolidaySnapshot(country: "SG", year: 2027, fetchedAt: .distantFuture,
            holidays: [RegionalHoliday(date: "2027-01-03", name: "Wrong source", localName: "Wrong source", countryCode: "SG", types: ["Public"])], sourceID: "unrecognized")
        defaults.set(try JSONEncoder().encode([RegionalHolidaySnapshot(country: "SG", year: 2026, fetchedAt: .distantFuture, holidays: [bad]), wrongSource]), forKey: "dayperkRegionalHolidays")
        let calendar = RegionalHolidayCalendar(defaults: defaults)
        #expect(!calendar.days(country: "SG", subdivision: "SG").contains { $0.date == "2026-01-03" || $0.date == "2027-01-03" })
        #expect(calendar.days(country: "SG", subdivision: "SG").contains { $0.date == "2026-06-01" })
        #expect(defaults.data(forKey: "dayperkRegionalDateOverrides") == manual)
        let stored = try JSONDecoder().decode([RegionalHolidaySnapshot].self, from: #require(defaults.data(forKey: "dayperkRegionalHolidays")))
        #expect(!stored.isEmpty && stored.allSatisfy(RegionalHolidayCalendar.hasCurrentSource))
        #expect(calendar.overrides(country: "SG", subdivision: "SG", manual: ["2026-05-01": true, "2026-12-02": false])["2026-05-01"] == true)
    }

    @Test func allBundledCountriesHaveExplicitCommerciallyUsableSourceRecords() throws {
        let url = try #require(Bundle.main.url(forResource: "RegionalHolidays", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let snapshots = try JSONDecoder().decode([RegionalHolidaySnapshot].self, from: data)
        let bundledCountries = Set(PayrollCatalog.bundled.holidayProviders.filter { !["china", "macau"].contains($0.kind) }.map(\.country))
        #expect(bundledCountries.isSuperset(of: ["SG", "AU", "US", "CA", "GB", "JP", "KR", "NZ", "DE", "FR", "HK"]))
        #expect(Set(snapshots.map(\.country)) == bundledCountries)
        #expect(snapshots.allSatisfy(RegionalHolidayCalendar.hasCurrentSource))
        #expect(!String(decoding: data, as: UTF8.self).lowercased().contains("nager"))
        #expect(PayrollCatalog.bundled.holidayProviders.allSatisfy {
            $0.kind != "nager" && !$0.url.contains("date.nager.at") && $0.sourceIdentifier?.isEmpty == false
                && $0.sourceName?.isEmpty == false && $0.licenseName?.isEmpty == false
                && $0.licenseURL.flatMap(URL.init(string:))?.scheme == "https"
        })
        #expect(Bundle.main.url(forResource: "RegionalHolidays-Sources", withExtension: "json") != nil)
        let retrievalURL = try #require(Bundle.main.url(forResource: "RegionalHolidays-Retrieval", withExtension: "json"))
        let retrieval = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: retrievalURL)) as? [String: Any])
        let responses = try #require(retrieval["capturedOfficialResponses"] as? [[String: Any]])
        let singapore = responses.filter { ($0["id"] as? String)?.hasPrefix("sg-") == true }
        #expect(Set(singapore.compactMap { $0["id"] as? String }) == Set(["sg-2026", "sg-2027"]))
        #expect(singapore.allSatisfy {
            ($0["url"] as? String).flatMap(URL.init(string:))?.host == "data.gov.sg"
                && ($0["sha256"] as? String)?.count == 64 && ($0["bytes"] as? Int ?? 0) > 1000
        })
        let provider = try #require(PayrollCatalog.bundled.holidayProviders.first { $0.country == "SG" })
        #expect(URL(string: provider.officialURL)?.host == "data.gov.sg")
    }

    @Test func publishedSubstituteDaysAndRecentKoreanAmendmentsAreIncluded() throws {
        let calendar = RegionalHolidayCalendar(defaults: try defaults())
        func contains(_ country: String, _ subdivision: String, _ date: String) -> Bool {
            calendar.days(country: country, subdivision: subdivision).contains { $0.date == date }
        }
        for date in ["2026-05-31", "2026-06-01", "2027-02-08"] { #expect(contains("SG", "SG", date)) }
        for date in ["2026-05-06", "2026-09-22", "2027-03-22"] { #expect(contains("JP", "JP-13", date)) }
        for date in ["2026-05-01", "2026-07-17", "2027-05-03", "2027-07-19", "2027-02-09"] { #expect(contains("KR", "KR", date)) }
        #expect(contains("AU", "AU-NSW", "2026-04-27"))
        #expect(!contains("AU", "AU-VIC", "2026-04-27"))
        #expect(contains("AU", "AU-VIC", "2027-10-01"))
        #expect(contains("AU", "AU-QLD", "2027-08-11"))
        #expect(contains("AU", "AU-WA", "2027-09-27"))
        #expect(contains("NZ", "NZ-AUK", "2027-02-01"))
        #expect(contains("NZ", "NZ-WKO", "2027-02-01"))
        #expect(contains("NZ", "NZ-CAN", "2026-11-13"))
        #expect(!contains("NZ", "NZ-CAN", "2026-09-28"))
        #expect(contains("CA", "CA-BC", "2026-09-30"))
        #expect(!contains("CA", "CA-ON", "2026-09-30"))
        #expect(contains("DE", "DE-BY", "2026-01-06"))
        #expect(!contains("DE", "DE-BE", "2026-01-06"))
        #expect(contains("US", "US-DC", "2027-12-31"))
        #expect(contains("US", "US-DC", "2027-06-18"))
        #expect(!contains("US", "US-CA", "2027-06-18"))
        #expect(!contains("US", "US-TX", "2027-06-18"))
        #expect(!contains("US", "US-CA", "2026-07-03"))
        #expect(contains("US", "US-WA", "2026-07-03"))
        #expect(calendar.days(country: "US", subdivision: "US-CA").contains { $0.date == "2026-03-31" && $0.name == "Farmworkers Day" })
    }

    @Test func officialUKParserPreservesDivisionsAndMergesSharedDates() throws {
        let raw = Data(#"{"england-and-wales":{"events":[{"date":"2026-01-01","title":"New Year"}]},"scotland":{"events":[{"date":"2026-01-01","title":"New Year"},{"date":"2026-01-02","title":"Second January"}]},"northern-ireland":{"events":[{"date":"2026-01-01","title":"New Year"},{"date":"2027-01-01","title":"New Year"}]}}"#.utf8)
        let days = try RegionalHolidayCalendar.ukHolidays(raw, year: 2026)
        #expect(days.count == 2 && Set(days.map(\.id)).count == 2)
        #expect(days.first?.counties == ["GB-ENG", "GB-NIR", "GB-SCT", "GB-WLS"])
        #expect(days.last?.counties == ["GB-SCT"])
        #expect(throws: (any Error).self) { try RegionalHolidayCalendar.ukHolidays(Data("{}".utf8), year: 2026) }
    }

    @Test func officialJapaneseAndHongKongFormatsKeepCivilDatesAndRejectMalformedRows() throws {
        let text = "国民の祝日・休日月日,国民の祝日・休日名称\r\n2026/5/6,休日\r\n2027/3/22,休日\r\n"
        let encoded = try #require(text.data(using: .shiftJIS))
        let days = try RegionalHolidayCalendar.japaneseHolidays(encoded, year: 2026)
        #expect(days.count == 1 && days[0].date == "2026-05-06" && days[0].localName == "休日")
        let malformed = try RegionalHolidayCalendar.japaneseHolidays(Data("2026/2/31,Invalid".utf8), year: 2026)
        #expect(throws: DayPerkInputError.self) { try RegionalHolidayCalendar.validate(malformed, country: "JP", year: 2026) }
        let hk = Data([0xEF, 0xBB, 0xBF]) + Data(#"{"vcalendar":[{"vevent":[{"dtstart":["20261225",{"value":"DATE"}],"summary":"Christmas Day"},{"dtstart":["20271225",{"value":"DATE"}],"summary":"Christmas Day"}]}]}"#.utf8)
        let hkDays = try RegionalHolidayCalendar.hongKongHolidays(hk, year: 2026)
        #expect(hkDays.count == 1 && hkDays[0].date == "2026-12-25")
        #expect(throws: (any Error).self) { try RegionalHolidayCalendar.hongKongHolidays(Data(#"{"vcalendar":[{"vevent":[{"summary":"Missing date"}]}]}"#.utf8), year: 2026) }
    }

    @Test func threeYearWindowAndRegionalRestrictions() throws {
        #expect(Array(HolidayFeed.years(2026)) == [2025, 2026, 2027])
        #expect(Array(HolidayFeed.years(2027)) == [2026, 2027, 2028])
        let csv = """
        Id;Country;StartDate;EndDate;Type;RegionalScope;Name;Subdivisions
        1;IT;2026-06-24;;Public;Local;IT San Giovanni,EN Saint John;TO-FI,LI-GE,PI-TO
        2;IT;2026-06-25;;Public;Local;IT Locale;LI-GE
        3;IT;2025-01-01;;Public;National;IT Capodanno;
        """
        let days = try HolidayFeed.openHolidays(Data(csv.utf8), country: "IT", year: 2026)
        #expect(days.count == 1 && days.first?.counties == ["IT-52", "IT-21"])
        #expect(throws: (any Error).self) { try HolidayFeed.holidays(Data(csv.utf8), country: "IT", year: 2026) }
        #expect(throws: (any Error).self) { try HolidayFeed.openHolidays(Data(csv.utf8), country: "DE", year: 2026) }
    }

    @MainActor @Test func unavailableFutureYearsKeepKnownDatesAndReportFailure() async throws {
        let calendar = RegionalHolidayCalendar(defaults: try defaults())
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let original = try encoder.encode(calendar.snapshots.filter { $0.country == "US" })
        var civil = Calendar(identifier: .gregorian)
        civil.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try #require(civil.date(from: DateComponents(year: 2028, month: 1, day: 5)))
        await calendar.refresh(country: "US", calendar: civil, now: now)
        #expect(!calendar.refreshing && !calendar.errorMessage.isEmpty)
        #expect(calendar.errorMessage.contains("2028") && calendar.errorMessage.contains("2029"))
        #expect(try encoder.encode(calendar.snapshots.filter { $0.country == "US" }) == original)
    }
}
