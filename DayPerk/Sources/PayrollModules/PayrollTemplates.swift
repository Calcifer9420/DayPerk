import Combine
import CryptoKit
import Foundation

struct PayrollLocation: Codable, Equatable, Identifiable {
    var id: String
    var parentID: String?
    var name: String
    var country: PayrollRegion
    var kind: String
    var displayName: String {
        if id == "country." + country.rawValue { return country.name }
        return PayrollTemplateCatalog.locationIDs.contains(id) ? L10n.text(name) : name
    }
}

struct PayrollTemplate: Codable, Identifiable {
    var id: String
    var name: String
    var locationID: String
    var region: PayrollRegion
    var policy: RegionalPayrollPolicy
    var chinaCityID: String?
    var chinaPolicy: PayrollPolicy?
    var overtime = OvertimePayRule()
    var overtimeMultiplier: Double = 2
    var program = PayrollRuleProgram()
    var calculationMode = "regional"
    var basedOn: String?
    var revision = 1
    var requiresOvertimeInput = false
    var employeeHousingFundRate: Double?
    var socialBaseFollowsSalary: Bool?
    var housingBaseFollowsSalary: Bool?
    static let blankPolicyID = "custom.blank"
    static func customDraft(at node: PayrollLocation, currency: String, timeZone: String) -> Self {
        var policy = RegionalPayrollPolicy.custom
        policy.id = blankPolicyID
        policy.country = node.country
        policy.currency = node.country == .custom ? currency : node.country.currencyCode
        policy.timeZone = timeZone
        return Self(id: UUID().uuidString, name: L10n.text("templates.new"), locationID: node.id,
                    region: node.country, policy: policy)
    }

    static let overtimeInputID = "__overtimeDailyAmount"
    var displayName: String {
        guard id.hasPrefix("builtin.") else { return name }
        let city = L10n.text(policy.city)
        return region == .china ? city : city + " · " + String(policy.taxYear) + " · " + L10n.text(policy.effectiveEmploymentKind.rawValue)
    }

    func validate() throws {
        try policy.validate(); try overtime.validate(); try program.validate()
        if let rate = employeeHousingFundRate, !rate.isFinite || !(0...1).contains(rate) { throw PayrollRuleProgram.failure("housing rate") }
        guard ["regional", "rules"].contains(calculationMode),
              calculationMode != "rules" || program.rules.contains(where: { $0.role == .cashTotal }) else {
            throw DayPerkInputError(message: L10n.text("rules.mode_requires_total"))
        }
        guard !id.isEmpty, id.count <= 128, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 100,
              revision > 0, revision <= 1_000_000, overtimeMultiplier.isFinite, (0...100).contains(overtimeMultiplier),
              region == .china ? policy.currency == "CNY" : region == policy.country else { throw PayrollRuleProgram.failure("template") }
        if let chinaCityID, !CityPayrollTemplates.all.isEmpty, !CityPayrollTemplates.all.contains(where: { $0.id == chinaCityID }) { throw PayrollRuleProgram.failure("city") }
        if let chinaPolicy { try chinaPolicy.validate() }
    }
}

extension PayrollTemplate {
    private enum CodingKeys: String, CodingKey { case id, name, locationID, region, policy, chinaCityID, chinaPolicy, overtime, overtimeMultiplier, program, calculationMode, basedOn, revision, requiresOvertimeInput, employeeHousingFundRate, socialBaseFollowsSalary, housingBaseFollowsSalary }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        id = try v.decode(String.self, forKey: .id); name = try v.decode(String.self, forKey: .name)
        locationID = try v.decode(String.self, forKey: .locationID); region = try v.decode(PayrollRegion.self, forKey: .region)
        policy = try v.decode(RegionalPayrollPolicy.self, forKey: .policy)
        chinaCityID = try v.decodeIfPresent(String.self, forKey: .chinaCityID); chinaPolicy = try v.decodeIfPresent(PayrollPolicy.self, forKey: .chinaPolicy)
        overtime = try v.decodeIfPresent(OvertimePayRule.self, forKey: .overtime) ?? OvertimePayRule(basis: region == .china ? .fixedDays : .monthlyWorkdays)
        overtimeMultiplier = try v.decodeIfPresent(Double.self, forKey: .overtimeMultiplier) ?? 2
        program = try v.decodeIfPresent(PayrollRuleProgram.self, forKey: .program) ?? PayrollRuleProgram()
        calculationMode = try v.decodeIfPresent(String.self, forKey: .calculationMode) ?? "regional"
        basedOn = try v.decodeIfPresent(String.self, forKey: .basedOn); revision = try v.decodeIfPresent(Int.self, forKey: .revision) ?? 1
        requiresOvertimeInput = try v.decodeIfPresent(Bool.self, forKey: .requiresOvertimeInput) ?? false
        employeeHousingFundRate = try v.decodeIfPresent(Double.self, forKey: .employeeHousingFundRate)
        socialBaseFollowsSalary = try v.decodeIfPresent(Bool.self, forKey: .socialBaseFollowsSalary)
        housingBaseFollowsSalary = try v.decodeIfPresent(Bool.self, forKey: .housingBaseFollowsSalary)
    }
}

struct PayrollTemplateLibrary: Codable {
    var schemaVersion = "1.0"
    var locations: [PayrollLocation] = []
    var templates: [PayrollTemplate] = []
    var activeTemplateID: String?
    var ledger: [PayrollLedgerEntry] = []
    var personalInputValues: [String: [String: Decimal]] = [:]

    mutating func separatePersonalValues() {
        let ids = Set(templates.map(\.id))
        personalInputValues = personalInputValues.filter { ids.contains($0.key) }
        for i in templates.indices {
            let id = templates[i].id
            for p in templates[i].program.parameters.indices where !templates[i].program.parameters[p].isRuleConstant {
                if !templates[i].program.parameters[p].requiresInput {
                    personalInputValues[id, default: [:]][templates[i].program.parameters[p].id] = templates[i].program.parameters[p].value
                }
                templates[i].program.parameters[p].value = 0; templates[i].program.parameters[p].requiresInput = true
            }
            if templates[i].overtime.basis == .daily && !templates[i].requiresOvertimeInput {
                personalInputValues[id, default: [:]][PayrollTemplate.overtimeInputID] = Decimal(templates[i].overtime.dailyAmount)
                templates[i].overtime.dailyAmount = 0; templates[i].requiresOvertimeInput = true
            }
            var allowed = Set(templates[i].program.parameters.filter { !$0.isRuleConstant }.map(\.id))
            if templates[i].overtime.basis == .daily { allowed.insert(PayrollTemplate.overtimeInputID) }
            personalInputValues[id] = personalInputValues[id]?.filter { allowed.contains($0.key) }
        }
    }

    var allLocations: [PayrollLocation] { PayrollTemplateCatalog.locations + locations }
    var allTemplates: [PayrollTemplate] { PayrollTemplateCatalog.templates + templates }
    var active: PayrollTemplate? { allTemplates.first { $0.id == activeTemplateID } }

    var selectableTemplates: [PayrollTemplate] {
        PayrollCatalog.bundledPolicies.map(PayrollTemplateCatalog.template) + PayrollTemplateCatalog.mainlandTemplates + templates
    }

    var selectableLocations: [PayrollLocation] {
        let nodes = allLocations
        let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        var visible: Set<String> = ["country.CUSTOM"]
        for id in selectableTemplates.map(\.locationID) + locations.map(\.id) {
            var next: String? = id
            while let current = next, visible.insert(current).inserted { next = byID[current]?.parentID }
        }
        return nodes.filter { visible.contains($0.id) }
    }

    func validate() throws {
        try DataSchemaVersion(schemaVersion).requireReadable()
        let nodes = allLocations, presets = allTemplates
        guard locations.count <= 2048, templates.count <= 512, ledger.count <= 100_000,
              Set(nodes.map(\.id)).count == nodes.count, Set(presets.map(\.id)).count == presets.count else { throw PayrollRuleProgram.failure("library limit") }
        let mapping = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        for node in nodes {
            guard !node.id.isEmpty, node.id.count <= 128, !node.name.isEmpty, node.name.count <= 100,
                  ["country", "subdivision", "city", "district"].contains(node.kind),
                  node.kind == "country" ? node.parentID == nil : node.parentID != nil else { throw PayrollRuleProgram.failure("location") }
            var ancestors = Set([node.id]); var next = node.parentID
            while let id = next {
                guard ancestors.insert(id).inserted, let parent = mapping[id], parent.country == node.country else { throw PayrollRuleProgram.failure("location parent") }
                next = parent.parentID
            }
        }
        for template in templates {
            try template.validate()
            guard mapping[template.locationID]?.country == template.region else { throw PayrollRuleProgram.failure("template location") }
        }
        if let activeTemplateID, !presets.contains(where: { $0.id == activeTemplateID }) { throw PayrollRuleProgram.failure("active template") }
        guard Set(ledger.map(\.id)).count == ledger.count else { throw PayrollRuleProgram.failure("ledger IDs") }
        guard personalInputValues.count <= 512, personalInputValues.values.allSatisfy({ $0.count <= 129 && $0.values.allSatisfy { !$0.isNaN && abs($0) <= 1_000_000_000_000 } }) else { throw PayrollRuleProgram.failure("personal inputs") }
        var units: [String: String] = [:]
        for entry in ledger {
            let key = entry.currency + ":" + entry.tag
            if let old = units[key], old != entry.unit { throw PayrollRuleProgram.failure("ledger unit") }
            units[key] = entry.unit
            guard ["money", "days", "hours", "quantity"].contains(entry.unit) else { throw PayrollRuleProgram.failure("unit") }
            guard ChinaHolidayCalendar.date(entry.date) != nil, PayrollRuleProgram.validID(entry.tag), !entry.amount.isNaN,
                  abs(entry.amount) <= 1_000_000_000_000, SupportedCurrency(rawValue: entry.currency) != nil else { throw PayrollRuleProgram.failure("ledger") }
        }
    }
    func path(_ id: String) -> String {
        PayrollLocationIndex(allLocations).paths[id] ?? ""
    }
}

struct PayrollLocationIndex {
    let children: [String?: [PayrollLocation]]
    var paths: [String: String] = [:]
    var ancestors: [String: [String]] = [:]

    init(_ locations: [PayrollLocation]) {
        children = Dictionary(grouping: locations, by: \.parentID)
        let nodes = Dictionary(uniqueKeysWithValues: locations.map { ($0.id, $0) })
        let names = nodes.mapValues(\.displayName)
        for node in locations {
            var chain = [node.id]
            while let parent = nodes[chain.last!]?.parentID, !chain.contains(parent) { chain.append(parent) }
            paths[node.id] = chain.reversed().compactMap { names[$0] }.joined(separator: " › ")
            ancestors[node.id] = Array(chain.dropFirst())
        }
    }

    func includes(_ id: String, under selection: String?) -> Bool {
        guard let selection else { return true }
        return selection == id || ancestors[id]?.contains(selection) == true || ancestors[selection]?.contains(id) == true
    }

    func rows(expanded: Set<String>) -> [PayrollLocation] {
        var result: [PayrollLocation] = []
        func visit(_ parent: String?) {
            for node in children[parent] ?? [] {
                result.append(node)
                if expanded.contains(node.id) { visit(node.id) }
            }
        }
        visit(nil)
        return result
    }
}

extension PayrollTemplateLibrary {
    private enum CodingKeys: String, CodingKey { case schemaVersion, locations, templates, activeTemplateID, ledger, personalInputValues }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try v.decodeIfPresent(String.self, forKey: .schemaVersion) ?? "1.0"
        locations = try v.decodeIfPresent([PayrollLocation].self, forKey: .locations) ?? []
        templates = try v.decodeIfPresent([PayrollTemplate].self, forKey: .templates) ?? []
        activeTemplateID = try v.decodeIfPresent(String.self, forKey: .activeTemplateID)
        ledger = try v.decodeIfPresent([PayrollLedgerEntry].self, forKey: .ledger) ?? []
        personalInputValues = try v.decodeIfPresent([String: [String: Decimal]].self, forKey: .personalInputValues) ?? [:]
        separatePersonalValues()
    }
}

enum PayrollTemplateCatalog {
    private static let policies = PayrollCatalog.bundled.policies
    static let locationIDs = Set(locations.map(\.id))
    static let locations: [PayrollLocation] = {
        var nodes = PayrollRegion.allCases.map { PayrollLocation(id: "country." + $0.rawValue, name: $0.rawValue, country: $0, kind: "country") }
        for policy in policies {
            let root = "country." + policy.country.rawValue
            let division = "division." + policy.subdivision
            let direct = policy.subdivision == policy.country.rawValue
            if !direct, !nodes.contains(where: { $0.id == division }) {
                nodes.append(PayrollLocation(id: division, parentID: root, name: policy.subdivisionName.isEmpty ? policy.subdivision : policy.subdivisionName, country: policy.country, kind: "subdivision"))
            }
            let id = locationID(policy)
            if !nodes.contains(where: { $0.id == id }) { nodes.append(PayrollLocation(id: id, parentID: direct ? root : division, name: policy.city, country: policy.country, kind: "city")) }
        }
        for city in CityPayrollTemplates.all {
            guard let province = city.province else { continue }
            let division = "division." + province.code
            if !nodes.contains(where: { $0.id == division }) { nodes.append(PayrollLocation(id: division, parentID: "country.CN", name: province.name, country: .china, kind: "subdivision")) }
            nodes.append(PayrollLocation(id: "city.cn." + city.id, parentID: division, name: city.name, country: .china, kind: "city"))
        }
        return nodes
    }()
    static func locationID(_ policy: RegionalPayrollPolicy) -> String {
        "city." + policy.country.rawValue + "." + policy.subdivision + "." + policy.city
    }
    static func template(_ policy: RegionalPayrollPolicy) -> PayrollTemplate {
        PayrollTemplate(id: "builtin." + policy.id, name: policy.city + " · " + String(policy.taxYear) + " · " + policy.effectiveEmploymentKind.rawValue, locationID: locationID(policy), region: policy.country, policy: policy, overtime: OvertimePayRule(basis: .monthlyWorkdays))
    }
    static let templates = policies.map(template) + mainlandTemplates
    static let mainlandTemplates: [PayrollTemplate] = {
        var presets: [PayrollTemplate] = []
        for city in CityPayrollTemplates.all {
            var policy = RegionalPayrollPolicy.custom
            policy.id = "cn-" + city.id; policy.country = .china; policy.currency = "CNY"; policy.city = city.name; policy.timeZone = "Asia/Shanghai"
            policy.taxes = [TaxLayer(id: "incomeTax", name: "ui.income_tax.de2ae4a1", allowance: 60_000, bands: PayrollCalculator.annualIncomeTaxBands)]
            policy.inputs = []
            policy.sources = city.sources.filter { URL(string: $0.url)?.scheme == "https" }.map { PolicySource(title: $0.title, url: $0.url) }
            let configuration = city.applying(to: DayPerkConfiguration(baseSalary: 0, housingAllowance: 0, workdaysPerMonth: 21,
                startTime: Date(timeIntervalSince1970: 0), endTime: Date(timeIntervalSince1970: 0), weekdays: [], overtimeMultiplier: 2,
                dateOverrides: [:], currency: .cny, payroll: PayrollDeductionConfiguration(), followsCurrentMonth: true))
            presets.append(PayrollTemplate(id: "builtin.cn." + city.id, name: city.name, locationID: "city.cn." + city.id, region: .china,
                policy: policy, chinaCityID: city.id, chinaPolicy: configuration.payroll.policy, employeeHousingFundRate: configuration.payroll.housingFundRate,
                socialBaseFollowsSalary: true, housingBaseFollowsSalary: true))
        }
        return presets
    }()
}

struct PayrollTemplatePackage: Codable {
    var format = "DayPerkPayrollTemplate"
    var schemaVersion = "1.0"
    var requiredCapabilities: [String] = []
    var template: PayrollTemplate
    var locations: [PayrollLocation]
    func validate() throws {
        try DataSchemaVersion(schemaVersion).requireReadable()
        guard format == "DayPerkPayrollTemplate", Set(requiredCapabilities).isSubset(of: ["structure-inputs"]), !template.id.hasPrefix("builtin.") else { throw PayrollRuleProgram.failure("package") }
        var library = PayrollTemplateLibrary()
        for node in locations {
            if let existing = PayrollTemplateCatalog.locations.first(where: { $0.id == node.id }) {
                guard existing == node else { throw PayrollRuleProgram.failure("location conflict") }
            } else { library.locations.append(node) }
        }
        library.templates = [template]; try library.validate()
    }
}

final class PayrollTemplateStore: ObservableObject {
    static let storageKey = "dayperkPayrollTemplates"
    @Published private(set) var library = PayrollTemplateLibrary() {
        didSet { cachedIndex = nil }
    }
    private var cachedIndex: (language: String, day: String, index: PayrollLocationIndex)?
    var locationIndex: PayrollLocationIndex {
        let language = LocalizationManager.shared.effectiveLanguageCode
        let day = PayrollCatalog.today
        if let cachedIndex, cachedIndex.language == language, cachedIndex.day == day { return cachedIndex.index }
        let index = PayrollLocationIndex(library.selectableLocations)
        cachedIndex = (language, day, index)
        return index
    }
    @Published private(set) var error: String?
    private let defaults: any UserDataPreferences
    init(defaults: any UserDataPreferences = UserDataStore.shared) {
        self.defaults = defaults
        reload()
    }
    func reload() {
        do {
            if defaults.object(forKey: Self.storageKey) == nil { library = PayrollTemplateLibrary() }
            else if let saved = defaults.stored(PayrollTemplateLibrary.self, forKey: Self.storageKey, accept: { try $0.validate() }) { library = saved }
            else { throw CocoaError(.propertyListReadCorrupt) }
            error = nil
        } catch { self.error = L10n.message(error) }
    }
    func save(_ value: PayrollTemplateLibrary) throws {
        var value = value; value.separatePersonalValues()
        guard error == nil else { throw PayrollRuleProgram.failure(error!) }
        try value.validate()
        try defaults.persist([Self.storageKey: JSONEncoder().encode(value)])
        library = value
    }
    func export(_ template: PayrollTemplate) throws -> Data {
        var copy = template; copy.basedOn = copy.basedOn ?? copy.id
        if copy.id.hasPrefix("builtin.") { copy.name = copy.displayName; copy.id = UUID().uuidString }
        for index in copy.program.parameters.indices where !copy.program.parameters[index].isRuleConstant {
            copy.program.parameters[index].value = 0; copy.program.parameters[index].requiresInput = true
        }
        copy.overtime.dailyAmount = 0; copy.requiresOvertimeInput = copy.overtime.basis == .daily
        let mapping = Dictionary(uniqueKeysWithValues: library.allLocations.map { ($0.id, $0) })
        var dependencies: [PayrollLocation] = [], next: String? = copy.locationID
        while let id = next, let node = mapping[id] { dependencies.insert(node, at: 0); next = node.parentID }
        let package = PayrollTemplatePackage(requiredCapabilities: ["structure-inputs"], template: copy, locations: dependencies)
        try package.validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(package)
    }
    func read(_ data: Data) throws -> PayrollTemplatePackage {
        guard data.count <= 5 * 1024 * 1024 else { throw PayrollRuleProgram.failure("file size") }
        let package = try JSONDecoder().decode(PayrollTemplatePackage.self, from: data)
        try package.validate(); return package
    }
    func importing(_ package: PayrollTemplatePackage, replace: Bool) throws {
        try package.validate()
        var next = library
        for node in package.locations {
            if let old = next.allLocations.first(where: { $0.id == node.id }) {
                guard old == node else { throw PayrollRuleProgram.failure("location conflict") }
            } else { next.locations.append(node) }
        }
        if let index = next.templates.firstIndex(where: { $0.id == package.template.id }) {
            guard replace else { throw PayrollRuleProgram.failure("duplicate template") }
            guard next.activeTemplateID != package.template.id else { throw PayrollRuleProgram.failure("active template") }
            next.templates[index] = package.template
        } else { next.templates.append(package.template) }
        try save(next)
    }
}

extension PayrollPolicy {
    func validate() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:]
        for (key, value) in object {
            if let number = value as? NSNumber {
                guard number.doubleValue.isFinite, number.doubleValue >= 0, number.doubleValue <= 1_000_000_000_000,
                      !key.lowercased().hasSuffix("rate") || number.doubleValue <= 1 else { throw PayrollRuleProgram.failure(key) }
            }
        }
        for (lower, upper) in [(socialBaseMinimum, socialBaseMaximum), (housingBaseMinimum, housingBaseMaximum),
                               (medicalBaseMinimum ?? socialBaseMinimum, medicalBaseMaximum ?? socialBaseMaximum),
                               (unemploymentBaseMinimum ?? socialBaseMinimum, unemploymentBaseMaximum ?? socialBaseMaximum)] {
            guard upper >= lower else { throw PayrollRuleProgram.failure("contribution bounds") }
        }
    }
}

extension PayrollTemplatePackage {
    private enum CodingKeys: String, CodingKey { case format, schemaVersion, requiredCapabilities, template, locations }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        format = try v.decode(String.self, forKey: .format)
        schemaVersion = try v.decodeIfPresent(String.self, forKey: .schemaVersion) ?? "1.0"
        requiredCapabilities = try v.decodeIfPresent([String].self, forKey: .requiredCapabilities) ?? []
        template = try v.decode(PayrollTemplate.self, forKey: .template)
        locations = try v.decodeIfPresent([PayrollLocation].self, forKey: .locations) ?? []
    }
}
