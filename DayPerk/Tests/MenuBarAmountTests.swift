import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct MenuBarAmountTests {
    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.menu-amount"))
    func nativeMenuBarSettingsRenderInBothReadmeLanguagesWithoutOpeningWindows() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        try UserDataStore.shared.replace(with: ["dayperkBaseSalary": 10000])
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            MoneyDisplaySettings.shared.reloadFromStorage(); AppearanceSettings.shared.reloadFromStorage()
            language.setLanguage(previous)
        }
        model.currency.setMenuBarAmountContent(.earned); model.currency.setMenuBarAmountColors(true)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkMenuBarOptionsReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for locale in [AppLanguage.chinese, .english] {
            language.setLanguage(locale)
            let style: BrewVisualStyle = locale == .chinese ? .ink : .artDeco
            model.appearance.selectStyle(style)
            let artwork = BrewPreparedArtwork(paintings: BrewStyleArtworkPreparation.preparedPaintings(style))
            let host = NSHostingView(rootView: DayPerkPreferencesView(model: model, initialPage: .display, initialSettingsCategory: .menuBar)
                .environment(\.brewPreparedArtwork, artwork))
            host.sizingOptions = []; host.safeAreaRegions = []
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 980, height: 680), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(120))
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(locale.rawValue + ".png"))
            #expect(!window.isVisible && !window.isKeyWindow)
        }
    }

    @Test func oldDataKeepsEarnedValueAndOptionsSurviveBackupAndRestore() throws {
        let old = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let settings = MoneyDisplaySettings(defaults: old)
        #expect(settings.menuBarAmountContent == .earned && !settings.menuBarAmountColors)
        settings.setMenuBarAmountContent(.balance); settings.setMenuBarAmountColors(true)
        settings.reloadFromStorage()
        #expect(settings.menuBarAmountContent == .balance && settings.menuBarAmountColors)
        let archive = try AppDataBackup.create(defaults: old, backgroundURL: old.directory.appendingPathComponent("none.png"))
        #expect(archive.version == 1 && archive.schemaVersion == "1.0")
        let restored = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        try AppDataBackup.restore(archive, defaults: restored, backgroundURL: restored.directory.appendingPathComponent("none.png"))
        let loaded = MoneyDisplaySettings(defaults: restored)
        #expect(loaded.menuBarAmountContent == .balance && loaded.menuBarAmountColors)
        #expect(MenuBarAmountContent.earned.value(earned: 945.97, balance: 454.22) == 945.97)
        #expect(MenuBarAmountContent.balance.value(earned: 945.97, balance: 454.22) == 454.22)
    }

    @Test func signedAmountsAndColorsUseTheDisplayedPrecisionAndRespectHiddenValues() {
        for places in 0 ... 2 {
            for value in [-100.0, 0, 100] {
                let expected: NSColor = value < 0 ? .systemRed : value > 0 ? .systemGreen : .black
                #expect(StatusBarPresentation.amountColor(value, content: .earned, colorEnabled: true, visible: true, decimalPlaces: places) == expected)
                #expect(StatusBarPresentation.amountColor(value, content: .balance, colorEnabled: false, visible: true, decimalPlaces: places) == expected)
                #expect(StatusBarPresentation.amountColor(value, content: .earned, colorEnabled: false, visible: true, decimalPlaces: places) == nil)
                for content in MenuBarAmountContent.allCases {
                    #expect(StatusBarPresentation.amountColor(value, content: content, colorEnabled: true, visible: false, decimalPlaces: places) == nil)
                    #expect(StatusBarPresentation.amount(value, privateMode: true, decimalPlaces: places).isEmpty)
                    #expect(StatusBarPresentation.amount(value, privateMode: false, showcase: true, decimalPlaces: places).isEmpty)
                }
            }
            let tiny = -0.49 / pow(10, Double(places))
            #expect(!StatusBarPresentation.amount(tiny, privateMode: false, decimalPlaces: places).hasPrefix("-"))
            #expect(StatusBarPresentation.amountColor(tiny, content: .earned, colorEnabled: true, visible: true, decimalPlaces: places) == .black)
        }
        #expect(StatusBarPresentation.amount(-123.45, privateMode: false, decimalPlaces: 2) == "-123.45")
    }

    @Test func menuBarOptionsAreLocalizedInEverySupportedLanguage() throws {
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["settings.menu_amount_content", "settings.menu_amount_content.earned", "settings.menu_amount_content.balance", "settings.menu_amount_colors", "settings.menu_amount_colors_help"] {
                #expect(bundle.localizedString(forKey: key, value: "missing", table: "Localizable") != "missing")
            }
        }
    }
}
