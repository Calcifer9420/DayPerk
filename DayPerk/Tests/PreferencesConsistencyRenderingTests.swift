import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct PreferencesConsistencyRenderingTests {
    @Test func correctionButtonsAndLeaveSegmentEntryRenderWithoutActivatingAWindow() async throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        model.appearance.selectStyle(.ink)
        LocalizationManager.shared.setLanguage(try #require(AppLanguage.allCases.first { $0.rawValue == "zh-Hans" }))
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            LocalizationManager.shared.setLanguage(language)
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
        }
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        let palette = BrewVisualStyle.ink.palette()
        let view = WorkDataCorrectionView(model: model)
            .scrollContentBackground(.hidden).fontDesign(BrewVisualStyle.ink.skin.fontDesign)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette)
            .environment(\.colorScheme, .light).environment(\.locale, LocalizationManager.shared.currentLocale)
            .environment(\.timeZone, model.workCalendar.timeZone)
            .background {
                BrewBackground(appearance: model.appearance)
                    .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette)
            }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkConsistencyReview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try await capture(AnyView(view), size: CGSize(width: 900, height: 1800), file: output.appendingPathComponent("ink-correction.png"))
        print("计时修正按钮后台原生截图：" + output.appendingPathComponent("ink-correction.png").path)
        var draft = LeaveRequestDraft()
        draft.beginSelection()
        draft.base.start = try #require(model.workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        draft.base.end = try #require(model.workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 16)))
        let leave = AnyView(Form { LeaveEditorSections(model: model, draft: .constant(draft)) }
            .formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden))
        let editor = leave.buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
            .fontDesign(BrewVisualStyle.ink.skin.fontDesign)
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette)
            .environment(\.colorScheme, .light).environment(\.locale, LocalizationManager.shared.currentLocale)
            .environment(\.timeZone, model.workCalendar.timeZone)
            .background {
                BrewBackground(appearance: model.appearance)
                    .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette)
            }
        try await capture(AnyView(editor), size: CGSize(width: 900, height: 600), file: output.appendingPathComponent("ink-leave-segment-entry.png"))
        print("休假分段入口后台原生截图：" + output.appendingPathComponent("ink-leave-segment-entry.png").path)
        try draft.confirm(addSegment: true, persist: { _ in })
        draft.selection.start = try #require(model.workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 5)))
        draft.selection.end = try #require(model.workCalendar.date(from: DateComponents(year: 2026, month: 12, day: 8)))
        draft.selection.portion = .afternoon; draft.selection.pay = .unpaid
        for (language, style, code) in [(AppLanguage.chinese, BrewVisualStyle.ink, "zh-CN"), (.english, .artDeco, "en")] {
            LocalizationManager.shared.setLanguage(language)
            model.appearance.selectStyle(style)
            await Task.detached { BrewStyleArtworkPreparation.prepare(style) }.value
            let palette = style.palette()
            let form = AnyView(Form { LeaveEditorSections(model: model, draft: .constant(draft)) }
                .formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden))
            let page = form.buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
                .fontDesign(style.skin.fontDesign)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .environment(\.colorScheme, palette.scheme).environment(\.locale, LocalizationManager.shared.currentLocale)
                .environment(\.timeZone, model.workCalendar.timeZone)
                .background {
                    BrewBackground(appearance: model.appearance)
                        .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                }
            let file = output.appendingPathComponent("leave-range-editor-" + code + ".png")
            try await capture(AnyView(page), size: CGSize(width: 790, height: 640), file: file)
            print("README休假分段后台原生截图：" + file.path)
            let calendar = HolidayCalendarView(overrides: .constant(model.configuration.dateOverrides),
                selectedDate: .constant(draft.selection.start), region: model.regional.region,
                subdivision: model.regional.selectedPolicy.subdivision, workCalendar: model.workCalendar,
                leaveDays: model.leaveDays, selectionEnd: .constant(draft.selection.end),
                confirmedRange: draft.base.start ... draft.base.end, selectionBounds: draft.selectionBounds,
                selectionID: draft.selectedSegmentID)
                .padding(24).buttonStyle(BrewButtonStyle()).fontDesign(style.skin.fontDesign)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .environment(\.colorScheme, palette.scheme).environment(\.locale, LocalizationManager.shared.currentLocale)
                .background { BrewBackground(appearance: model.appearance) }
            try await capture(AnyView(calendar), size: CGSize(width: 790, height: 500),
                file: output.appendingPathComponent("leave-calendar-" + code + ".png"))
        }
    }

    @Test func styleGalleryReadmeScreensShowTheActualAppearancePage() async throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let previousLanguage = LocalizationManager.shared.currentLanguage
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        model.appearance.selectStyle(.ink)
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            LocalizationManager.shared.setLanguage(previousLanguage)
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
        }
        let thumbnails = await Task.detached {
            var paintings: [String: NSImage] = [:]
            for style in BrewVisualStyle.presets {
                paintings.merge(BrewStyleArtworkPreparation.preparedPaintings(style, windowPixelSize: 512, panelPixelSize: 512), uniquingKeysWith: { _, new in new })
            }
            return BrewPreparedArtwork(paintings: paintings)
        }.value
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkConsistencyReview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for code in ["zh-Hans", "en"] {
            LocalizationManager.shared.setLanguage(try #require(AppLanguage.allCases.first { $0.rawValue == code }))
            model.appearance.selectStyle(code == "en" ? .artDeco : .ink)
            var artwork = thumbnails
            artwork.paintings.merge(BrewStyleArtworkPreparation.preparedPaintings(model.appearance.style), uniquingKeysWith: { _, new in new })
            let gallery = AnyView(DayPerkPreferencesView(model: model, initialPage: .display).environment(\.brewPreparedArtwork, artwork))
            try await capture(gallery,
                size: CGSize(width: 980, height: 1240), file: output.appendingPathComponent("style-gallery-" + code + ".png"))
            try await capture(gallery,
                size: CGSize(width: 980, height: 1240), file: output.appendingPathComponent("appearance-" + code + ".png"))
            let panel = BrewStylePreviewPanel(style: .cubism, session: .constant(BrewStylePreviewSession()))
                .environment(\.locale, LocalizationManager.shared.currentLocale)
            let height = NSHostingView(rootView: panel).fittingSize.height
            try await capture(AnyView(panel), size: CGSize(width: 430, height: height),
                file: output.appendingPathComponent("cubism-readme-" + code + ".png"))
        }
    }

    @Test func rewardGoalReadmeScreensUseOnlyPreviewData() async throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let previousLanguage = LocalizationManager.shared.currentLanguage
        defer { LocalizationManager.shared.setLanguage(previousLanguage) }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkConsistencyReview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for code in ["zh-Hans", "en"] {
            LocalizationManager.shared.setLanguage(try #require(AppLanguage.allCases.first { $0.rawValue == code }))
            let preview = BrewRewardGoalPreviewSession()
            let style: BrewVisualStyle = code == "en" ? .artDeco : .ink
            await Task.detached { BrewStyleArtworkPreparation.prepare(style) }.value
            let palette = style.palette()
            let page = RewardGoalsView(controller: preview.controller, currencyCode: BrewRewardGoalPreviewSession.currencyCode,
                calendar: BrewStylePreviewSession.calendar, businessDay: BrewRewardGoalPreviewSession.businessDay,
                isTodaySettled: true)
                .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
                .modifier(BrewRewardGoalsTheme())
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .environment(\.locale, LocalizationManager.shared.currentLocale).environment(\.colorScheme, palette.scheme)
                .background(palette.canvas).foregroundStyle(Color.primary)
            try await capture(AnyView(page), size: CGSize(width: 1000, height: 730),
                file: output.appendingPathComponent("reward-goals-" + code + ".png"))
        }
    }

    @Test func nativePreviewsAndInkFormRenderWithoutActivatingAWindow() async throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let previousLanguage = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(try #require(AppLanguage.allCases.first { $0.rawValue == "zh-Hans" }))
        defer { LocalizationManager.shared.setLanguage(previousLanguage) }
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkConsistencyReview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for (style, page) in [(BrewVisualStyle.cubism, PreferencePage.salary), (.persian, .statistics)] {
            await Task.detached { BrewStyleArtworkPreparation.prepare(style) }.value
            try await capture(AnyView(BrewStylePreviewView(style: style, page: page)), size: CGSize(width: 900, height: 740), file: output.appendingPathComponent(style.rawValue + ".png"))
        }
        try await capture(AnyView(BrewStylePreviewView(style: .cubism, surface: .panel)),
            size: CGSize(width: 900, height: 740), file: output.appendingPathComponent("cubism-panel.png"))
        #expect(NSDictionary(dictionary: saved).isEqual(to: UserDataStore.shared.dictionaryRepresentation()))
        let model = DayPerkModel()
        defer { model.tracking.discardForRestore() }
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        let form = WorkLinkingView(config: .constant(model.configuration))
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light).scrollContentBackground(.hidden)
            .background {
                BrewVisualStyle.ink.palette().canvas
                BrewStyleBackdrop(style: .ink, palette: BrewVisualStyle.ink.palette(), panel: false)
            }
        try await capture(AnyView(form), size: CGSize(width: 900, height: 1100), file: output.appendingPathComponent("ink-linking.png"))
        print("后台原生界面证据：" + output.path)
    }

    private func capture(_ view: AnyView, size: CGSize, file: URL) async throws {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(600))
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if file.lastPathComponent.hasPrefix("leave-range-editor-") {
            var colors = Set<UInt32>()
            for y in stride(from: bitmap.pixelsHigh - 100, to: bitmap.pixelsHigh - 10, by: 7) {
                for x in stride(from: 10, to: bitmap.pixelsWide - 10, by: 19) {
                    let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    let red = UInt32((color.redComponent * 255).rounded())
                    let green = UInt32((color.greenComponent * 255).rounded())
                    let blue = UInt32((color.blueComponent * 255).rounded())
                    colors.insert(red << 16 | green << 8 | blue)
                }
            }
            #expect(colors.count > 4, "休假截图必须保留真实主题背景，不能用纯色表单替代")
        }
        if file.lastPathComponent.hasPrefix("style-gallery-") || file.lastPathComponent.hasPrefix("appearance-") {
            let scaleX = CGFloat(bitmap.pixelsWide) / size.width
            let scaleY = CGFloat(bitmap.pixelsHigh) / size.height
            for y in [326, 486, 646, 806] {
                for x in [239, 471, 703] {
                    var colors: Set<UInt32> = []
                    for sampleY in stride(from: y + 5, to: y + 57, by: 8) {
                        for sampleX in stride(from: x + 5, to: x + 190, by: 8) {
                            let color = try #require(bitmap.colorAt(x: Int(CGFloat(sampleX) * scaleX), y: Int(CGFloat(sampleY) * scaleY))?.usingColorSpace(.sRGB))
                            let red = UInt32((color.redComponent * 31).rounded())
                            let green = UInt32((color.greenComponent * 31).rounded())
                            let blue = UInt32((color.blueComponent * 31).rounded())
                            colors.insert(red << 10 | green << 5 | blue)
                        }
                    }
                    #expect(colors.count >= 4, Comment(rawValue: "皮肤缩略图不能是纯色占位：\(x),\(y)"))
                }
            }
        }
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: file)
        #expect(!window.isVisible && !window.isKeyWindow)
    }
}
