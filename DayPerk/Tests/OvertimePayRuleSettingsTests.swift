import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimePayRuleSettingsTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func decimalDraftValuesFollowLocaleAndDiscardWithoutSaving() throws {
        try OvertimeTimeValueTests().withIncomeModel(foreign: false, overtimeRule: nil) { model, _ in
            let before = UserDataStore.shared.dictionaryRepresentation()
            let saved = model.configuration
            #expect(saved.overtimePayRule.basis == .fixedDays)
            #expect(saved.overtimePayRule.fixedDays == 21.75)
            #expect(saved.overtimePayRule.standardDailyHours == 8)
            var draft = ConfigurationDraft(saved, locale: Locale(identifier: "de_DE"))
            #expect(draft.values["overtimePaidDays"] == "21,75")
            draft.values["overtimePaidDays"] = "22,5"
            draft.values["overtimeStandardHours"] = "7,5"
            let fixed = try draft.parsedOvertimePayRule()
            #expect(fixed.fixedDays == 22.5 && fixed.standardDailyHours == 7.5)
            draft.config.overtimePayRule.basis = .daily
            draft.values["overtimeDailyAmount"] = "123,45"
            let daily = try draft.parsedOvertimePayRule()
            #expect(daily.dailyAmount == 123.45 && daily.standardDailyHours == 7.5)
            draft.updateLocale(Locale(identifier: "en_US"))
            #expect(draft.values["overtimeDailyAmount"] == "123.45")
            draft.config.overtimePayRule.basis = .monthlyWorkdays
            draft.values["overtimePaidDays"] = ""
            draft.values["overtimeDailyAmount"] = ""
            #expect(try draft.parsedOvertimePayRule().basis == .monthlyWorkdays)
            draft = ConfigurationDraft(model.configuration)
            #expect(try draft.parsedOvertimePayRule() == saved.overtimePayRule)
            #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        }
        try OvertimeTimeValueTests().withIncomeModel(foreign: true, overtimeRule: nil) { model, _ in
            #expect(model.configuration.overtimePayRule.basis == .monthlyWorkdays)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func migratedHourlyPayRemainsExactAcrossDraftAndLanguageChangesWithoutSaving() throws {
        try OvertimeTimeValueTests().withIncomeModel(foreign: false, overtimeRule: nil) { model, _ in
            let before = UserDataStore.shared.dictionaryRepresentation()
            let legacy = Data(#"{"basis":"hourly","fixedDays":21.75,"standardDailyHours":7.5,"hourlyAmount":123.45}"#.utf8)
            let migrated = try JSONDecoder().decode(OvertimePayRule.self, from: legacy)
            #expect(migrated.basis == .daily && migrated.dailyAmount == 925.875)
            var configuration = model.configuration
            configuration.overtimePayRule = migrated
            var draft = ConfigurationDraft(configuration, locale: Locale(identifier: "en_US"))
            #expect(draft.values["overtimeDailyAmount"] == "925.875")
            let rate = migrated.baseRatePerSecond(monthlyBasic: 10000, regularWorkdays: 23, referenceSeconds: 28800)
            for identifier in ["de_DE", "fr_FR", "zh_CN", "zh_TW", "ja_JP", "ko_KR", "en_US"] {
                draft.updateLocale(Locale(identifier: identifier))
                let parsed = try draft.parsedOvertimePayRule()
                #expect(parsed == migrated)
                #expect(parsed.baseRatePerSecond(monthlyBasic: 10000, regularWorkdays: 23, referenceSeconds: 28800) == rate)
            }
            #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeEditorSelectsAllThreeBasesAndEditsDecimalFields() throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        try OvertimeTimeValueTests().withIncomeModel(foreign: false, overtimeRule: nil) { model, _ in
            let before = UserDataStore.shared.dictionaryRepresentation()
            let state = OvertimeRuleEditorTestState(ConfigurationDraft(model.configuration, locale: Locale(identifier: "en_US")))
            let host = NSHostingView(rootView: OvertimeRuleEditorTestHost(state: state))
            host.sizingOptions = []; host.safeAreaRegions = []
            let window = NSWindow(contentRect: CGRect(x: 160, y: 240, width: 660, height: 220), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
            defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
            settle(host)
            try choose(.fixedDays, host: host)
            var fields = descendants(host).compactMap { $0 as? NSTextField }.filter(\.isEditable)
            #expect(fields.count == 2)
            #expect(Set(fields.map(\.stringValue)) == ["21.75", "8"])
            let paidDays = try #require(fields.first { $0.stringValue == "21.75" })
            try edit(paidDays, text: "22.5", host: host)
            #expect(state.draft.values["overtimePaidDays"] == "22.5")
            try capture(host, name: "fixed-paid-days")
            try choose(.monthlyWorkdays, host: host)
            #expect(state.draft.config.overtimePayRule.basis == .monthlyWorkdays)
            fields = descendants(host).compactMap { $0 as? NSTextField }.filter(\.isEditable)
            #expect(fields.isEmpty)
            try capture(host, name: "monthly-regular-workdays")
            try choose(.daily, host: host)
            #expect(state.draft.config.overtimePayRule.basis == .daily)
            fields = descendants(host).compactMap { $0 as? NSTextField }.filter(\.isEditable)
            #expect(fields.count == 2)
            let daily = try #require(fields.first { $0.stringValue == "0" })
            let standardHours = try #require(fields.first { $0.stringValue == "8" })
            try edit(daily, text: "123.45", host: host)
            try edit(standardHours, text: "7.5", host: host)
            let parsedDaily = try state.draft.parsedOvertimePayRule()
            #expect(parsedDaily.dailyAmount == 123.45 && parsedDaily.standardDailyHours == 7.5)
            #expect(!daily.stringValue.contains("¥"))
            try capture(host, name: "custom-gross-daily")
            #expect(host.frame.width == 660 && host.frame.height == 220)
            #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        }
    }

    private func choose(_ basis: OvertimePayBasis, host: NSView) throws {
        let popup = try #require(descendants(host).compactMap { $0 as? NSPopUpButton }.first)
        var openedMenu: NSMenu?
        var didSelect = false
        var titles: [String] = []
        var selectionTimer: Timer?
        let observer = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { note in
            guard openedMenu == nil, let menu = note.object as? NSMenu else { return }
            openedMenu = menu
            let timer = Timer(timeInterval: 0.08, repeats: false) { _ in
                titles = menu.items.map(\.title)
                if let index = menu.items.firstIndex(where: { $0.title == L10n.text("overtime.rule.basis." + basis.rawValue) }) {
                    menu.performActionForItem(at: index)
                    didSelect = true
                }
                menu.cancelTracking()
            }
            selectionTimer = timer
            RunLoop.main.add(timer, forMode: .common)
            RunLoop.main.add(timer, forMode: .eventTracking)
        }
        let timeout = Timer(timeInterval: 1.5, repeats: false) { _ in (openedMenu ?? popup.menu)?.cancelTracking() }
        RunLoop.main.add(timeout, forMode: .common)
        RunLoop.main.add(timeout, forMode: .eventTracking)
        defer { selectionTimer?.invalidate(); timeout.invalidate(); NotificationCenter.default.removeObserver(observer) }
        popup.performClick(nil)
        settle(host)
        #expect(openedMenu != nil)
        #expect(didSelect)
        for option in OvertimePayBasis.allCases { #expect(titles.contains(L10n.text("overtime.rule.basis." + option.rawValue))) }
    }

    private func edit(_ field: NSTextField, text: String, host: NSView) throws {
        field.stringValue = text
        field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        settle(host)
    }

    private func settle(_ host: NSView) {
        for _ in 0 ..< 8 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            host.layoutSubtreeIfNeeded()
        }
    }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
    private func capture(_ view: NSView, name: String) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkOvertimeRuleSettingsReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
        print("加班口径设置原生截图：" + directory.appendingPathComponent(name + ".png").path)
    }
}

@MainActor private final class OvertimeRuleEditorTestState: ObservableObject {
    @Published var draft: ConfigurationDraft
    init(_ draft: ConfigurationDraft) { self.draft = draft }
}

private struct OvertimeRuleEditorTestHost: View {
    @ObservedObject var state: OvertimeRuleEditorTestState
    var body: some View {
        OvertimePayRuleEditor(rule: $state.draft.config.overtimePayRule, values: $state.draft.values, currencySymbol: "¥")
            .padding(20).frame(width: 660, height: 220)
            .background(AppearanceSettings.shared.palette.canvas).preferredColorScheme(AppearanceSettings.shared.palette.scheme)
    }
}
