import AppKit
import Carbon
import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct GlobalShortcutStatusTests {
    private func key() -> GlobalShortcutKey {
        GlobalShortcutKey(keyCode: 5, modifiers: NSEvent.ModifierFlags([.command, .option, .control]).rawValue, characters: "g")
    }

    @Test func legacyBindingsKeepAutomationDisabledAndNewBindingsRoundTrip() throws {
        let original = GlobalShortcutBinding(shortcut: key(), actions: [.caffeineOn])
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        json.removeValue(forKey: "statusID"); json.removeValue(forKey: "triggersAutomation")
        let legacy = try JSONDecoder().decode(GlobalShortcutBinding.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(legacy.statusID == nil && !legacy.triggersAutomation && legacy.actions == [.caffeineOn])
        let configured = GlobalShortcutBinding(name: "午休", shortcut: key(), actions: [.sensitiveHide], statusID: "rest", triggersAutomation: true)
        #expect(try JSONDecoder().decode(GlobalShortcutBinding.self, from: JSONEncoder().encode(configured)) == configured)
    }

    @Test func aStatusAloneIsValidButCannotAlsoSetWorkingAndMalformedIDsFail() throws {
        try GlobalShortcutBinding.validate([GlobalShortcutBinding(shortcut: key(), statusID: "rest")])
        try GlobalShortcutBinding.validate([GlobalShortcutBinding(shortcut: key(), actions: [.caffeineOff, .dataLock], statusID: "rest")])
        for actions in [[GlobalShortcutAction.workingOn], [.workingOff], [.workingToggle]] {
            #expect(throws: DayPerkInputError.self) {
                try GlobalShortcutBinding.validate([GlobalShortcutBinding(shortcut: key(), actions: actions, statusID: "rest")])
            }
        }
        for id in ["", " ", String(repeating: "s", count: 129), "x\n"] {
            #expect(throws: DayPerkInputError.self) {
                try GlobalShortcutBinding.validate([GlobalShortcutBinding(shortcut: key(), statusID: id)])
            }
        }
    }

    @Test func statusAndAutomationPersistAndAreDeliveredTogetherByTheRegistrar() throws {
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let registrar = ShortcutStatusRegistrar()
        let controller = GlobalShortcutController(defaults: defaults, registrar: registrar)
        var received: [GlobalShortcutBinding] = []
        controller.activate { received.append($0) }
        let binding = GlobalShortcutBinding(shortcut: key(), actions: [.dataLock], statusID: "rest", triggersAutomation: true)
        try controller.save([binding]); registrar.fire(binding.id)
        #expect(received == [binding])
        controller.setRecording(true); registrar.fire(binding.id)
        #expect(received.count == 1)
        controller.setRecording(false); registrar.fire(binding.id)
        #expect(received.count == 2)
        let restored = GlobalShortcutController(defaults: defaults, registrar: ShortcutStatusRegistrar())
        #expect(restored.bindings == [binding])
        let archive = try AppDataBackup.create(defaults: defaults, backgroundURL: defaults.directory.appendingPathComponent("none.png"))
        let target = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        try AppDataBackup.restore(archive, defaults: target, domain: "shortcut-status", backgroundURL: target.directory.appendingPathComponent("none.png"))
        #expect(GlobalShortcutController(defaults: target, registrar: ShortcutStatusRegistrar()).bindings == [binding])
    }

    @Test func failedAuthenticationNeverTriggersUnlockAutomationAndSuccessfulAuthenticationDoes() {
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defaults.set(true, forKey: "allDataLocked"); defaults.set(true, forKey: "isPrivacyModeEnabled")
        var reply: ((Bool) -> Void)?, links = 0
        let access = SalaryAccessController(defaults: defaults, authenticate: { _, done in reply = done })
        let privacy = PrivacySettings(defaults: defaults)
        access.dataDidUnlock = { links += 1 }
        access.applyShortcutPrivacy(hidden: false, locked: false, privacy: privacy, triggerAutomation: true)
        reply?(false)
        #expect(links == 0 && access.isDataLocked && privacy.isPrivacyModeEnabled)
        access.applyShortcutPrivacy(hidden: false, locked: false, privacy: privacy, triggerAutomation: true)
        reply?(true)
        #expect(links == 1 && !access.isDataLocked && !privacy.isPrivacyModeEnabled)
    }

    @Test func protectingActionsRespectTheCheckboxAndAlwaysKeepProtectionCleanup() {
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let access = SalaryAccessController(defaults: defaults), privacy = PrivacySettings(defaults: defaults)
        var links = 0, cleanup = 0
        access.dataWillLock = { links += 1 }; access.sensitiveInformationWillHide = { links += 1 }
        access.protectedInformationWillHide = { cleanup += 1 }
        access.applyShortcutPrivacy(hidden: true, locked: true, privacy: privacy)
        #expect(links == 0 && cleanup == 2)
        access.applyShortcutPrivacy(hidden: true, locked: true, privacy: privacy, triggerAutomation: true)
        #expect(links == 2 && cleanup == 4)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.shortcut-status"))
    func deletedArchivedAndDisabledStatusesToastBeforeAnyOtherShortcutAction() async throws {
        try await withModel { model in
            for status in ["deleted", "archived"] {
                let before = model.tracking.state
                let privacy = model.privacy.isPrivacyModeEnabled, locked = model.access.isDataLocked
                ActionToastCenter.shared.dismiss()
                model.performShortcutActions(GlobalShortcutBinding(actions: [.caffeineOn, .sensitiveHide, .dataLock], statusID: status, triggersAutomation: true))
                try await Task.sleep(for: .milliseconds(30))
                #expect(model.tracking.state == before)
                #expect(model.privacy.isPrivacyModeEnabled == privacy && model.access.isDataLocked == locked)
                #expect(ActionToastCenter.shared.current?.text == L10n.text("shortcut.status.unavailable"))
            }
            model.workStatus.setEnabled(false)
            model.performShortcutActions(GlobalShortcutBinding(actions: [.sensitiveHide], statusID: "rest"))
            try await Task.sleep(for: .milliseconds(30))
            #expect(!model.privacy.isPrivacyModeEnabled)
            #expect(ActionToastCenter.shared.current?.text == L10n.text("shortcut.status.recording_disabled"))
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.shortcut-status"))
    func statusShortcutsSynchronizeBillingEvenWhenDirectWorkControlIsLockedAndRemainInactiveAfterClockOut() async throws {
        try await withModel { model in
            model.workStatus.setAllowsDirectWorkToggle(false)
            model.tracking.setWorking(true)
            #expect(!model.tracking.state.isWorking)
            model.performShortcutActions(GlobalShortcutBinding(statusID: "focus"))
            #expect(model.tracking.state.isWorking && model.workStatus.data.selectedID == "focus")
            model.performShortcutActions(GlobalShortcutBinding(statusID: "break-custom"))
            #expect(!model.tracking.state.isWorking && model.workStatus.data.selectedID == "break-custom")
            #expect(model.workStatus.currentStatusActive)
            model.tracking.finishToday()
            let records = model.workStatus.recordedSegments()
            model.performShortcutActions(GlobalShortcutBinding(statusID: "rest"))
            #expect(!model.workStatus.currentStatusActive)
            #expect(model.workStatus.recordedSegments() == records)
            model.performShortcutActions(GlobalShortcutBinding(statusID: "focus"))
            #expect(model.tracking.state.isWorking && model.workStatus.currentStatusActive)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.shortcut-status"))
    func checkboxControlsCaffeineAutomationWithoutChangingTheChosenStatus() async throws {
        try await withModel { model in
            let minute = model.workCalendar.component(.hour, from: Date()) * 60 + model.workCalendar.component(.minute, from: Date())
            model.tracking.plan.startMinute = max(0, minute - 1)
            model.tracking.plan.endMinute = min(1439, minute + 2)
            model.tracking.plan.weekdays = Set(1 ... 7)
            model.tracking.plan.linkCaffeine = true
            model.tracking.plan.automation.caffeineStartsWork = true
            model.performShortcutActions(GlobalShortcutBinding(actions: [.caffeineOn]))
            #expect(model.tracking.state.caffeineEnabled && !model.tracking.state.isWorking)
            model.tracking.setCaffeine(false, triggerAutomation: false)
            model.performShortcutActions(GlobalShortcutBinding(actions: [.caffeineOn], triggersAutomation: true))
            #expect(model.tracking.state.caffeineEnabled && model.tracking.state.isWorking)
            model.tracking.setCaffeine(false, triggerAutomation: false)
            model.performShortcutActions(GlobalShortcutBinding(actions: [.caffeineOn], statusID: "break-custom", triggersAutomation: true))
            #expect(!model.tracking.state.isWorking && model.workStatus.data.selectedID == "break-custom")
        }
    }

    @Test func newCopyExistsInEveryLanguage() throws {
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["shortcut.status.enter", "shortcut.allow_automation", "shortcut.status.unavailable_label", "shortcut.status.unavailable", "shortcut.status.recording_disabled", "shortcut.error.invalid_status"] {
                #expect(bundle.localizedString(forKey: key, value: "missing", table: "Localizable") != "missing")
            }
        }
    }

    private func withModel(_ body: (DayPerkModel) async throws -> Void) async throws {
        try #require(Bundle.main.bundleIdentifier == "app.dayperk.tests.shortcut-status")
        let before = UserDataStore.shared.dictionaryRepresentation()
        defer { try? UserDataStore.shared.replace(with: before); ActionToastCenter.shared.dismiss() }
        var statuses = WorkStatusData(); statuses.enabled = true
        statuses.definitions.append(WorkStatusDefinition(id: "break-custom", name: "午休", colorHex: "888888", countsAsWork: false))
        statuses.definitions.append(WorkStatusDefinition(id: "archived", name: "已停用", colorHex: "888888", archived: true))
        try UserDataStore.shared.replace(with: [WorkStatusController.storageKey: try JSONEncoder().encode(statuses), "dayperkBaseSalary": 10000.0])
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        defer { model.tracking.discardForRestore(); model.shortcuts.stop() }
        model.tracking.plan.ratePerSecond = 1
        try await body(model)
    }
}

private final class ShortcutStatusRegistrar: GlobalShortcutRegistering {
    var callback: ((UUID) -> Void)?
    func install(_ bindings: [GlobalShortcutBinding], trigger: @escaping (UUID) -> Void) -> [UUID: OSStatus] { callback = trigger; return [:] }
    func removeAll() { callback = nil }
    func fire(_ id: UUID) { callback?(id) }
}
