import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct WorkStatusNameEditingTests {
    @Test func unchangedDefaultNamesKeepLocalizationAndRenamesSurviveReload() throws {
        let domain = "app.dayperk.tests.default-names." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkStatusController(defaults: defaults)
        for id in ["work", "rest"] {
            let original = try #require(controller.data.available.first { $0.id == id })
            try controller.saveDefinition(id: id, name: original.title, colorHex: "12345680", isWorking: id == "rest")
            let localized = try #require(controller.data.available.first { $0.id == id })
            #expect(localized.name == nil && localized.usesPresetName)
            #expect(localized.isWorking == (id == "work"))
            let translatedNames = AppLanguage.allCases.filter { $0 != .system }.map {
                LocalizationManager.shared.string(for: "workstatus.preset." + id, language: $0.rawValue)
            }
            let customName = try #require(translatedNames.first { $0 != original.title })
            try controller.saveDefinition(id: id, name: customName, colorHex: "ABCDEF80", isWorking: id == "rest")
            let restored = WorkStatusController(defaults: defaults)
            let renamed = try #require(restored.data.available.first { $0.id == id })
            #expect(renamed.name == customName && renamed.title == customName && !renamed.usesPresetName)
            #expect(renamed.isNameCustomized == true && renamed.colorHex == "ABCDEF80")
            #expect(renamed.isWorking == (id == "work"))
            #expect(throws: DayPerkInputError.self) { try restored.remove(id) }
            let roundTrip = try JSONDecoder().decode(WorkStatusData.self, from: JSONEncoder().encode(restored.data))
            #expect(roundTrip.definitions.first { $0.id == id } == renamed)
            try roundTrip.validate()
        }
    }

    @Test func emptyDefaultNamesAndTypeOrArchiveTamperingAreRejected() throws {
        let domain = "app.dayperk.tests.default-names-invalid." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkStatusController(defaults: defaults)
        for id in ["work", "rest"] {
            let before = controller.data
            let saved = defaults.data(forKey: WorkStatusController.storageKey)
            for name in ["", " \n ", String(repeating: "字", count: 81)] {
                #expect(throws: DayPerkInputError.self) { try controller.saveDefinition(id: id, name: name, colorHex: "ABCDEF") }
                #expect(controller.data == before && defaults.data(forKey: WorkStatusController.storageKey) == saved)
            }
            let index = try #require(before.definitions.firstIndex { $0.id == id })
            var invalid = before
            invalid.definitions[index].name = "用户名称"
            invalid.definitions[index].countsAsWork = id == "rest"
            #expect(throws: DayPerkInputError.self) { try invalid.validate() }
            invalid = before
            invalid.definitions[index].archived = true
            #expect(throws: DayPerkInputError.self) { try invalid.validate() }
        }
    }

}
