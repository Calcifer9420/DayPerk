import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.form-audit"))
struct PreferencesFormAuditTests {
    @Test func narrowSettingsTabs() async throws {
        let language = LocalizationManager.shared.currentLanguage
        defer { LocalizationManager.shared.setLanguage(language) }
        let width = PreferencesWindowLayout.minimumSize.width - PreferencesWindowLayout.sidebarWidth - 48
        for locale in AppLanguage.allCases where locale != .system {
            LocalizationManager.shared.setLanguage(locale)
            let options = SettingsCategory.allCases.map {
                BrewSegmentedControl<SettingsCategory>.Option(value: $0, title: $0.title)
            }
            let tabs = VStack(spacing: 8) {
                ForEach(SettingsCategory.allCases) { category in
                    BrewSegmentedControl(title: L10n.text("settings.categories"), selection: .constant(category),
                                         options: options, showsLabel: false)
                }
            }
            try await capture(tabs, name: locale.rawValue + "-narrow-tabs", height: 300, width: width)
        }
    }

    @Test func localizedPages() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        try UserDataStore.shared.replace(with: ["appCurrency": "CNY", "dayperkPayrollRegion": "CN", "dayperkBaseSalary": 114514.0])
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil
        model.access.unlockAllData()
        model.access.unlockSettings()
        model.shortcuts.stop()
        defer {
            model.tracking.discardForRestore()
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
            LocalizationManager.shared.setLanguage(language)
        }
        for language in AppLanguage.allCases where language != .system {
            LocalizationManager.shared.setLanguage(language)
            let prefix = language.rawValue + "-"
            for (index, page) in PreferencePage.allCases.enumerated() where page != .display {
                try await capture(DayPerkPreferencesView(model: model, initialPage: page), name: prefix + String(index), height: page == .salary ? 2100 : 960)
            }
            for category in SettingsCategory.allCases {
                try await capture(DayPerkPreferencesView(model: model, initialPage: .display, initialSettingsCategory: category),
                                  name: prefix + String(describing: category))
            }
            try await capture(DayPerkPreferencesView(model: model, initialPage: .today, initialCorrectionTab: .income), name: prefix + "income")
        }
    }

    @Test func allPagesRegionsAndEmptyStatesRenderWithoutTakingFocus() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        try UserDataStore.shared.replace(with: ["appCurrency": "CNY", "dayperkPayrollRegion": "CN", "dayperkBaseSalary": 114514.0])
        #if DAYPERK_LOCAL_PREVIEW
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        try LocalPreviewWorkStatusScenarios.install(bundleID: LocalPreviewMode.bundleIdentifier, localTestingEnabled: true,
            calendar: calendar, currencyCode: "CNY")
        #endif
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil; model.access.unlockAllData(); model.access.unlockSettings(); model.shortcuts.stop()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage(); LocalizationManager.shared.setLanguage(language)
        }
        for (locale, style, prefix) in [(AppLanguage.chinese, BrewVisualStyle.postImpressionism, "zh-Hans"),
                                        (.english, .artDeco, "en"), (.chinese, .ink, "zh-CN")] {
            LocalizationManager.shared.setLanguage(locale)
            model.appearance.selectStyle(style)
            for page in PreferencePage.allCases {
                try await capture(DayPerkPreferencesView(model: model, initialPage: page), name: locale.rawValue + "-page-" + page.icon)
            }
            for category in [SettingsCategory.menuBar, .privacy, .shortcuts] {
                try await capture(DayPerkPreferencesView(model: model, initialPage: .display, initialSettingsCategory: category),
                    name: locale.rawValue + "-settings-" + String(describing: category))
            }
            for region in PayrollRegion.allCases where region != .china {
                let preferred = ["US": "us-san-jose", "SG": "sg-singapore", "KR": "kr-seoul", "JP": "jp-nagoya", "AU": "au-sydney", "CA": "ca-vancouver", "HK": "hk-hong-kong", "MO": "mo-macau"]
                let policy = PayrollCatalog.bundled.policies(for: region).first { $0.id == preferred[region.rawValue] } ?? PayrollCatalog.bundled.policies(for: region).first ?? .custom
                var input = RegionalPayInput(); input.amount = 114514; input.frequency = .monthly
                if policy.effectiveEmploymentKind == .domesticWorker { input.choices["cpfStatus"] = "foreigner" }
                try model.saveRegionalSettings(region: region, input: input, policy: policy, timeZoneID: policy.timeZone)
                try model.saveBenefits([], region: region, currency: policy.currency)
                try await capture(DayPerkPreferencesView(model: model), name: prefix + "-region-" + region.rawValue)
            }
            let template = model.currentPayrollTemplate(name: L10n.text("templates.title"), locationID: "country.CUSTOM")
            try await capture(PayrollTemplateEditor(model: model, store: model.payrollTemplates, original: template, save: { _ in }),
                name: locale.rawValue + "-template-editor")
            var draft = LeaveRequestDraft(); draft.beginSelection()
            draft.base.start = try #require(model.workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 20)))
            draft.base.end = try #require(model.workCalendar.date(from: DateComponents(year: 2027, month: 1, day: 10)))
            try draft.confirm(addSegment: true, persist: { _ in })
            draft.selection.start = try #require(model.workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 30)))
            draft.selection.end = try #require(model.workCalendar.date(from: DateComponents(year: 2027, month: 1, day: 3)))
            draft.selection.pay = .unpaid
            let form = Form { LeaveEditorSections(model: model, draft: .constant(draft)) }
                .formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
                .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).background(BrewBackground(appearance: model.appearance))
                .environment(\.locale, LocalizationManager.shared.currentLocale).preferredColorScheme(model.appearance.palette.scheme)
            try await capture(form, name: locale.rawValue + "-leave-segments")
            let interval = try #require(model.workCalendar.dateInterval(of: .month, for: model.businessDate))
            let data = try ReportChartExport.data(controller: model.workStatus, interval: interval, plan: model.businessPlan,
                days: model.reportRecords, locale: LocalizationManager.shared.currentLocale, calendar: model.workCalendar)
            let image = try ReportChartPreviewImage(data: data, filename: "report.png")
            try await capture(ReportChartPreviewView(model: model, preview: image), name: prefix + "-chart-preview", height: 760, width: 1000)
            try await capture(form, name: prefix + "-leave-cards")
            for region in [PayrollRegion.unitedStates, .custom] {
                let policy = PayrollCatalog.bundled.policies(for: region).first ?? .custom
                try model.saveRegionalSettings(region: region, input: RegionalPayInput(), policy: policy, timeZoneID: policy.timeZone)
                let view = RegionalPayrollView(model: model)
                    .background(BrewBackground(appearance: model.appearance)).preferredColorScheme(model.appearance.palette.scheme)
                    .environment(\.locale, LocalizationManager.shared.currentLocale)
                try await capture(view, name: locale.rawValue + "-regional-detail-" + region.rawValue, height: 2200)
            }
            try model.saveRegionalSettings(region: .china, input: RegionalPayInput(), policy: .custom, timeZoneID: "Asia/Shanghai")
        }
    }

    private func capture<V: View>(_ view: V, name: String, height: CGFloat = 820, width: CGFloat = 980) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkFormAudit")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let size = NSSize(width: width, height: height)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        PreferencesWindowLayout.install(host, in: window)
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(180)); host.layoutSubtreeIfNeeded()
        if name.hasSuffix("-template-editor") {
            #expect(window.firstResponder is SheetInitialFocusView)
        } else {
            #expect(window.firstResponder === window.contentView)
        }
        #expect(!window.isVisible && !window.isKeyWindow)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
        print("原生表单检查：" + name)
    }
}
