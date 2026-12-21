import AppKit
import Foundation
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct GlobalShortcutReorderTests {
    @Test func movingBothDirectionsKeepsEveryBindingValueAndSavingAndBackupPreserveOrder() throws {
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let controller = GlobalShortcutController(defaults: defaults, registrar: ReorderTestRegistrar())
        let initial = [makeBinding(5, "g", "午休", status: "rest"), makeBinding(4, "h", "返回办公桌", status: "focus"), makeBinding(40, "k", "隐藏信息", status: nil)]
        var reordered = initial
        #expect(GlobalShortcutSettingsView.move(initial[0].id, to: initial[2].id, in: &reordered))
        #expect(reordered == [initial[1], initial[2], initial[0]])
        #expect(GlobalShortcutSettingsView.move(initial[0].id, to: initial[1].id, in: &reordered))
        #expect(reordered == initial)
        #expect(GlobalShortcutSettingsView.move(initial[2].id, to: initial[0].id, in: &reordered))
        #expect(reordered == [initial[2], initial[0], initial[1]])
        try controller.save(reordered)
        #expect(GlobalShortcutController(defaults: defaults, registrar: ReorderTestRegistrar()).bindings == reordered)
        let archive = try AppDataBackup.create(defaults: defaults, backgroundURL: defaults.directory.appendingPathComponent("none.png"))
        let target = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        try AppDataBackup.restore(archive, defaults: target, domain: "shortcut-order", backgroundURL: target.directory.appendingPathComponent("none.png"))
        #expect(GlobalShortcutController(defaults: target, registrar: ReorderTestRegistrar()).bindings == reordered)
    }

    @Test func missingAndUnchangedTargetsDoNotLoseOrModifyBindings() {
        let original = [makeBinding(5, "g", "午休", status: "rest"), makeBinding(4, "h", "返回办公桌", status: "focus")]
        var values = original
        #expect(!GlobalShortcutSettingsView.move(UUID(), to: original[0].id, in: &values))
        #expect(!GlobalShortcutSettingsView.move(original[0].id, to: UUID(), in: &values))
        #expect(!GlobalShortcutSettingsView.move(original[0].id, to: original[0].id, in: &values))
        #expect(values == original)
    }

    @Test func differentlySizedCardsUseTheirFullHeightsForReorderTargets() throws {
        let down = try #require(DragReorderLayout(source: 0, translation: 280, heights: [420, 510, 340], spacing: 0))
        #expect(down.target == 1 && down.offset(at: 1) == -420 && down.offset(at: 2) == 0)
        let up = try #require(DragReorderLayout(source: 2, translation: -740, heights: [420, 510, 340], spacing: 0))
        #expect(up.target == 0 && up.offset(at: 0) == 340 && up.offset(at: 1) == 340)
    }

    @Test func automationAndReorderHelpExistsInAllSevenLanguages() throws {
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["shortcut.automation_help", "shortcut.drag_reorder", "shortcut.reordered"] {
                #expect(bundle.localizedString(forKey: key, value: "missing", table: "Localizable") != "missing")
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeCardsShowTheCheckboxHelpDeleteAndDragHandleAtNarrowAndRegularWidths() throws {
        let language = LocalizationManager.shared, previousLanguage = LocalizationManager.shared.currentLanguage
        let previousStored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { language.setLanguage(previousLanguage); UserDataStore.shared.set(previousStored, forKey: "appLanguage") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkShortcutCardsReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let controller = GlobalShortcutController(defaults: defaults, registrar: ReorderTestRegistrar())
        let statuses = WorkStatusController(defaults: defaults)
        var draft = [makeBinding(5, "g", "午休 · Afternoon break", status: "rest")]
        let initial = draft
        for locale in [AppLanguage.chinese, .german] {
            language.setLanguage(locale)
            for style in [BrewVisualStyle.custom, .ink, .porcelain] {
                for width in [420.0, 640.0] {
                    let host = NSHostingView(rootView: GlobalShortcutSettingsView(controller: controller, workStatus: statuses, draft: Binding(get: { draft }, set: { draft = $0 }))
                        .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
                        .scrollContentBackground(.hidden).background(style.palette().canvas)
                        .environment(\.locale, language.currentLocale)
                        .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                        .environment(\.colorScheme, style.palette().scheme))
                    host.sizingOptions = []; host.safeAreaRegions = []
                    let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: width, height: 820), styleMask: .borderless, backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false; window.contentView = host
                    host.layoutSubtreeIfNeeded()
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    #expect(host.bounds.width == width && !window.isVisible && !controller.isRecording)
                    try #require(bitmap.representation(using: .png, properties: [:]))
                        .write(to: directory.appendingPathComponent(locale.rawValue + "-" + style.rawValue + "-" + String(Int(width)) + ".png"))
                    window.contentView = nil; window.close()
                }
            }
        }
        #expect(draft == initial && controller.bindings == [.defaultStatusItemLock])
        print("快捷键排序卡片原生布局：" + directory.path)
    }

    private func makeBinding(_ keyCode: UInt32, _ characters: String, _ name: String, status: String?) -> GlobalShortcutBinding {
        GlobalShortcutBinding(name: name, shortcut: GlobalShortcutKey(keyCode: keyCode, modifiers: NSEvent.ModifierFlags([.command, .option, .control]).rawValue, characters: characters),
            actions: [.caffeineOff, .sensitiveHide], statusID: status, triggersAutomation: true)
    }
}

private final class ReorderTestRegistrar: GlobalShortcutRegistering {
    func install(_ bindings: [GlobalShortcutBinding], trigger: @escaping (UUID) -> Void) -> [UUID: OSStatus] { [:] }
    func removeAll() {}
}
