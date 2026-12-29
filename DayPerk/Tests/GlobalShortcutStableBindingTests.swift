import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct GlobalShortcutStableBindingTests {
    @Test func deferredNameEditingAfterRemovingTheRowReadsSnapshotAndCannotModifyAnotherRow() {
        let original = makeBinding("编辑中"), other = makeBinding("保留项")
        var draft = [original, other]
        let binding = GlobalShortcutSettingsView.binding(for: original, in: Binding(get: { draft }, set: { draft = $0 }))
        let name = binding.name, enabled = binding.isEnabled, actions = binding.actions
        draft.removeFirst()
        #expect(name.wrappedValue == original.name && enabled.wrappedValue == original.isEnabled)
        #expect(actions.wrappedValue == original.actions)
        name.wrappedValue = "延迟结束编辑"; enabled.wrappedValue = false; actions.wrappedValue = [.dataLock]
        #expect(draft == [other])
    }

    @Test func deferredCallbacksAfterClearingAllRowsCannotResurrectAnItem() {
        let original = makeBinding("未保存名称")
        var draft = [original]
        let binding = GlobalShortcutSettingsView.binding(for: original, in: Binding(get: { draft }, set: { draft = $0 }))
        let name = binding.name, status = binding.statusID, automation = binding.triggersAutomation
        draft = []
        #expect(name.wrappedValue == original.name && status.wrappedValue == original.statusID)
        name.wrappedValue = "结束编辑回调"; status.wrappedValue = "rest"; automation.wrappedValue = false
        #expect(draft.isEmpty)
    }

    @Test func capturedFieldsKeepWritingOnlyTheirOriginalUUIDAfterReordering() {
        let first = makeBinding("第一项"), editing = makeBinding("编辑项"), last = makeBinding("最后一项")
        var draft = [first, editing, last]
        let binding = GlobalShortcutSettingsView.binding(for: editing, in: Binding(get: { draft }, set: { draft = $0 }))
        let name = binding.name, status = binding.statusID, automation = binding.triggersAutomation
        #expect(GlobalShortcutSettingsView.move(editing.id, to: first.id, in: &draft))
        name.wrappedValue = "重排后名称"; status.wrappedValue = "rest"; automation.wrappedValue = false
        #expect(draft[0].id == editing.id && draft[0].name == "重排后名称")
        #expect(draft[0].statusID == "rest" && !draft[0].triggersAutomation)
        #expect(draft[1] == first && draft[2] == last)
    }

    @Test func restoringAnExistingUUIDReadsItsCurrentValueAndReplacingUUIDsRejectsStaleWrites() {
        let original = makeBinding("保存项")
        var draft = [original]
        let binding = GlobalShortcutSettingsView.binding(for: original, in: Binding(get: { draft }, set: { draft = $0 }))
        let name = binding.name
        draft[0].name = "当前项"
        #expect(name.wrappedValue == "当前项")
        let replacement = makeBinding("新项")
        draft = [replacement]
        #expect(name.wrappedValue == original.name)
        name.wrappedValue = "旧回调"
        #expect(draft == [replacement])
    }

    @Test func aFieldBindingCannotChangeTheIdentityOfItsRow() {
        let original = makeBinding("目标项"), replacement = makeBinding("其他项")
        var draft = [original]
        let binding = GlobalShortcutSettingsView.binding(for: original, in: Binding(get: { draft }, set: { draft = $0 }))
        binding.wrappedValue = replacement
        #expect(draft == [original])
    }

    private func makeBinding(_ name: String) -> GlobalShortcutBinding {
        GlobalShortcutBinding(name: name, actions: [.caffeineOff, .sensitiveHide], statusID: "focus", triggersAutomation: true)
    }
}
