import AppKit
import Carbon
import Foundation
import Testing
@testable import DayPerk

@MainActor struct GlobalShortcutTests {
    @Test func defaultClickPresetMigratesOnceAndPreservesLegacyBindings() throws {
        let defaults = ShortcutTestPreferences()
        let original = GlobalShortcutBinding(name: "已有快捷键", shortcut: key(), actions: [.caffeineOn])
        defaults.set(try JSONEncoder().encode([original]), forKey: GlobalShortcutController.storageKey)
        let controller = GlobalShortcutController(defaults: defaults, registrar: ShortcutTestRegistrar())
        #expect(controller.bindings == [.defaultStatusItemLock, original])
        #expect(defaults.bool(forKey: GlobalShortcutController.presetSeedKey))
        try controller.save([original])
        #expect(GlobalShortcutController(defaults: defaults, registrar: ShortcutTestRegistrar()).bindings == [original])
        try controller.save([])
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let archive = try AppDataBackup.create(defaults: defaults, backgroundURL: image)
        let target = ShortcutTestPreferences()
        try AppDataBackup.restore(archive, defaults: target, domain: "click-preset", backgroundURL: image)
        #expect(GlobalShortcutController(defaults: target, registrar: ShortcutTestRegistrar()).bindings.isEmpty)
    }

    @Test func clickPresetRespectsEditsDisabledStateAndRecording() throws {
        let defaults = ShortcutTestPreferences()
        let controller = GlobalShortcutController(defaults: defaults, registrar: ShortcutTestRegistrar())
        var received: [GlobalShortcutBinding] = []
        controller.activate { received.append($0) }
        #expect(!controller.performStatusItemClick(modifiers: []))
        #expect(!controller.performStatusItemClick(modifiers: [.option, .command]))
        #expect(controller.performStatusItemClick(modifiers: [.option, .capsLock]))
        #expect(received.last?.actions == [.dataLock])
        controller.setRecording(true)
        #expect(!controller.performStatusItemClick(modifiers: [.option]))
        controller.setRecording(false)
        var preset = GlobalShortcutBinding.defaultStatusItemLock
        preset.statusItemModifiers = NSEvent.ModifierFlags([.control, .shift]).rawValue
        preset.actions = [.sensitiveHide]
        try controller.save([preset])
        #expect(!controller.performStatusItemClick(modifiers: [.option]))
        #expect(controller.performStatusItemClick(modifiers: [.control, .shift]))
        #expect(received.last?.actions == [.sensitiveHide])
        preset.isEnabled = false
        try controller.save([preset])
        #expect(!controller.performStatusItemClick(modifiers: [.control, .shift]))
        #expect(!GlobalShortcutController(defaults: defaults, registrar: ShortcutTestRegistrar()).bindings[0].isEnabled)
        controller.stop()
        #expect(!controller.performStatusItemClick(modifiers: [.option]))
    }

    @Test func clickTriggersValidateAndKeepLegacyKeyboardDataReadable() throws {
        let preset = GlobalShortcutBinding.defaultStatusItemLock
        var invalid = preset
        for flags: UInt in [0, NSEvent.ModifierFlags.capsLock.rawValue] {
            invalid.statusItemModifiers = flags
            #expect(throws: DayPerkInputError.self) { try GlobalShortcutBinding.validate([invalid]) }
        }
        invalid = preset; invalid.shortcut = key()
        #expect(throws: DayPerkInputError.self) { try GlobalShortcutBinding.validate([invalid]) }
        var duplicate = preset; duplicate.id = UUID()
        #expect(throws: DayPerkInputError.self) { try GlobalShortcutBinding.validate([preset, duplicate]) }
        duplicate.isEnabled = false
        try GlobalShortcutBinding.validate([preset, duplicate])
        #expect(try JSONDecoder().decode(GlobalShortcutBinding.self, from: JSONEncoder().encode(preset)) == preset)
        let old = GlobalShortcutBinding(shortcut: key(), actions: [.workingOn])
        var fields = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        fields["futureField"] = ["ignored": true]
        let restored = try JSONDecoder().decode(GlobalShortcutBinding.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(restored == old && restored.statusItemModifiers == nil)
        let legacy = (0..<32).map { _ in GlobalShortcutBinding(shortcut: key(), actions: [.dataLock], isEnabled: false) }
        let defaults = ShortcutTestPreferences()
        defaults.set(try JSONEncoder().encode(legacy), forKey: GlobalShortcutController.storageKey)
        #expect(GlobalShortcutController(defaults: defaults, registrar: ShortcutTestRegistrar()).bindings.count == 33)
    }

    private func key(_ code: UInt32 = 5, characters: String = "g") -> GlobalShortcutKey {
        GlobalShortcutKey(keyCode: code, modifiers: NSEvent.ModifierFlags([.command, .option, .control]).rawValue, characters: characters)
    }

    @Test func keysRejectUnmodifiedAndReservedCombinationsAndShowStableKeyCaps() throws {
        try key().validate(checkSystemConflicts: false)
        #expect(key().displayName == "⌃⌥⌘G")
        let bare = GlobalShortcutKey(keyCode: 5, modifiers: 0, characters: "g")
        #expect(throws: DayPerkInputError.self) { try bare.validate(checkSystemConflicts: false) }
        let shifted = GlobalShortcutKey(keyCode: 5, modifiers: NSEvent.ModifierFlags.shift.rawValue, characters: "g")
        #expect(throws: DayPerkInputError.self) { try shifted.validate(checkSystemConflicts: false) }
        for code in [UInt32(1), 12, 13, 43, 49] {
            let reserved = GlobalShortcutKey(keyCode: code, modifiers: NSEvent.ModifierFlags.command.rawValue, characters: "key")
            #expect(throws: DayPerkInputError.self) { try reserved.validate(checkSystemConflicts: false) }
        }
        #expect(throws: DayPerkInputError.self) { try key(65535).validate(checkSystemConflicts: false) }
        #expect(key(49, characters: " ").displayName == "⌃⌥⌘␣")
        try key(123, characters: "←").validate(checkSystemConflicts: false)
    }

    @Test func oneKeyMayRunSeveralTargetsButNotContradictoryActionsOrDuplicateBindings() throws {
        let first = GlobalShortcutBinding(shortcut: key(), actions: [.workingOff, .caffeineOff, .sensitiveHide, .dataLock])
        try GlobalShortcutBinding.validate([first])
        #expect(throws: DayPerkInputError.self) {
            try GlobalShortcutBinding.validate([GlobalShortcutBinding(shortcut: key(), actions: [.workingOn, .workingOff])])
        }
        #expect(throws: DayPerkInputError.self) {
            try GlobalShortcutBinding.validate([first, GlobalShortcutBinding(shortcut: key(characters: "G"), actions: [.caffeineOn])])
        }
        var second = first; second.id = UUID(); second.isEnabled = false
        try GlobalShortcutBinding.validate([first, second])
        #expect(throws: DayPerkInputError.self) { try GlobalShortcutBinding.validate([GlobalShortcutBinding()]) }
    }

    @Test func actionValuesResolveTogetherFromTheOriginalState() {
        let state = GlobalShortcutState(working: true, caffeine: false, sensitive: false, data: true)
        let values = state.resolving([.workingToggle, .caffeineToggle, .sensitiveToggle, .dataToggle])
        #expect(values == [.working: false, .caffeine: true, .sensitive: true, .data: false])
        #expect(state.resolving([.workingOff, .caffeineOn, .sensitiveShow, .dataUnlock]) == [.working: false, .caffeine: true, .sensitive: false, .data: false])
    }

    @Test func legacyNamesRemainReadableWithoutChangingTheirShortcutOrActions() throws {
        let original = GlobalShortcutBinding(shortcut: key(), actions: [.workingOff, .caffeineOff])
        var values = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        values.removeValue(forKey: "name")
        let restored = try JSONDecoder().decode(GlobalShortcutBinding.self, from: JSONSerialization.data(withJSONObject: values))
        #expect(restored.name == nil && restored.id == original.id)
        #expect(restored.shortcut == original.shortcut && restored.actions == original.actions && restored.isEnabled == original.isEnabled)
        #expect(restored.displayName.contains(GlobalShortcutAction.workingOff.title))
        #expect(restored.displayName.contains(try #require(original.shortcut).displayName))
        try GlobalShortcutBinding.validate([restored])
    }

    @Test func namesNormalizePersistAndRoundTripThroughBackupWhileInvalidNamesFail() throws {
        let source = ShortcutTestPreferences()
        let controller = GlobalShortcutController(defaults: source, registrar: ShortcutTestRegistrar())
        let named = GlobalShortcutBinding(name: "  办公 👩‍💻  ", shortcut: key(), actions: [.workingOff, .caffeineOff])
        try controller.save([named])
        let stored = try #require(controller.bindings.first)
        #expect(stored.name == "办公 👩‍💻" && stored.displayName == "办公 👩‍💻")
        #expect(stored.id == named.id && stored.shortcut == named.shortcut && stored.actions == named.actions)
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: image)
        let target = ShortcutTestPreferences()
        try AppDataBackup.restore(archive, defaults: target, domain: "shortcut-names", backgroundURL: image)
        let restored = GlobalShortcutController(defaults: target, registrar: ShortcutTestRegistrar())
        #expect(restored.bindings == [stored])
        var blank = named; blank.name = " \n "
        try controller.save([blank])
        #expect(controller.bindings.first?.name == nil)
        #expect(controller.bindings.first?.displayName.isEmpty == false)
        for name in [String(repeating: "界", count: 81), "名称\n换行", "名称\u{0000}"] {
            var invalid = named; invalid.name = name
            #expect(throws: DayPerkInputError.self) { try controller.save([invalid]) }
        }
    }

    @Test func registrationConflictAndStorageFailureKeepThePreviousConfiguration() throws {
        let defaults = ShortcutTestPreferences()
        let registrar = ShortcutTestRegistrar()
        let controller = GlobalShortcutController(defaults: defaults, registrar: registrar)
        controller.activate { _ in }
        let first = GlobalShortcutBinding(shortcut: key(), actions: [.workingOff])
        try controller.save([first])
        let saved = defaults.data(forKey: GlobalShortcutController.storageKey)
        let second = GlobalShortcutBinding(shortcut: key(4, characters: "h"), actions: [.caffeineOff])
        registrar.reject = second.id
        #expect(throws: DayPerkInputError.self) { try controller.save([second]) }
        #expect(controller.bindings == [first] && registrar.active == [first])
        #expect(controller.registrationErrors[second.id] != nil)
        #expect(defaults.data(forKey: GlobalShortcutController.storageKey) == saved)
        registrar.reject = nil; defaults.refuseWrites = true
        #expect(throws: CocoaError.self) { try controller.save([second]) }
        #expect(controller.bindings == [first] && registrar.active == [first])
        #expect(defaults.data(forKey: GlobalShortcutController.storageKey) == saved)
    }

    @Test func carbonRegistrationReportsConflictsAndReleasesTheCombination() throws {
        let shortcut = GlobalShortcutKey(keyCode: 90, modifiers: NSEvent.ModifierFlags([.control, .option, .command, .shift]).rawValue,
                                         characters: "F20")
        try #require(!shortcut.conflictsWithSystem)
        let first = CarbonGlobalShortcutRegistrar()
        let second = CarbonGlobalShortcutRegistrar()
        defer { first.removeAll(); second.removeAll() }
        let binding = GlobalShortcutBinding(shortcut: shortcut, actions: [.workingOff])
        try #require(first.install([binding], trigger: { _ in }).isEmpty)
        #expect(second.install([binding], trigger: { _ in })[binding.id] == OSStatus(eventHotKeyExistsErr))
        first.removeAll()
        #expect(second.install([binding], trigger: { _ in }).isEmpty)
    }

    @Test func recordingSuspendsActionsAndRestoresThemWithoutASecondActivation() throws {
        let registrar = ShortcutTestRegistrar()
        let controller = GlobalShortcutController(defaults: ShortcutTestPreferences(), registrar: registrar)
        var actions: [[GlobalShortcutAction]] = []
        controller.activate { actions.append($0.actions) }
        let binding = GlobalShortcutBinding(shortcut: key(), actions: [.workingOff, .caffeineOff])
        try controller.save([binding])
        registrar.fire(binding.id)
        #expect(actions == [[.workingOff, .caffeineOff]])
        controller.setRecording(true)
        #expect(registrar.active.isEmpty)
        registrar.fire(binding.id)
        #expect(actions.count == 1)
        controller.setRecording(false)
        registrar.fire(binding.id)
        #expect(actions.count == 2)
        controller.stop()
        #expect(registrar.active.isEmpty)
    }

    @Test func backupRestoresShortcutDefinitionsAndRejectsMalformedOrConflictingActions() throws {
        let source = ShortcutTestPreferences()
        let controller = GlobalShortcutController(defaults: source, registrar: ShortcutTestRegistrar())
        #expect(controller.bindings == [.defaultStatusItemLock])
        let bindings = [GlobalShortcutBinding(shortcut: key(), actions: [.sensitiveHide, .dataLock])]
        try controller.save(bindings)
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: image)
        let target = ShortcutTestPreferences()
        try AppDataBackup.restore(archive, defaults: target, domain: "shortcuts", backgroundURL: image)
        let imported = GlobalShortcutController(defaults: target, registrar: ShortcutTestRegistrar())
        #expect(imported.bindings == bindings)
        source.set(try JSONEncoder().encode([GlobalShortcutBinding(shortcut: key(), actions: [.dataLock, .dataUnlock])]), forKey: GlobalShortcutController.storageKey)
        let invalid = try AppDataBackup.create(defaults: source, backgroundURL: image)
        #expect(try AppDataBackup.inspect(invalid).skipped == [GlobalShortcutController.storageKey])
        source.set(Data("invalid".utf8), forKey: GlobalShortcutController.storageKey)
        let damaged = GlobalShortcutController(defaults: source, registrar: ShortcutTestRegistrar())
        #expect(damaged.loadError != nil && damaged.bindings.isEmpty)
        #expect(source.data(forKey: GlobalShortcutController.storageKey) == Data("invalid".utf8))
    }

    @Test func shortcutCaffeineControlDoesNotRunTheConfiguredWorkLink() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 10)))
        var plan = WorkPlan(startMinute: 9 * 60, endMinute: 18 * 60, ratePerSecond: 1, linkCaffeine: true)
        plan.automation.caffeineStartsWork = true; plan.automation.caffeineStopsWork = true
        var state = WorkTrackingState()
        state.setCaffeine(true, at: now, plan: plan, calendar: calendar, triggerAutomation: false)
        #expect(state.caffeineEnabled && !state.isWorking)
        state.setCaffeine(false, at: now, plan: plan, calendar: calendar, triggerAutomation: false)
        state.setCaffeine(true, at: now, plan: plan, calendar: calendar)
        #expect(state.caffeineEnabled && state.isWorking)
        let evening = now.addingTimeInterval(10 * 3600)
        state.setCaffeine(false, at: evening, plan: plan, calendar: calendar, triggerAutomation: false)
        #expect(!state.caffeineEnabled && state.isWorking)
    }

    @Test func shortcutProtectingActionsSkipLinksButRetainProtectionCleanup() {
        let defaults = ShortcutTestPreferences()
        let access = SalaryAccessController(defaults: defaults)
        let privacy = PrivacySettings(defaults: defaults)
        var automatic = 0, cleanup = 0
        access.dataWillLock = { automatic += 1 }
        access.sensitiveInformationWillHide = { automatic += 1 }
        access.protectedInformationWillHide = { cleanup += 1 }
        access.applyShortcutPrivacy(hidden: true, locked: true, privacy: privacy)
        #expect(privacy.isPrivacyModeEnabled && access.isDataLocked)
        #expect(automatic == 0 && cleanup == 2)
        access.setSensitiveInformationHidden(true, privacy: privacy)
        access.lockAllData()
        #expect(automatic == 2 && cleanup == 4)
    }

    @Test func unlockingAndRevealingRequiresOneSuccessfulAuthenticationAndDoesNotRunUnlockLink() {
        let defaults = ShortcutTestPreferences()
        defaults.set(true, forKey: "allDataLocked"); defaults.set(true, forKey: "isPrivacyModeEnabled")
        var response: ((Bool) -> Void)?, prompts = 0, automatic = 0
        let access = SalaryAccessController(defaults: defaults, authenticate: { _, done in response = done; prompts += 1 })
        let privacy = PrivacySettings(defaults: defaults)
        access.dataDidUnlock = { automatic += 1 }
        access.applyShortcutPrivacy(hidden: false, locked: false, privacy: privacy)
        #expect(prompts == 1 && access.isDataLocked && privacy.isPrivacyModeEnabled)
        response?(false)
        #expect(access.isDataLocked && privacy.isPrivacyModeEnabled)
        access.applyShortcutPrivacy(hidden: false, locked: false, privacy: privacy)
        response?(true)
        #expect(prompts == 2 && access.settingsUnlocked && !privacy.isPrivacyModeEnabled && automatic == 0)
        access.revokeAuthorization()
        access.applyShortcutPrivacy(hidden: nil, locked: false, privacy: privacy)
        #expect(prompts == 3)
        access.lockAllData()
        response?(true)
        #expect(access.isDataLocked && !access.settingsUnlocked)
    }
}

private final class ShortcutTestPreferences: UserDataPreferences {
    var values: [String: Any] = [:]
    var refuseWrites = false
    func object(forKey key: String) -> Any? { values[key] }
    func set(_ value: Any?, forKey key: String) { values[key] = value }
    func removeObject(forKey key: String) { values[key] = nil }
    func dictionaryRepresentation() -> [String: Any] { values }
    func persistentDomain(forName: String) -> [String: Any]? { values }
    func setPersistentDomain(_ domain: [String: Any], forName: String) { values = domain }
    func synchronize() -> Bool { !refuseWrites }
}

private final class ShortcutTestRegistrar: GlobalShortcutRegistering {
    var active: [GlobalShortcutBinding] = []
    var reject: UUID?
    private var trigger: ((UUID) -> Void)?
    func install(_ bindings: [GlobalShortcutBinding], trigger: @escaping (UUID) -> Void) -> [UUID: OSStatus] {
        active = bindings.filter(\.isEnabled)
        self.trigger = trigger
        return reject.map { id in bindings.contains(where: { $0.id == id }) ? [id: OSStatus(eventHotKeyExistsErr)] : [:] } ?? [:]
    }
    func removeAll() { active = []; trigger = nil }
    func fire(_ id: UUID) { trigger?(id) }
}
