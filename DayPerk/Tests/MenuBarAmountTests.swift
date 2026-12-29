import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct MenuBarAmountTests {
    @MainActor @Test func validatesAllFourStepsBeforeSaving() {
        #expect(CorrectionSteps.validated(["30", "1", "2", "1440"]) == [30, 1, 2, 1440])
        for bad in ["", "-1", "0", "1.5", "1441", "2a"] {
            #expect(CorrectionSteps.validated(["30", bad, "1", "30"]) == nil)
        }
    }

    @MainActor @Test func correctionStepsStayInRange() {
        #expect([0, 1, 17, 1441].map(CorrectionSteps.minutes) == [1, 1, 17, 1440])
        var draft = QuickTimeDraft()
        for step in [-30, -1, 1, 30] { draft.adjust(step, recorded: 3600) }
        #expect(draft.seconds(recorded: 3600) == 3600)
    }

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
            let quick = NSHostingView(rootView: QuickTimeCorrection(model: model, day: model.businessTodayKey, dismiss: {})
                .buttonStyle(BrewButtonStyle()).environment(\.locale, language.currentLocale))
            quick.sizingOptions = []
            window.setContentSize(NSSize(width: 430, height: 420))
            window.contentView = quick
            quick.layoutSubtreeIfNeeded()
            let preview = try #require(quick.bitmapImageRepForCachingDisplay(in: quick.bounds))
            quick.cacheDisplay(in: quick.bounds, to: preview)
            try #require(preview.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("quick-" + locale.rawValue + ".png"))
            #expect(!window.isVisible && !window.isKeyWindow)
        }
    }

    @Test func oldDataKeepsEarnedValueAndOptionsSurviveBackupAndRestore() throws {
        let old = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let settings = MoneyDisplaySettings(defaults: old)
        #expect(settings.menuBarAmountContent == .earned && settings.menuBarAmountColors)
        settings.setMenuBarAmountContent(.balance); settings.setMenuBarAmountColors(true)
        settings.reloadFromStorage()
        #expect(settings.menuBarAmountContent == .balance && settings.menuBarAmountColors)
        let archive = try AppDataBackup.create(defaults: old, backgroundURL: old.directory.appendingPathComponent("none.png"))
        #expect(archive.version == 1 && archive.schemaVersion == DataSchemaVersion.current.text)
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
                let expected: NSColor? = value < 0 ? .systemRed : value > 0 ? .systemGreen : .black
                #expect(StatusBarPresentation.amountColor(100 - value, content: .earned, expectedIncome: 100, colorEnabled: true, visible: true, decimalPlaces: places) == expected)
                #expect(StatusBarPresentation.amountColor(value, content: .balance, expectedIncome: 100, colorEnabled: false, visible: true, decimalPlaces: places) == expected)
                #expect(StatusBarPresentation.amountColor(value, content: .earned, expectedIncome: 100, colorEnabled: false, visible: true, decimalPlaces: places) == nil)
                for content in MenuBarAmountContent.allCases {
                    #expect(StatusBarPresentation.amountColor(value, content: content, expectedIncome: 100, colorEnabled: true, visible: false, decimalPlaces: places) == nil)
                    #expect(StatusBarPresentation.amount(value, privateMode: true, decimalPlaces: places).isEmpty)
                    #expect(StatusBarPresentation.amount(value, privateMode: false, showcase: true, decimalPlaces: places).isEmpty)
                }
            }
            let tiny = -0.49 / pow(10, Double(places))
            #expect(!StatusBarPresentation.amount(tiny, privateMode: false, decimalPlaces: places).hasPrefix("-"))
            #expect(StatusBarPresentation.amountColor(100 + tiny, content: .earned, expectedIncome: 100, colorEnabled: true, visible: true, decimalPlaces: places) == .black)
        }
        #expect(StatusBarPresentation.amount(-123.45, privateMode: false, decimalPlaces: 2) == "-123.45")
    }

    @Test func updateKeepsActiveTimeAndQuickCorrectionContinuesCounting() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let now = Date()
        let key = WorkPlan.dayKey(now, calendar: .current)
        let state = WorkTrackingState(caffeineEnabled: true, isWorking: true, lastTick: now.addingTimeInterval(-5),
            days: [WorkDayTotal(id: key, seconds: 3600)], activeWorkday: key)
        try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(state)])
        let controller = WorkTrackingController(defaults: store, observeSystem: false, continueUpdate: true)
        controller.updatePlan(WorkPlan(ratePerSecond: 0.5), at: now)
        #expect(controller.resumedForUpdate)
        #expect(controller.state.days.first?.seconds == 3605)
        try controller.correctToday(seconds: 4500, at: now)
        #expect(controller.state.days.first?.earned == 2250)
        controller.checkpoint(at: now.addingTimeInterval(3))
        #expect(controller.state.days.first?.seconds == 4503)
        #expect(controller.state.isWorking && controller.state.caffeineEnabled)
    }

    @Test func quickTimeRepeatedClicksAndHoverNeverDoubleCount() {
        var draft = QuickTimeDraft()
        for _ in 0 ..< 1000 {
            for minutes in [30, 30, 60, -60, -30, -30] {
                let original = draft.seconds(recorded: 3600)
                draft.hover(minutes, inside: true)
                let preview = draft.preview(recorded: 3600)
                #expect(draft.seconds(recorded: 3600) == original)
                draft.adjust(minutes, recorded: 3600)
                #expect(draft.seconds(recorded: 3600) == preview)
                #expect(draft.preview(recorded: 3600) == preview)
            }
        }
        #expect(draft.seconds(recorded: 3605) == 3605)
        draft.hover(60, inside: true)
        draft.hover(-30, inside: true)
        draft.hover(60, inside: false)
        #expect(draft.preview(recorded: 900) == 0)
        draft.hover(-30, inside: false)
        #expect(draft.preview(recorded: 900) == 900)
        draft.typed = "00:30:00"
        draft.hover(60, inside: true)
        #expect(draft.displayTime(recorded: 100) == "01:30:00")
        #expect(draft.seconds(recorded: 100) == 1800)
        draft.hover(60, inside: false)
        #expect(draft.displayTime(recorded: 100) == "00:30:00")
        for _ in 0 ..< 20 { draft.adjust(30, recorded: 100) }
        #expect(draft.typed == "10:30:00")
        draft.typed = "9999:59:59"
        draft.adjust(60, recorded: 0)
        #expect(draft.typed == "9999:59:59")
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
