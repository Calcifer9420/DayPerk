import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct GlobalShortcutSettingsTests {
    @MainActor @Test func rebuildingTheLocalizedEditorKeepsItsUnsavedExternalDraft() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let controller = GlobalShortcutController(defaults: UserDataStore(directory: directory))
        var draft = controller.bindings
        let binding = Binding(get: { draft }, set: { draft = $0 })
        let original = GlobalShortcutSettingsView(controller: controller, draft: binding)
        let edited = GlobalShortcutBinding(name: "离开办公桌", actions: [.workingOff, .caffeineOff])
        original.draft.append(edited)
        let rebuilt = GlobalShortcutSettingsView(controller: controller, draft: binding)
        #expect(rebuilt.draft == controller.bindings + [edited])
        #expect(controller.bindings == [.defaultStatusItemLock])
        rebuilt.draft = controller.bindings
        #expect(original.draft == controller.bindings)
    }

    @Test func everyActionHasAnEditableTarget() {
        let grouped = GlobalShortcutTarget.allCases.flatMap(\.actions)
        #expect(Set(grouped) == Set(GlobalShortcutAction.allCases))
        #expect(grouped.count == GlobalShortcutAction.allCases.count)
        #expect(PreferencePage.allCases.last == .display)
    }

    @MainActor @Test func recorderCapturesEquivalentKeysWithoutExecutingTheMenuCommand() throws {
        let view = ShortcutKeyCaptureView()
        var captured: GlobalShortcutKey?
        view.active = true
        view.onCapture = { captured = $0 }
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command, .control],
            timestamp: 0, windowNumber: 0, context: nil, characters: "k", charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 40))
        #expect(view.performKeyEquivalent(with: event))
        #expect(captured?.keyCode == 40)
        #expect(captured?.modifiers == NSEvent.ModifierFlags([.command, .control]).rawValue)
    }

    @MainActor @Test func recorderCancelClearAndRepeatDoNotBecomeShortcutActions() throws {
        let view = ShortcutKeyCaptureView()
        var cancelled = false, cleared = false, captures = 0
        view.onCancel = { cancelled = true }
        view.onClear = { cleared = true }
        view.onCapture = { _ in captures += 1 }
        func event(_ code: UInt16, repeatKey: Bool = false) throws -> NSEvent {
            try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: repeatKey, keyCode: code))
        }
        view.active = true
        view.keyDown(with: try event(53))
        #expect(cancelled && !view.active)
        view.active = true
        view.keyDown(with: try event(51))
        #expect(cleared && !view.active)
        view.active = true
        view.keyDown(with: try event(40, repeatKey: true))
        #expect(captures == 0)
    }
}
