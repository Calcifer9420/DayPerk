import AppKit
import Testing
@testable import DayPerk

@MainActor struct GlobalShortcutLiveInputTests {
    @Test(.enabled(if: FileManager.default.fileExists(atPath: "/tmp/dayperk-live-shortcut-check.enabled")))
    func physicalKeyReachesTheRegisteredBindingAndItsActionsWithoutActivatingAWindow() async throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let name = "app.dayperk.tests.live-shortcut." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: name))
        let controller = GlobalShortcutController(defaults: defaults)
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        let before = UserDataStore.shared.dictionaryRepresentation()
        defer {
            controller.stop(); model.tracking.discardForRestore(); model.shortcuts.stop()
            defaults.removePersistentDomain(forName: name)
            try? UserDataStore.shared.replace(with: before)
        }
        model.access.unlockAllData(); model.access.unlockSettings()
        model.access.setSensitiveInformationHidden(false, privacy: model.privacy)
        var received = 0
        controller.activate { binding in
            received += 1
            model.performShortcutActions(binding)
        }
        let key = GlobalShortcutKey(keyCode: 25, modifiers: NSEvent.ModifierFlags([.control, .option, .command]).rawValue, characters: "9")
        try controller.save([GlobalShortcutBinding(shortcut: key, actions: [.workingOff, .caffeineOff, .sensitiveHide, .dataLock])])
        let output = URL(fileURLWithPath: "/tmp/dayperk-live-shortcut-result.json")
        func write(_ status: String) throws {
            let result: [String: Any] = ["status": status, "key": key.displayName, "received": received,
                "working": model.tracking.state.isWorking, "caffeine": model.tracking.state.caffeineEnabled,
                "sensitiveHidden": model.privacy.isPrivacyModeEnabled, "dataLocked": model.access.isDataLocked]
            try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]).write(to: output)
        }
        try write("ready")
        let deadline = Date().addingTimeInterval(600)
        while received == 0 && Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        try write(received > 0 ? "received" : "timedOut")
        #expect(received == 1)
        #expect(!model.tracking.state.isWorking && !model.tracking.state.caffeineEnabled)
        #expect(model.privacy.isPrivacyModeEnabled && model.access.isDataLocked)
    }
}
