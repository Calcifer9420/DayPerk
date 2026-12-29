import AppKit
import CryptoKit
import Foundation
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized) struct PayrollTemplateTests {
    @Test func hiddenPresetsKeepSavedTemplatesAndTheirLocationPaths() throws {
        var library = PayrollTemplateLibrary()
        let old = try #require(library.allTemplates.first { $0.id == "builtin.it-rome" })
        #expect(!library.selectableTemplates.contains { $0.id == old.id })
        #expect(!library.selectableLocations.contains { $0.id == old.locationID || $0.id == "country.ID" })
        #expect(library.selectableLocations.contains { $0.id == "country.CUSTOM" })
        library.activeTemplateID = old.id
        try library.validate()
        #expect(library.active?.id == old.id)
        #expect(!library.selectableTemplates.contains { $0.id == old.id })

        var copy = old
        copy.id = UUID().uuidString
        library.activeTemplateID = nil
        library.templates = [copy]
        try library.validate()
        let index = PayrollLocationIndex(library.selectableLocations)
        #expect(index.ancestors[copy.locationID] == ["division.IT-62", "country.IT"])
        #expect(library.selectableTemplates.contains { $0.id == copy.id })
        #expect(!library.selectableTemplates.contains { $0.id == old.id })
    }

    @Test func treeKeepsExpansionSeparateFromFiltering() throws {
        let library = PayrollTemplateLibrary()
        let index = PayrollLocationIndex(library.allLocations)
        let city = try #require(library.allTemplates.first { $0.id == "builtin.us-san-jose" }).locationID
        let state = "division.US-CA"
        #expect(index.ancestors[city] == [state, "country.US"])
        #expect(index.includes(city, under: state))
        #expect(index.includes("country.US", under: city))
        #expect(!index.includes("division.US-TX", under: city))
        #expect(!index.rows(expanded: ["country.US"]).contains { $0.id == city })
        #expect(index.rows(expanded: ["country.US", state]).filter { $0.id == city }.count == 1)
        #expect(index.paths[city] == library.path(city))
    }

    private func expression(_ text: String, values: [String: Decimal] = [:]) throws -> Decimal {
        let program = PayrollRuleProgram(rules: [PayrollAtomicRule(id: "result", name: "结果", expression: text)])
        return try #require(program.evaluate(inputs: values).first?.1)
    }
    private func preset(_ id: String = UUID().uuidString) -> PayrollTemplate {
        PayrollTemplate(id: id, name: "测试模板", locationID: "country.CUSTOM", region: .custom, policy: .custom)
    }
    @Test func decimalArithmeticPrecedenceConditionsAndRounding() throws {
        #expect(try expression("0.1 + 0.2") == Decimal(string: "0.3"))
        #expect(try expression("(100 + 20) / 3 - 5 * 2") == 30)
        #expect(try expression("if(age >= 55 && resident == 1, 10, 20)", values: ["age": 55, "resident": 1]) == 10)
        #expect(try expression("if(0, 1 / 0, 3)") == 3)
        #expect(try expression("0 && 1 / 0") == 0)
        #expect(try expression("1 || 1 / 0") == 1)
        #expect(try expression("round(10000 / 21.75 * 2, 2)") == Decimal(string: "919.54"))
        #expect(try expression("floor(-1.2) + ceil(1.2)") == 0)
        #expect(try expression("clamp(200, 10, 100)") == 100)
        #expect(try expression("days(20260101, 20260131)") == 30)
        #expect(try expression("months(20260101, 20261201)") == 11)
    }
    @Test func independentTaxBasesAndReferencesResolveRegardlessOfOrder() throws {
        let program = PayrollRuleProgram(parameters: [PayrollRuleParameter(id: "noncash", name: "应税非现金福利", value: 2000)], rules: [
            PayrollAtomicRule(id: "net", name: "现金到手", expression: "baseGross - federal - state", role: .cashTotal),
            PayrollAtomicRule(id: "state", name: "地方税", expression: "tax(baseGross + noncash, 0, 0.1, 10000, 0.2)", role: .value),
            PayrollAtomicRule(id: "federal", name: "国家税", expression: "tax(max(0, baseGross - 1000), 0, 0.05)", role: .value)
        ])
        let rows = try program.evaluate(inputs: ["baseGross": 10000])
        #expect(rows[0].1 == 8150)
        #expect(rows[1].1 == 1400)
        #expect(rows[2].1 == 450)
    }
    @Test func rejectsMalformedUnknownUnsafeAndCyclicRules() throws {
        for text in ["1/0", "a.b", "system(1)", "1;2", "1.2.3", "min()", "round(1, 20)", "tax(10, 2, 4)", "tax(10, 0, .1, 0, .2)", "2 ** 2", "clamp(10, 20, 5)", String(repeating: "(", count: 40) + "1" + String(repeating: ")", count: 40)] {
            #expect(throws: (any Error).self) { try expression(text) }
        }
        let cyclic = PayrollRuleProgram(rules: [PayrollAtomicRule(id: "a", name: "甲", expression: "b + 1"), PayrollAtomicRule(id: "b", name: "乙", expression: "a + 1")])
        #expect(throws: (any Error).self) { try cyclic.validate() }
        let duplicates = PayrollRuleProgram(rules: [PayrollAtomicRule(id: "a", name: "甲", role: .cashTotal), PayrollAtomicRule(id: "b", name: "乙", role: .cashTotal)])
        #expect(throws: (any Error).self) { try duplicates.validate() }
    }
    @Test func missingLedgerEventsAreZeroAndMissingCriticalInputsAreRejected() throws {
        #expect(try expression("ledger_leaveCredit_year - ledger_leaveUsed_year") == 0)
        #expect(throws: (any Error).self) { try expression("basicSalary / workdays", values: ["basicSalary": 30000]) }
        #expect(throws: (any Error).self) { try expression("misspelledIncome + 1") }
    }
    @Test func builtinGeographyHasCountryDivisionCityAndCityStatesWithoutFakeProvince() throws {
        let library = PayrollTemplateLibrary(); try library.validate()
        let jose = try #require(library.allTemplates.first { $0.id == "builtin.us-san-jose" })
        #expect(library.path(jose.locationID).contains(L10n.text("US-CA")))
        let node = try #require(library.allLocations.first { $0.id == jose.locationID })
        #expect(node.parentID == "division.US-CA")
        let sg = try #require(library.allTemplates.first { $0.id == "builtin.sg-singapore" })
        #expect(library.allLocations.first { $0.id == sg.locationID }?.parentID == "country.SG")
        #expect(library.allTemplates.filter { $0.region == .china }.count == CityPayrollTemplates.all.count)
    }
    @Test func customNodesAtEveryLevelRoundTripWithCompleteOfflineAncestry() throws {
        let defaults = RulePreferences(); let store = PayrollTemplateStore(defaults: defaults)
        var library = store.library
        library.locations = [PayrollLocation(id: "private-country", name: "个人地区", country: .custom, kind: "country"), PayrollLocation(id: "state", parentID: "private-country", name: "省", country: .custom, kind: "subdivision"), PayrollLocation(id: "town", parentID: "state", name: "市", country: .custom, kind: "city")]
        var template = preset(); template.locationID = "town"
        template.program.rules = [PayrollAtomicRule(id: "benefit", name: "补贴", expression: "100", role: .income)]
        library.templates = [template]; library.ledger = [PayrollLedgerEntry(date: "2026-12-01", tag: "salary", amount: 50000, currency: "CNY")]
        try store.save(library)
        let bytes = try store.export(template); let package = try store.read(bytes)
        #expect(package.schemaVersion == "1.0" && package.locations.count == 3)
        let target = PayrollTemplateStore(defaults: RulePreferences()); try target.importing(package, replace: false)
        #expect(target.library.templates.count == 1 && target.library.ledger.isEmpty)
        #expect(try package.template.program.evaluate(inputs: [:]).first?.1 == 100)
        #expect(!String(decoding: bytes, as: UTF8.self).contains("50000"))
    }
    @Test func importingConflictsAndFutureRequiredCapabilitiesNeverWritesPartialState() throws {
        let preferences = RulePreferences(), store = PayrollTemplateStore(defaults: RulePreferences())
        let controller = PayrollTemplateStore(defaults: preferences)
        let template = preset("same")
        let package = try store.read(store.export(template))
        try controller.importing(package, replace: false)
        let before = preferences.data(forKey: PayrollTemplateStore.storageKey)
        #expect(throws: (any Error).self) { try controller.importing(package, replace: false) }
        var future = package; future.schemaVersion = "2.0"
        #expect(throws: (any Error).self) { try controller.importing(future, replace: true) }
        future = package; future.requiredCapabilities = ["runArbitraryCode"]
        #expect(throws: (any Error).self) { try controller.importing(future, replace: true) }
        #expect(preferences.data(forKey: PayrollTemplateStore.storageKey) == before)
        preferences.refuse = true
        var replacement = package; replacement.template.name = "另一份"
        #expect(throws: (any Error).self) { try controller.importing(replacement, replace: true) }
        #expect(controller.library.templates.first?.name == template.name)
        #expect(preferences.data(forKey: PayrollTemplateStore.storageKey) == before)
    }
    @Test func ledgerRejectsMixedUnitsAndInvalidDates() throws {
        var library = PayrollTemplateLibrary()
        library.ledger = [PayrollLedgerEntry(date: "2026-12-01", tag: "leave", amount: 2, currency: "CNY", unit: "days"), PayrollLedgerEntry(date: "2026-12-02", tag: "leave", amount: 2, currency: "CNY", unit: "hours")]
        #expect(throws: (any Error).self) { try library.validate() }
        library.ledger.removeLast(); try library.validate()
        library.ledger[0].date = "2026-02-31"
        #expect(throws: (any Error).self) { try library.validate() }
    }
    @Test func legacyArchiveAndAdditiveV1FieldsStayCompatible() throws {
        let defaults = RulePreferences(); defaults.set(30000, forKey: "dayperkBaseSalary")
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: defaults, backgroundURL: image)
        var object = try #require(JSONSerialization.jsonObject(with: AppDataBackup.encoded(archive)) as? [String: Any])
        #expect(object["schemaVersion"] as? String == DataSchemaVersion.current.text)
        object.removeValue(forKey: "schemaVersion"); object.removeValue(forKey: "requiredCapabilities")
        let old = try JSONDecoder().decode(AppDataArchive.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.schemaVersion == "1.0")
        #expect(try AppDataBackup.validate(old)["dayperkBaseSalary"] as? Int == 30000)
        object["schemaVersion"] = "1.9"; object["futureDescription"] = "ignored"
        let additive = try JSONDecoder().decode(AppDataArchive.self, from: JSONSerialization.data(withJSONObject: object))
        _ = try AppDataBackup.validate(additive)
        object["schemaVersion"] = "2.0"
        let future = try JSONDecoder().decode(AppDataArchive.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(throws: (any Error).self) { try AppDataBackup.validate(future) }
    }
    @Test func localVersionRegistrationPreservesExactLegacyBytesAndIsIdempotent() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("settings.plist")
        let raw = try PropertyListSerialization.data(fromPropertyList: ["dayperkBaseSalary": 30000, "unknownFutureField": ["x": 2], "records": Data([1,2,3])], format: .binary, options: 0)
        try raw.write(to: file)
        try LocalDataSchema.prepare(directory: directory)
        #expect(try Data(contentsOf: file) == raw)
        #expect(try Data(contentsOf: directory.appendingPathComponent("before-schema-1.1.plist")) == raw)
        let metadata = try Data(contentsOf: directory.appendingPathComponent("schema.json"))
        try LocalDataSchema.prepare(directory: directory)
        #expect(try Data(contentsOf: directory.appendingPathComponent("schema.json")) == metadata)
        let store = UserDataStore(directory: directory)
        #expect(store.integer(forKey: "dayperkBaseSalary") == 30000 && store.object(forKey: "unknownFutureField") != nil)
    }
    @Test func atomicMultiSettingFailureRestoresMemoryAndDisk() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = UserDataStore(directory: directory)
        try store.persist(["salary": 123, "policy": "old"])
        let file = directory.appendingPathComponent("settings.plist"), backup = directory.appendingPathComponent("saved.plist")
        let raw = try Data(contentsOf: file)
        try FileManager.default.moveItem(at: file, to: backup)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        var modelValue = "old"
        #expect(throws: (any Error).self) {
            try store.performAtomicUpdate({
                store.set(456, forKey: "salary"); store.set("new", forKey: "policy"); modelValue = "new"
            }, rollback: { modelValue = "old" })
        }
        #expect(store.integer(forKey: "salary") == 123 && store.string(forKey: "policy") == "old" && modelValue == "old")
        #expect(try Data(contentsOf: backup) == raw)
    }
    @Test func libraryAndEventsSurviveFullBackupRestore() throws {
        let source = RulePreferences(), controller = PayrollTemplateStore(defaults: source)
        var library = controller.library; library.templates = [preset()]; library.activeTemplateID = library.templates[0].id
        library.ledger = [PayrollLedgerEntry(date: "2026-12-01", tag: "credit", amount: 2, currency: "CNY", unit: "days")]
        try controller.save(library)
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: image)
        let target = RulePreferences(); try AppDataBackup.restore(archive, defaults: target, domain: "rules", backgroundURL: image)
        let restored = PayrollTemplateStore(defaults: target)
        #expect(restored.library.activeTemplateID == library.activeTemplateID && restored.library.ledger == library.ledger)
    }
}

private final class RulePreferences: UserDataPreferences {
    var values: [String: Any] = [:]
    var refuse = false
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values[key] = nil }
    func dictionaryRepresentation() -> [String: Any] { values }
    func persistentDomain(forName: String) -> [String: Any]? { values }
    func setPersistentDomain(_ domain: [String: Any], forName: String) { values = domain }
    func synchronize() -> Bool { !refuse }
}

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.rules") == true)) struct PayrollTemplateIntegrationTests {
    @Test func dashboardMeasuresFullContentInTheSameLockedWindow() throws {
        try withModel { model in
            model.access.lockAllData()
            let host = NSHostingView(rootView: DayPerkDashboardView(model: model) { _ in })
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 430, height: 560),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            let compact = try #require(model.measuredPanelHeight)
            #expect(compact < 450)
            window.setContentSize(NSSize(width: 430, height: compact))
            var heights: [CGFloat] = []
            let subscription = model.$panelMeasurement.sink { value in
                if let value, value.mode == .details { heights.append(value.height) }
            }
            defer { subscription.cancel() }
            model.access.unlockAllData()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            host.layoutSubtreeIfNeeded()
            let full = try #require(model.measuredPanelHeight)
            #expect(full > compact)
            window.setContentSize(NSSize(width: 430, height: full))
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
            host.layoutSubtreeIfNeeded()
            #expect(heights == [full])
        }
    }

    @Test func unlockIgnoresLateLockedMeasurements() throws {
        try withModel { model in
            model.access.lockAllData()
            let locked = PanelMeasurement(mode: .locked, height: 240)
            model.recordPanelMeasurement(locked)
            #expect(model.measuredPanelHeight == 240)
            model.access.unlockAllData()
            #expect(model.measuredPanelHeight == nil)
            model.recordPanelMeasurement(locked)
            #expect(model.measuredPanelHeight == nil)
            model.recordPanelMeasurement(PanelMeasurement(mode: .details, height: 554))
            model.recordPanelMeasurement(locked)
            #expect(model.measuredPanelHeight == 554)
        }
    }

    private func withModel(_ work: (DayPerkModel) throws -> Void) throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.rules") == true)
        let before = UserDataStore.shared.dictionaryRepresentation()
        defer { try? UserDataStore.shared.replace(with: before) }
        var state = WorkTrackingState()
        state.days = [WorkDayTotal(id: "2026-01-02", seconds: 3600, earned: 100, ratePerSecond: 1 / 36, expectedIncome: 300, grossRatePerSecond: 0.05, referenceSeconds: 8 * 3600, currencyCode: "CNY")]
        let profile = SalaryProfile(name: "", monthlySalary: 10000, workdaysPerMonth: 23)
        try UserDataStore.shared.replace(with: ["dayperkBaseSalary": 10000, "userProfile_current": JSONEncoder().encode(profile), "manualWorkTrackingV1": JSONEncoder().encode(state)])
        MoneyDisplaySettings.shared.setCurrency(.cny)
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        defer { model.tracking.discardForRestore(); model.shortcuts.stop() }
        model.access.authorizeDataTransfer {}
        try work(model)
    }
    @Test func applyingRulesChangesActualTakeHomeAndRateWithoutRewritingPastRecords() throws {
        try withModel { model in
            let history = model.tracking.state.days.filter { $0.id == "2026-01-02" }
            let originalCash = model.configuredTakeHome
            let originalBasis = model.currentTimeValueBasis.ordinary
            var template = model.currentPayrollTemplate(name: "补贴", locationID: "country.CN")
            template.program.rules = [PayrollAtomicRule(id: "extra", name: "补贴", expression: "500", role: .income)]
            var library = model.payrollTemplates.library; library.templates.append(template); library.activeTemplateID = template.id
            model.tracking.setCaffeine(true, triggerAutomation: false)
            let wasWorking = model.tracking.state.isWorking
            try model.applyPayrollTemplate(template, library: library)
            #expect(model.tracking.state.caffeineEnabled && model.tracking.state.isWorking == wasWorking)
            #expect(abs(model.configuredTakeHome - originalCash - 500) < 0.01)
            #expect(abs(model.currentTimeValueBasis.ordinary - originalBasis - 500) < 0.01)
            #expect(model.tracking.state.days.filter { $0.id == "2026-01-02" } == history)
            let first = try #require(model.payrollTemplates.library.active)
            #expect(first.id == template.id)
            var disabled = model.payrollTemplates.library; disabled.activeTemplateID = nil
            try model.payrollTemplates.save(disabled); model.refreshPayroll()
            #expect(abs(model.configuredTakeHome - originalCash) < 0.01)
        }
    }
    @Test func personalInputsSurviveApplyingAndReloadingWithoutRewritingHistory() throws {
        try withModel { model in
            let before = model.configuredTakeHome
            let history = model.tracking.state.days.filter { $0.id == "2026-01-02" }
            var template = model.currentPayrollTemplate(name: "结构测试", locationID: "country.CN")
            template.program.parameters = [PayrollRuleParameter(id: "allowance", name: "个人补贴", value: 2500)]
            template.program.rules = [PayrollAtomicRule(id: "extra", name: "补贴", expression: "allowance", role: .income)]
            var library = model.payrollTemplates.library; library.templates.append(template); library.activeTemplateID = template.id
            try model.applyPayrollTemplate(template, library: library)
            #expect(abs(model.configuredTakeHome - before - 2500) < 0.005)
            model.payrollTemplates.reload()
            #expect(abs(model.configuredTakeHome - before - 2500) < 0.005)
            #expect(model.tracking.state.days.filter { $0.id == "2026-01-02" } == history)
            #expect(model.activePayrollTemplate?.program.parameters.first?.requiresInput == true)
            #expect(model.payrollTemplates.library.personalInputValues[template.id]?["allowance"] == 2500)
        }
    }

    @Test func completeCustomRulesBypassAnUnsupportedBuiltInContributionStatus() throws {
        try withModel { model in
            var policy = try #require(PayrollCatalog.bundled.policies.first { $0.id == "sg-singapore" })
            policy.validThrough = "2026-01-01"
            var input = RegionalPayInput(); input.amount = 10000; input.choices["cpfStatus"] = "pr-first"
            #expect(throws: (any Error).self) { try InternationalPayrollCalculator().estimate(input: input, policy: policy) }
            try model.regional.save(region: .singapore, input: input, policy: policy, timeZoneID: policy.timeZone)
            var template = PayrollTemplate(id: UUID().uuidString, name: "自定义身份", locationID: PayrollTemplateCatalog.locationID(policy), region: .singapore, policy: policy)
            template.calculationMode = "rules"
            template.program.rules = [PayrollAtomicRule(id: "cash", name: "到手", expression: "baseGross - tax(baseGross, 0, 0.1)", role: .cashTotal)]
            var library = model.payrollTemplates.library; library.templates = [template]; library.activeTemplateID = template.id
            try model.applyPayrollTemplate(template, library: library)
            #expect(model.activeCurrencyCode == "SGD" && model.actionError == nil)
            #expect(abs(model.configuredTakeHome - 9000) < 0.01)
            #expect(abs(model.currentTimeValueBasis.ordinary - 9000) < 0.01)
        }
    }

    @Test func aDifferentTimeZoneTemplateKeepsTheSameLocalShiftTimes() throws {
        try withModel { model in
            var input = model.regional.input; input.amount = 10000
            try model.regional.save(region: .china, input: input, policy: model.regional.selectedPolicy, timeZoneID: model.regional.timeZoneID)
            let before = model.configuration
            let hour = model.workCalendar.component(.hour, from: before.startTime), minute = model.workCalendar.component(.minute, from: before.endTime)
            let template = try #require(PayrollTemplateCatalog.templates.first { $0.id == "builtin.us-san-jose" })
            var library = model.payrollTemplates.library; library.activeTemplateID = template.id
            try model.applyPayrollTemplate(template, library: library)
            #expect(model.regional.timeZoneID == template.policy.timeZone)
            #expect(model.workCalendar.component(.hour, from: model.configuration.startTime) == hour)
            #expect(model.workCalendar.component(.minute, from: model.configuration.endTime) == minute)
        }
    }

    @Test func ledgerWindowsAndCurrencySeparationFeedTheCalculator() throws {
        try withModel { model in
            var library = model.payrollTemplates.library
            library.ledger = [PayrollLedgerEntry(date: "2026-12-01", tag: "cash", amount: 1, currency: "CNY"),
                              PayrollLedgerEntry(date: "2026-11-01", tag: "cash", amount: 2, currency: "CNY"),
                              PayrollLedgerEntry(date: "2025-12-09", tag: "cash", amount: 4, currency: "CNY"),
                              PayrollLedgerEntry(date: "2027-01-01", tag: "cash", amount: 8, currency: "CNY"),
                              PayrollLedgerEntry(date: "2026-12-01", tag: "cash", amount: 100, currency: "USD")]
            try model.payrollTemplates.save(library)
            let inputs = model.payrollRuleInputs(gross: 10000, net: 8000, basis: 8000, for: "2026-12-10")
            #expect(inputs["ledger_cash_month"] == 1 && inputs["ledger_cash_year"] == 3)
            #expect(inputs["ledger_cash_all"] == 7 && inputs["ledger_cash_last12"] == 3)
        }
    }
    @Test func customDraftStaysInSelectedRegionAndDoesNotChangePayUntilApplied() throws {
        try withModel { model in
            let initial = model.regional.region
            for country in [PayrollRegion.indonesia, .custom] {
                let node = try #require(model.payrollTemplates.library.allLocations.first { $0.id == "country." + country.rawValue })
                var draft = PayrollTemplate.customDraft(at: node, currency: "CNY", timeZone: "Asia/Shanghai")
                #expect(draft.policy.currency == (country == .custom ? "CNY" : "IDR"))
                #expect(draft.locationID == node.id)
                #expect(draft.policy.country == country)
                draft.program.rules = [PayrollAtomicRule(id: "extra", name: "补贴", expression: "100", role: .income)]
                var library = model.payrollTemplates.library
                library.templates.append(draft)
                try model.payrollTemplates.save(library)
                model.payrollTemplates.reload()
                #expect(model.regional.region == initial)
                let saved = try #require(model.payrollTemplates.library.templates.first { $0.id == draft.id })
                #expect(try model.previewPayrollTemplate(saved).rows.first?.1 == 100)
            }
            var library = model.payrollTemplates.library
            let indonesia = try #require(library.templates.first { $0.region == .indonesia })
            library.activeTemplateID = indonesia.id
            try model.applyPayrollTemplate(indonesia, library: library)
            #expect(model.activePayrollTemplate?.id == indonesia.id)
            #expect(model.activeCurrencyCode == "IDR")
        }
    }

    @Test func nativeTemplateBrowserAndRuleEditorRenderWithoutOpeningWindows() throws {
        try withModel { model in
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPayrollTemplateReview")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let manager = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
            let previousStyle = model.appearance.style
            defer { manager.setLanguage(previous); model.appearance.selectStyle(previousStyle) }
            for language in [AppLanguage.chinese, .english] {
                manager.setLanguage(language)
                let style: BrewVisualStyle = language == .chinese ? .ink : .artDeco
                model.appearance.selectStyle(style)
                let artwork = BrewPreparedArtwork(paintings: BrewStyleArtworkPreparation.preparedPaintings(style))
                let browser = NSHostingView(rootView: PayrollTemplateView(model: model).environment(\.brewPreparedArtwork, artwork).environment(\.locale, manager.currentLocale))
                try render(browser, size: CGSize(width: 1100, height: 780), to: directory.appendingPathComponent("templates-" + language.rawValue + ".png"))
            }
            manager.setLanguage(.chinese)
            model.appearance.selectStyle(.ink)
            var template = model.currentPayrollTemplate(name: "我的薪酬模板", locationID: "country.CN")
            template.program.parameters = [PayrollRuleParameter(id: "allowance", name: "每月补贴", value: 1000)]
            template.program.rules = [PayrollAtomicRule(id: "extra", name: "补贴", expression: "allowance", role: .income)]
            let editor = NSHostingView(rootView: PayrollTemplateEditor(model: model, store: model.payrollTemplates, original: template, save: { _ in }).environment(\.locale, manager.currentLocale))
            try render(editor, size: CGSize(width: 800, height: 760), to: directory.appendingPathComponent("rules.png"))
            model.appearance.selectStyle(.artDeco)
            let policy = try #require(PayrollCatalog.bundled.policies.first { $0.id == "us-san-jose" })
            try model.regional.save(region: .unitedStates, input: RegionalPayInput(), policy: policy, timeZoneID: policy.timeZone)
            let us = NSHostingView(rootView: PayrollTemplateView(model: model).environment(\.locale, manager.currentLocale))
            try render(us, size: CGSize(width: 780, height: 760), to: directory.appendingPathComponent("templates-us.png"))
            let node = try #require(model.payrollTemplates.library.allLocations.first { $0.id == "country.ID" })
            let blank = PayrollTemplate.customDraft(at: node, currency: "CNY", timeZone: "Asia/Jakarta")
            try model.regional.save(region: node.country, input: RegionalPayInput(), policy: blank.policy, timeZoneID: blank.policy.timeZone)
            let empty = NSHostingView(rootView: PayrollTemplateView(model: model).environment(\.locale, manager.currentLocale))
            try render(empty, size: CGSize(width: 780, height: 760), to: directory.appendingPathComponent("templates-empty.png"))
            let custom = try #require(model.payrollTemplates.library.allLocations.first { $0.country == .custom })
            let draft = PayrollTemplate.customDraft(at: custom, currency: "CNY", timeZone: "Asia/Shanghai")
            let create = NSHostingView(rootView: PayrollTemplateEditor(model: model, store: model.payrollTemplates, original: draft, save: { _ in }).environment(\.locale, manager.currentLocale))
            try render(create, size: CGSize(width: 800, height: 760), to: directory.appendingPathComponent("templates-new.png"))
        }
    }
    private func render<V: View>(_ host: NSHostingView<V>, size: CGSize, to url: URL) throws {
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
        window.contentView = nil; window.close()
    }
}

@MainActor struct AuthorizedLocalSchemaMigrationTests {
    @Test(.enabled(if: FileManager.default.fileExists(atPath: "/tmp/dayperk-authorized-v1-migration")))
    func registerTheThreeAuthorizedInstalledDataStoresAsV1WithoutRewritingTheirData() throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.rules") == true)
        let containers = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Containers")
        var receipts: [[String: Any]] = []
        for domain in ["com.mini.Paytick.Paytick", "app.dayperk.local-preview", "app.dayperk.local-pay"] {
            let directory = containers.appendingPathComponent(domain).appendingPathComponent("Data/Library/Application Support/DayPerk/UserData").appendingPathComponent(domain)
            let file = directory.appendingPathComponent("settings.plist")
            let before = try Data(contentsOf: file)
            guard try PropertyListSerialization.propertyList(from: before, format: nil) is [String: Any] else { throw CocoaError(.propertyListReadCorrupt) }
            let imageURL = directory.appendingPathComponent("Appearance/background.png")
            let image = FileManager.default.fileExists(atPath: imageURL.path) ? try Data(contentsOf: imageURL) : nil
            var hash = SHA256(); hash.update(data: before); if let image { hash.update(data: image) }
            let archive = AppDataArchive(format: "DayPerk", version: 1, createdAt: Date(), preferences: before, backgroundPNG: image,
                                         checksum: hash.finalize().map { String(format: "%02x", $0) }.joined())
            _ = try AppDataBackup.validate(archive)
            let backup = directory.appendingPathComponent("before-schema-1.0.dayperk.json")
            if !FileManager.default.fileExists(atPath: backup.path) {
                try AppDataBackup.encoded(archive).write(to: backup, options: .withoutOverwriting)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            }
            try LocalDataSchema.prepare(directory: directory)
            let after = try Data(contentsOf: file)
            #expect(before == after)
            let descriptor = try JSONDecoder().decode(LocalDataSchema.self, from: Data(contentsOf: directory.appendingPathComponent("schema.json")))
            #expect(descriptor.schemaVersion == "1.0")
            receipts.append(["domain": domain, "version": descriptor.schemaVersion, "unchanged": before == after,
                             "beforeSHA256": SHA256.hash(data: before).map { String(format: "%02x", $0) }.joined(),
                             "afterSHA256": SHA256.hash(data: after).map { String(format: "%02x", $0) }.joined(), "backup": backup.path])
        }
        let output = URL(fileURLWithPath: "/tmp/dayperk-authorized-v1-migration-receipt.json")
        try JSONSerialization.data(withJSONObject: receipts, options: [.prettyPrinted, .sortedKeys]).write(to: output, options: .atomic)
    }
}
