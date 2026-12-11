import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.documentation.export-options"))
struct ReportExportRenderingTests {
    @Test func exportOptionsStructureAndStatusDistributionRenderOffscreenInBothLanguages() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        try UserDataStore.shared.replace(with: ["appCurrency": "CNY", "dayperkPayrollRegion": "CN", "dayperkBaseSalary": 10000.0, "userProfile_current": JSONEncoder().encode(SalaryProfile(name: "", monthlySalary: 10000, workdaysPerMonth: 22))])
        MoneyDisplaySettings.shared.setCurrency(.cny)
        #if DAYPERK_LOCAL_PREVIEW
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        try LocalPreviewWorkStatusScenarios.install(bundleID: LocalPreviewMode.bundleIdentifier, localTestingEnabled: true,
            calendar: calendar, currencyCode: "CNY")
        #endif
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        model.access.dataDidUnlock = nil; model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            MoneyDisplaySettings.shared.reloadFromStorage(); AppearanceSettings.shared.reloadFromStorage(); language.setLanguage(previous)
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkReportExportReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let definitions = WorkStatusDefinition.presets
        let totals = Array(definitions.prefix(5)).enumerated().map { WorkStatusTotal(definition: $0.element, seconds: Double(5 - $0.offset) * 1800) }
        for locale in [AppLanguage.chinese, .english] {
            language.setLanguage(locale)
            let style: BrewVisualStyle = locale == .chinese ? .ink : .artDeco
            model.appearance.selectStyle(style)
            let artwork = BrewPreparedArtwork(paintings: BrewStyleArtworkPreparation.preparedPaintings(style))
            let interval = WorkReport.make(days: [], containing: model.businessDate, period: .month, calendar: model.workCalendar).interval
            try await capture(WorkReportExportView(model: model, interval: interval).environment(\.brewPreparedArtwork, artwork), size: CGSize(width: 1000, height: 720), to: directory.appendingPathComponent("export-" + locale.rawValue + ".png"), exerciseFields: true)
            var template = model.currentPayrollTemplate(name: L10n.text("templates.title"), locationID: "country.CN")
            template.program.parameters = [PayrollRuleParameter(id: "allowance", name: L10n.text("templates.input"), requiresInput: true), PayrollRuleParameter(id: "rate", name: L10n.text("templates.constant"), value: Decimal(string: "0.08")!, isRuleConstant: true)]
            template.program.rules = [PayrollAtomicRule(id: "extra", name: L10n.text("templates.input"), expression: "allowance * rate", role: .income)]
            var library = model.payrollTemplates.library
            library.templates = [template]; library.activeTemplateID = template.id
            try model.payrollTemplates.save(library)
            try await capture(PayrollTemplateView(model: model).environment(\.brewPreparedArtwork, artwork),
                size: CGSize(width: 1000, height: 760), to: directory.appendingPathComponent("templates-" + locale.rawValue + ".png"))
            try await capture(PayrollTemplateEditor(model: model, store: model.payrollTemplates, original: template, save: { _ in })
                .environment(\.brewPreparedArtwork, artwork), size: CGSize(width: 800, height: 760), to: directory.appendingPathComponent("structure-" + locale.rawValue + ".png"))
            try await capture(WorkStatusDistributionView(totals: totals, definitions: definitions, calendar: model.workCalendar)
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).background(BrewBackground(appearance: model.appearance)).environment(\.brewPreparedArtwork, artwork)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette()).preferredColorScheme(style.palette().scheme),
                size: CGSize(width: 760, height: 390), to: directory.appendingPathComponent("distribution-" + locale.rawValue + ".png"))
        }
    }

    private func scrollViews(_ view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
    }

    private func capture<V: View>(_ view: V, size: CGSize, to url: URL, exerciseFields: Bool = false) async throws {
        let probe = ExportPreviewFrames()
        let host = NSHostingView(rootView: view.environment(\.locale, LocalizationManager.shared.currentLocale)
            .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                GeometryReader { geometry in
                    let _ = { probe.values = anchors.mapValues { geometry[$0] } }()
                    Color.clear.allowsHitTesting(false)
                }
            })
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        window.orderFront(nil)
        func settle() async throws {
            host.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(180))
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        }
        try await settle()
        func bitmap(_ area: CGRect) throws -> Data {
            var area = area
            if !host.isFlipped { area.origin.y = host.bounds.height - area.maxY }
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: area))
            host.cacheDisplay(in: area, to: bitmap)
            return try #require(bitmap.representation(using: .png, properties: [:]))
        }
        if exerciseFields {
            func toggle(_ target: String = "export-field-currency") throws {
                let frame = try #require(probe.values[target])
                let point = CGPoint(x: frame.midX, y: host.isFlipped ? frame.midY : host.bounds.height - frame.midY)
                let location = host.convert(point, to: nil)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                        eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)))
                }
            }
            let preview = try #require(probe.values["export-live-preview"])
            let original = try bitmap(preview)
            try toggle(); try await settle()
            #expect(try bitmap(preview) != original)
            try toggle(); try await settle()
            #expect(try bitmap(preview) == original)
            let horizontal = scrollViews(host).first { ($0.documentView?.bounds.width ?? 0) > $0.contentView.bounds.width + 100 }
            let scroller = try #require(horizontal)
            let origin = scroller.contentView.bounds.origin
            scroller.contentView.scroll(to: CGPoint(x: origin.x + 120, y: origin.y))
            scroller.reflectScrolledClipView(scroller.contentView)
            try await settle()
            #expect(scroller.contentView.bounds.origin.x > origin.x)
            #expect(try bitmap(preview) != original)
            scroller.contentView.scroll(to: origin); scroller.reflectScrolledClipView(scroller.contentView)
            try await settle()
            try toggle("export-zoom-out"); try await settle()
            #expect(try bitmap(preview) != original)
            try toggle("export-zoom-in"); try await settle()
            #expect(try bitmap(preview) == original)
        }
        try bitmap(host.bounds).write(to: url)
        #expect(window.frame.maxX < 0 && !window.isKeyWindow)
    }
}

@MainActor private final class ExportPreviewFrames {
    var values: [String: CGRect] = [:]
}
