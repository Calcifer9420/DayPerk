import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized) struct GlobalShortcutNameLayoutTests {
    @Test func nativeDefaultClickPresetCanBeReadWithoutOpeningAWindow() throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let manager = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { manager.setLanguage(previous); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkShortcutPresetReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let controller = GlobalShortcutController(defaults: UserDataStore(directory: directory.appendingPathComponent(UUID().uuidString)))
        var draft = controller.bindings
        for language in [AppLanguage.chinese, .english] {
            manager.setLanguage(language)
            for width in [420.0, 760.0] {
                let host = NSHostingView(rootView: GlobalShortcutSettingsView(controller: controller, draft: Binding(get: { draft }, set: { draft = $0 }))
                    .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
                    .scrollContentBackground(.hidden).background(BrewVisualStyle.custom.palette().canvas)
                    .environment(\.locale, manager.currentLocale).environment(\.brewVisualStyleOverride, .custom)
                    .environment(\.brewPaletteOverride, BrewVisualStyle.custom.palette()).environment(\.colorScheme, BrewVisualStyle.custom.palette().scheme))
                host.sizingOptions = []
                let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: width, height: 900), styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
                let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: image)
                #expect(!window.isVisible && !controller.isRecording)
                try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(language.rawValue + "-" + String(Int(width)) + ".png"))
                window.contentView = nil; window.close()
            }
        }
        #expect(draft == [.defaultStatusItemLock])
    }

    @Test func nameAndHierarchyCopyExistsInEverySupportedLanguage() throws {
        let keys = ["shortcut.name", "shortcut.rename", "shortcut.new_name", "shortcut.key", "shortcut.actions", "shortcut.enable_named", "shortcut.error.invalid_name"]
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let text = bundle.localizedString(forKey: key, value: "missing", table: "Localizable")
                #expect(!text.isEmpty && text != "missing", Comment(rawValue: language.rawValue + ": " + key))
                if key == "shortcut.enable_named" { #expect(text.contains("%@")) }
            }
        }
    }

    @Test func nativeNamedCardsKeepTheirHierarchyAtNarrowAndRegularWidthsInSevenLanguages() throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let manager = LocalizationManager.shared
        let previous = manager.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { manager.setLanguage(previous); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkShortcutNameReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let controller = GlobalShortcutController(defaults: UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        var draft = [
            GlobalShortcutBinding(name: "离开办公桌 · Away from desk", shortcut: shortcut(5, "g"), actions: [.workingOff, .caffeineOff, .sensitiveHide, .dataLock]),
            GlobalShortcutBinding(shortcut: shortcut(4, "h"), actions: [.workingOn, .caffeineOn], isEnabled: false),
        ]
        let initial = draft
        for language in AppLanguage.allCases where language != .system {
            manager.setLanguage(language)
            #expect(draft[0].displayName == "离开办公桌 · Away from desk")
            #expect(draft[1].displayName.contains(GlobalShortcutAction.workingOn.title))
            for width in [420.0, 640.0] {
                let host = NSHostingView(rootView: GlobalShortcutSettingsView(controller: controller, draft: Binding(get: { draft }, set: { draft = $0 }))
                    .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
                    .scrollContentBackground(.hidden).background(BrewVisualStyle.custom.palette().canvas)
                    .environment(\.locale, manager.currentLocale)
                    .environment(\.brewVisualStyleOverride, .custom)
                    .environment(\.brewPaletteOverride, BrewVisualStyle.custom.palette())
                    .environment(\.colorScheme, BrewVisualStyle.custom.palette().scheme))
                host.sizingOptions = []
                let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: width, height: 1100), styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.contentView = host
                host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
                let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: image)
                #expect(host.bounds.width == width && image.pixelsWide >= Int(width))
                #expect(!window.isVisible && !controller.isRecording && controller.bindings == [.defaultStatusItemLock])
                try #require(image.representation(using: .png, properties: [:]))
                    .write(to: directory.appendingPathComponent(language.rawValue + "-" + String(Int(width)) + "-cards.png"))
                window.contentView = nil; window.close()
            }
        }
        #expect(draft == initial)
        print("快捷键名称七语言完整原生布局：" + directory.path)
    }

    private func shortcut(_ code: UInt32, _ characters: String) -> GlobalShortcutKey {
        GlobalShortcutKey(keyCode: code, modifiers: NSEvent.ModifierFlags([.control, .option, .command]).rawValue, characters: characters)
    }
}
