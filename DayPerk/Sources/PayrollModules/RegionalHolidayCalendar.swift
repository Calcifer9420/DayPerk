import Combine
import Foundation

struct RegionalHoliday: Codable, Identifiable, Equatable {
    var date: String
    var name: String
    var localName: String
    var countryCode: String
    var counties: [String]?
    var types: [String]
    var id: String { date + name }
}

struct RegionalHolidaySnapshot: Codable {
    var country: String
    var year: Int
    var fetchedAt: Date
    var holidays: [RegionalHoliday]
    var sourceID: String? = nil
    var sourceUpdatedAt: String? = nil
}

final class RegionalHolidayCalendar: ObservableObject {
    static let shared = RegionalHolidayCalendar()
    @Published private(set) var snapshots: [RegionalHolidaySnapshot]
    @Published private(set) var refreshing = false
    @Published private(set) var errorMessage = ""
    private let defaults: any UserDataPreferences

    init(defaults: any UserDataPreferences = UserDataStore.shared) {
        self.defaults = defaults
        let previous = defaults.storedList(RegionalHolidaySnapshot.self, forKey: "dayperkRegionalHolidays") ?? []
        let stored = previous.filter(Self.hasCurrentSource)
        let bundled = Bundle.main.url(forResource: "RegionalHolidays", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([RegionalHolidaySnapshot].self, from: $0) } ?? []
        let macau = [2026, 2027].compactMap { year in
            (try? MacauPublicHolidays.days(year: year)).map {
                RegionalHolidaySnapshot(country: "MO", year: year, fetchedAt: Date(timeIntervalSince1970: 0), holidays: $0,
                    sourceID: Self.provider(for: "MO")?.sourceIdentifier)
            }
        }
        snapshots = stored + (bundled + macau).filter(Self.hasCurrentSource).filter { item in !stored.contains { $0.country == item.country && $0.year == item.year } }
        if previous.count != stored.count, let data = try? JSONEncoder().encode(snapshots) {
            defaults.set(data, forKey: "dayperkRegionalHolidays")
        }
    }

    func reloadFromStorage() { snapshots = RegionalHolidayCalendar(defaults: defaults).snapshots }

    func days(country: String, subdivision: String) -> [RegionalHoliday] {
        snapshots.filter { $0.country == country }.flatMap(\.holidays).filter { day in
            day.types.contains("Public") && (day.counties == nil || day.counties?.contains(subdivision) == true)

                && !(country == "NZ" && subdivision == "NZ-CAN" && day.localName == "Dominion Day")
        }
    }

    func overrides(country: String, subdivision: String, manual: [String: Bool]) -> [String: Bool] {
        var value = Dictionary(days(country: country, subdivision: subdivision).map { ($0.date, false) }, uniquingKeysWith: { a, _ in a })
        manual.forEach { value[$0.key] = $0.value }
        return value
    }

    @MainActor func refresh(country: String, calendar: Calendar, now: Date = Date()) async {
        guard !refreshing, let provider = Self.provider(for: country),
              ["official-bundled", "govuk", "japan", "hongkong", "france", "macau"].contains(provider.kind) else { return }
        refreshing = true; errorMessage = ""
        defer { refreshing = false }
        let year = calendar.component(.year, from: now)
        var failures: [String] = []
        var shared: Result<Data, Error>?
        var updated = snapshots
        for target in HolidayFeed.years(year) {
            var source = provider.sourceIdentifier
            do {
                let days: [RegionalHoliday]
                if let url = try ReferenceData.holidayURL(country, target) {
                    let data = try await Self.download(url.absoluteString)
                    let snapshot = try JSONDecoder().decode(RegionalHolidaySnapshot.self, from: data)
                    guard snapshot.country == country, snapshot.year == target, Self.hasCurrentSource(snapshot) else {
                        throw URLError(.cannotParseResponse)
                    }
                    days = snapshot.holidays
                    source = snapshot.sourceID ?? source
                } else if provider.kind == "official-bundled", HolidayFeed.supplementalURL(country) == nil {
                    guard snapshots.contains(where: { $0.country == country && $0.year == target }) else {
                        throw DayPerkInputError(message: L10n.format("holiday.reference_year_unavailable", String(target)))
                    }
                    continue
                } else if provider.kind == "macau" {
                    days = try MacauPublicHolidays.days(year: target)
                } else if provider.kind == "france" {
                    let template = provider.url.replacingOccurrences(of: "{year}", with: String(target))
                    let national = try await Self.download(template.replacingOccurrences(of: "{zone}", with: "metropole"))
                    let regional = try await Self.download(template.replacingOccurrences(of: "{zone}", with: "alsace-moselle"))
                    days = try Self.frenchHolidays(national: national, alsaceMoselle: regional)
                } else {
                    let feed = provider.kind == "official-bundled" ? HolidayFeed.supplementalURL(country) : nil
                    if shared == nil {
                        do { shared = .success(try await Self.download(feed ?? provider.url)) }
                        catch { shared = .failure(error) }
                    }
                    guard let data = try shared?.get() else { throw URLError(.badServerResponse) }
                    switch provider.kind {
                    case "govuk": days = try Self.ukHolidays(data, year: target)
                    case "japan": days = try Self.japaneseHolidays(data, year: target)
                    case "hongkong": days = try Self.hongKongHolidays(data, year: target)
                    default:
                        guard let feed else { throw URLError(.badURL) }
                        source = feed
                        days = try HolidayFeed.holidays(data, country: country, year: target)
                    }
                }
                try Self.validate(days, country: country, year: target)
                updated.removeAll { $0.country == country && $0.year == target }
                updated.append(RegionalHolidaySnapshot(country: country, year: target, fetchedAt: now, holidays: days,
                    sourceID: source, sourceUpdatedAt: source == provider.sourceIdentifier ? provider.sourceUpdatedAt : nil))
            } catch { failures.append("\(target): \(error.localizedDescription)") }
        }
        snapshots = updated
        if let data = try? JSONEncoder().encode(snapshots) { defaults.set(data, forKey: "dayperkRegionalHolidays") }
        errorMessage = failures.joined(separator: "\n")
    }

    private static func provider(for country: String) -> HolidayProviderConfiguration? {
        PayrollCatalog.bundled.holidayProviders.first { $0.country == country }
    }

    static func hasCurrentSource(_ snapshot: RegionalHolidaySnapshot) -> Bool {
        guard let expected = provider(for: snapshot.country)?.sourceIdentifier,
              let id = snapshot.sourceID, id == expected || id == HolidayFeed.supplementalURL(snapshot.country) else { return false }
        return (try? validate(snapshot.holidays, country: snapshot.country, year: snapshot.year)) != nil
    }

    static func ukHolidays(_ data: Data, year: Int) throws -> [RegionalHoliday] {
        struct Event: Decodable { var title: String; var date: String }
        struct Division: Decodable { var events: [Event] }
        let divisions = try JSONDecoder().decode([String: Division].self, from: data)
        let regions = ["england-and-wales": ["GB-ENG", "GB-WLS"], "scotland": ["GB-SCT"], "northern-ireland": ["GB-NIR"]]
        guard regions.keys.allSatisfy({ divisions[$0] != nil }) else { throw URLError(.cannotParseResponse) }
        let dates = regions.keys.sorted().flatMap { division in
            divisions[division]!.events.filter { $0.date.hasPrefix("\(year)-") }.map {
                RegionalHoliday(date: $0.date, name: $0.title, localName: $0.title, countryCode: "GB", counties: regions[division], types: ["Public"])
            }
        }
        let merged = dates.reduce(into: [String: RegionalHoliday]()) { values, holiday in
            var combined = values[holiday.id] ?? holiday
            combined.counties = Array(Set((combined.counties ?? []) + (holiday.counties ?? []))).sorted()
            values[holiday.id] = combined
        }
        return merged.values.sorted { ($0.date, $0.name) < ($1.date, $1.name) }
    }

    static func japaneseHolidays(_ data: Data, year: Int) throws -> [RegionalHoliday] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .shiftJIS) else { throw URLError(.cannotDecodeContentData) }
        return try text.split(whereSeparator: \.isNewline).compactMap { row in
            let fields = row.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2, fields[0].hasPrefix("\(year)/") else { return nil }
            let parts = fields[0].split(separator: "/").compactMap { Int($0) }
            guard parts.count == 3, !fields[1].isEmpty else { throw URLError(.cannotParseResponse) }
            let date = String(format: "%04d-%02d-%02d", parts[0], parts[1], parts[2])
            return RegionalHoliday(date: date, name: String(fields[1]), localName: String(fields[1]), countryCode: "JP", types: ["Public"])
        }
    }

    static func hongKongHolidays(_ data: Data, year: Int) throws -> [RegionalHoliday] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let calendars = root["vcalendar"] as? [[String: Any]],
              let events = calendars.first?["vevent"] as? [[String: Any]] else { throw URLError(.cannotParseResponse) }
        return try events.compactMap { event in
            guard let start = (event["dtstart"] as? [Any])?.first as? String,
                  let name = event["summary"] as? String, start.count == 8 else { throw URLError(.cannotParseResponse) }
            guard start.hasPrefix(String(year)) else { return nil }
            let date = String(start.prefix(4)) + "-" + String(start.dropFirst(4).prefix(2)) + "-" + String(start.suffix(2))
            return RegionalHoliday(date: date, name: name, localName: name, countryCode: "HK", types: ["Public"])
        }.sorted { $0.date < $1.date }
    }

    private static func download(_ address: String) async throws -> Data {
        guard let url = URL(string: address), url.scheme == "https" else { throw URLError(.badURL) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue(address.hasSuffix(".csv") ? "text/csv, text/plain, */*" : "application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000 else { throw URLError(.badServerResponse) }
        return data
    }

    static func frenchHolidays(national: Data, alsaceMoselle: Data) throws -> [RegionalHoliday] {
        let decoder = JSONDecoder()
        let common = try decoder.decode([String: String].self, from: national)
        let regional = try decoder.decode([String: String].self, from: alsaceMoselle)
        guard !common.isEmpty, !regional.isEmpty, common.allSatisfy({ regional[$0.key] == $0.value }) else {
            throw DayPerkInputError(message: L10n.text("ui.invalid_holiday_data_the_previous_c.79c23bfd"))
        }
        return (common.map { RegionalHoliday(date: $0.key, name: $0.value, localName: $0.value, countryCode: "FR", types: ["Public"]) }
            + regional.filter { common[$0.key] == nil }.map {
                RegionalHoliday(date: $0.key, name: $0.value, localName: $0.value, countryCode: "FR", counties: ["FR-57", "FR-67", "FR-68"], types: ["Public"])
            }).sorted { $0.date < $1.date }
    }

    nonisolated static func validate(_ days: [RegionalHoliday], country: String, year: Int) throws {
        guard !days.isEmpty, days.count < 1000, days.allSatisfy({ day in
            day.countryCode == country && day.date.hasPrefix("\(year)-") && ChinaHolidayCalendar.date(day.date) != nil && !day.name.isEmpty
        }) else { throw DayPerkInputError(message: L10n.text("ui.invalid_holiday_data_the_previous_c.79c23bfd")) }
    }
}
