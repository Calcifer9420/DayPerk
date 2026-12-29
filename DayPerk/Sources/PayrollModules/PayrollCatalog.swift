import Foundation

struct HolidayProviderConfiguration: Codable {
    var country: String
    var kind: String
    var url: String
    var officialURL: String
    var sourceName: String? = nil
    var licenseName: String? = nil
    var licenseURL: String? = nil
    var sourceUpdatedAt: String? = nil
    var sourceIdentifier: String? = nil
}

struct PayrollCatalog: Codable {
    static let supportedVersion = 2
    var version: Int
    var updated: String
    var jurisdictions: [PayrollJurisdiction]
    var locations: [PayrollCatalogLocation]
    var mainlandChinaCities: [CityPayrollTemplate]
    var holidayProviders: [HolidayProviderConfiguration]

    static let empty = Self(version: supportedVersion, updated: "", jurisdictions: [], locations: [], mainlandChinaCities: [], holidayProviders: [])

    static let bundled: Self = {
        guard let url = Bundle.main.url(forResource: "PayrollCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url), let catalog = try? JSONDecoder().decode(Self.self, from: data),
              (try? catalog.validate()) != nil else { return .empty }
        return catalog
    }()

    static var today: String { WorkPlan.dayKey(Date(), calendar: Calendar(identifier: .gregorian)) }

    private final class DailyPresets {
        let policies: [RegionalPayrollPolicy]
        init(day: String) { policies = PayrollCatalog.bundled.presets(on: day) }
    }

    private static let cache: NSCache<NSString, DailyPresets> = {
        let cache = NSCache<NSString, DailyPresets>()
        cache.countLimit = 1
        return cache
    }()

    func presets(on day: String) -> [RegionalPayrollPolicy] {
        locations.compactMap { policy(id: $0.id, on: day) }.filter { $0.isSelectable(on: day) }
    }

    static func selectableRegions(including current: PayrollRegion) -> [PayrollRegion] {
        let supported = Set(bundledPolicies.map(\.country))
        return PayrollRegion.allCases.filter { $0 == .custom || $0 == .china || $0 == current || supported.contains($0) }
    }

    static var bundledPolicies: [RegionalPayrollPolicy] {
        let day = today
        if let presets = cache.object(forKey: day as NSString) { return presets.policies }
        let presets = DailyPresets(day: day)
        cache.setObject(presets, forKey: day as NSString)
        return presets.policies
    }

    static func bundledPolicies(for region: PayrollRegion) -> [RegionalPayrollPolicy] {
        bundledPolicies.filter { $0.country == region }
    }

    var policies: [RegionalPayrollPolicy] {
        let today = WorkPlan.dayKey(Date(), calendar: Calendar(identifier: .gregorian))
        return locations.compactMap { policy(id: $0.id, on: today) }
    }

    func policies(for region: PayrollRegion) -> [RegionalPayrollPolicy] { policies.filter { $0.country == region } }

    func edition(_ id: String, on day: String) -> PayrollJurisdiction? {
        let editions = jurisdictions.filter { $0.id == id }.sorted { $0.validFrom < $1.validFrom }
        return editions.last { $0.validFrom <= day && $0.unverified.isEmpty }
            ?? editions.last { $0.validFrom <= day } ?? editions.first
    }

    func policy(id: String, on day: String) -> RegionalPayrollPolicy? {
        guard let location = locations.first(where: { $0.id == id }) else { return nil }
        let parts = location.jurisdictions.compactMap { edition($0, on: day) }
        guard parts.count == location.jurisdictions.count, let primary = parts.first else { return nil }
        var policy = RegionalPayrollPolicy(id: location.id, country: location.country, city: location.city, subdivision: location.subdivision,
            subdivisionName: location.subdivisionName ?? "", currency: location.currency, timeZone: location.timeZone, taxYear: primary.taxYear,
            taxYearStartMonth: primary.taxYearStartMonth, taxYearStartDay: primary.taxYearStartDay,
            validFrom: parts.map(\.validFrom).max() ?? primary.validFrom, validThrough: parts.map(\.validThrough).min() ?? primary.validThrough,
            sources: [], assumptions: location.assumptions ?? [], employmentKind: location.employmentKind, jurisdictionIDs: location.jurisdictions)
        if parts.contains(where: { $0.validThrough < day }) {
            policy.assumptions.append("payroll.estimate_carry_forward")
        }
        for part in parts {
            for source in part.sources where !policy.sources.contains(source) { policy.sources.append(source) }
            for text in part.assumptions where !policy.assumptions.contains(text) { policy.assumptions.append(text) }
            policy.unverified += part.unverified.filter { !policy.unverified.contains($0) }
            policy.regularFormula = policy.regularFormula ?? part.regularFormula
            policy.values.merge(part.values) { current, _ in current }
            policy.functions.merge(part.functions) { current, _ in current }
            policy.inputs += part.inputs.filter { spec in !policy.inputs.contains { $0.id == spec.id } }
            policy.deductions += part.deductions
            policy.contributions += part.contributions
            policy.taxes += part.taxes
        }
        return policy
    }

    func validate() throws {
        let invalid = DayPerkInputError(message: L10n.text("ui.invalid_policy_catalog.1971a1cb"))
        guard version == Self.supportedVersion, Set(locations.map(\.id)).count == locations.count,
              Set(jurisdictions.map { $0.id + "@" + $0.validFrom }).count == jurisdictions.count,
              jurisdictions.allSatisfy({ !$0.sources.isEmpty && $0.validFrom <= $0.validThrough }) else { throw invalid }
        let known = Set(jurisdictions.map(\.id))
        guard locations.allSatisfy({ !$0.jurisdictions.isEmpty && $0.jurisdictions.allSatisfy(known.contains) && $0.country != .china && $0.country != .custom }) else { throw invalid }
        guard Set(mainlandChinaCities.map(\.id)).count == mainlandChinaCities.count, !mainlandChinaCities.isEmpty,
              mainlandChinaCities.allSatisfy({ !$0.sources.isEmpty && $0.province != nil && $0.values.values.allSatisfy { $0.isFinite && $0 >= 0 } }) else {
            throw DayPerkInputError(message: L10n.text("ui.invalid_mainland_china_city_presets.7baedc3a"))
        }
        for location in locations {
            for day in Set(jurisdictions.filter { location.jurisdictions.contains($0.id) }.map(\.validFrom)) {
                try policy(id: location.id, on: day)?.validate()
            }
        }
    }
}
