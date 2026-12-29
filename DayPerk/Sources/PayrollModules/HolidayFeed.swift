import Foundation

enum HolidayFeed {
    static func years(_ year: Int) -> ClosedRange<Int> { (year - 1)...(year + 1) }

    static func supplementalURL(_ country: String) -> String? {
        switch country {
        case "SG": return "https://data.gov.sg/api/action/datastore_search?resource_id=d_8ef23381f9417e4d4254ee8b4dcdb176&limit=1000"
        case "DE", "ES", "IT", "NL":
            return "https://raw.githubusercontent.com/openpotato/openholidaysapi.data/main/src/\(country.lowercased())/holidays/holidays.public.csv"
        default: return nil
        }
    }

    static func holidays(_ data: Data, country: String, year: Int) throws -> [RegionalHoliday] {
        var days = try country == "SG" ? singapore(data, year: year) : openHolidays(data, country: country, year: year)
        guard days.count >= 8, days.contains(where: { $0.date == "\(year)-01-01" && $0.counties == nil }),
              days.contains(where: { $0.date == "\(year)-12-25" && $0.counties == nil }) else {
            throw DayPerkInputError(message: L10n.text("holiday.year_unavailable"))
        }
        if country == "IT", year >= 2026 {
            days.removeAll { $0.date == "\(year)-10-04" }
            days.append(RegionalHoliday(date: "\(year)-10-04", name: "Saint Francis of Assisi", localName: "San Francesco d’Assisi", countryCode: country, types: ["Public"]))
            days.sort { $0.date < $1.date }
        }
        try RegionalHolidayCalendar.validate(days, country: country, year: year)
        return days
    }

    private static func singapore(_ data: Data, year: Int) throws -> [RegionalHoliday] {
        struct Response: Decodable {
            struct Result: Decodable {
                struct Record: Decodable { let date, holiday: String }
                let records: [Record]
                let total: Int
            }
            let success: Bool
            let result: Result
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.success, response.result.total == response.result.records.count else { throw URLError(.cannotParseResponse) }
        return response.result.records.filter { $0.date.hasPrefix("\(year)-") }.map {
            RegionalHoliday(date: $0.date, name: $0.holiday, localName: $0.holiday, countryCode: "SG", types: ["Public"])
        }
    }

    static func openHolidays(_ data: Data, country: String, year: Int) throws -> [RegionalHoliday] {
        guard let text = String(data: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
        let rows = text.split(whereSeparator: \.isNewline)
        guard let first = rows.first else { throw URLError(.cannotParseResponse) }
        let header = first.split(separator: ";")
        guard let region = header.firstIndex(of: "Country"), let start = header.firstIndex(of: "StartDate"),
              let end = header.firstIndex(of: "EndDate"), let type = header.firstIndex(of: "Type"),
              let name = header.firstIndex(of: "Name") else { throw URLError(.cannotParseResponse) }
        let scope = header.firstIndex(of: "Subdivisions")
        guard country == "NL" || scope != nil else { throw URLError(.cannotParseResponse) }
        let italianCities = ["PI-TO":"IT-21", "LO-MI":"IT-25", "ER-BO":"IT-45", "TO-FI":"IT-52", "LA-RM":"IT-62", "CM-NA":"IT-72"]
        return try rows.dropFirst().compactMap { row in
            let fields = row.split(separator: ";", omittingEmptySubsequences: false)
            guard fields.count == header.count, fields[region] == country else { throw URLError(.cannotParseResponse) }
            guard fields[start].hasPrefix("\(year)-"), fields[type] == "Public" else { return nil }
            guard fields[end].isEmpty || fields[end] == fields[start] else { throw URLError(.cannotParseResponse) }
            var counties: [String]?
            if let scope, !fields[scope].isEmpty {
                let codes = fields[scope].split(separator: ",").compactMap { code -> String? in
                    country == "IT" ? italianCities[String(code)] : country + "-" + code
                }
                guard !codes.isEmpty else { return nil }
                counties = codes
            }
            let names = fields[name].trimmingCharacters(in: CharacterSet(charactersIn: "\"")).split(separator: ",")
            guard let local = names.first, local.count > 3 else { throw URLError(.cannotParseResponse) }
            let english = names.first { $0.hasPrefix("EN ") } ?? local
            if country == "NL", local == "NL Goede vrijdag" || local == "NL Bevrijdingsdag" { return nil }
            return RegionalHoliday(date: String(fields[start]), name: String(english.dropFirst(3)),
                localName: String(local.dropFirst(3)), countryCode: country, counties: counties, types: ["Public"])
        }
    }
}
