import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

struct WorkStatusSettingsUITests {
    @MainActor @Test func handoffInputRespectsLocaleAndRejectsInvalidRanges() {
        #expect(WorkStatusSettingsView.handoffSeconds("0", locale: Locale(identifier: "en")) == 0)
        #expect(WorkStatusSettingsView.handoffSeconds("3600", locale: Locale(identifier: "en")) == 3600)
        #expect(WorkStatusSettingsView.handoffSeconds("10.25", locale: Locale(identifier: "en")) == 10.25)
        #expect(WorkStatusSettingsView.handoffSeconds("10,25", locale: Locale(identifier: "de")) == 10.25)
        #expect(WorkStatusSettingsView.handoffSeconds("10,25", locale: Locale(identifier: "fr")) == 10.25)
        for value in ["", "NaN", "Infinity", "-1", "3600.01", "1,234.5"] {
            #expect(WorkStatusSettingsView.handoffSeconds(value, locale: Locale(identifier: "en")) == nil)
        }
    }

    @Test func newStatusRulesHaveCompleteTranslations() throws {
        let keys = ["workstatus.preset.work", "workstatus.default_work", "workstatus.default_rest", "workstatus.handoff_seconds",
                    "workstatus.handoff_help", "workstatus.handoff_invalid", "workstatus.direct_work_toggle",
                    "workstatus.direct_work_toggle_help", "workstatus.direct_work_toggle_locked"]
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let translated = bundle.localizedString(forKey: key, value: nil, table: nil)
                #expect(translated != key && !translated.isEmpty)
            }
            #expect(bundle.localizedString(forKey: "workstatus.handoff_help", value: nil, table: nil).contains("3600"))
        }
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func lockedWorkControlsRenderWithoutChangingWorkOrPreferences() throws {
        let domain = "app.dayperk.tests.status-ui." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkStatusController(defaults: defaults)
        controller.setEnabled(true)
        controller.setAllowsDirectWorkToggle(false)
        controller.setHandoffSeconds(10.25)
        let saved = defaults.persistentDomain(forName: domain) ?? [:]
        let mergedBefore = defaults.dictionaryRepresentation()
        let appearance = AppearanceSettings.shared
        let style = appearance.style, theme = appearance.theme, background = appearance.background
        let userSnapshot = UserDataStore.shared.dictionaryRepresentation()
        var work = true
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkWorkStatusUIReview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var rendered: [Data] = []
        for enabled in [true, false] {
            let content = DashboardSwitchRow(appearance: appearance, title: L10n.text("ui.working_track_earnings.6c6c56ea"),
                value: Binding(get: { work }, set: { work = $0 }), help: InfoHelp(text: L10n.text("workstatus.help")),
                enabled: enabled, lockedReason: L10n.text("workstatus.direct_work_toggle_locked"))
                .padding(20).frame(width: 430, height: 88).background(BrewVisualStyle.ink.palette().surface)
                .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
                .environment(\.colorScheme, BrewVisualStyle.ink.palette().scheme)
            let image = try render(content, size: NSSize(width: 430, height: 88), scheme: .light)
            let data = try png(image)
            rendered.append(data)
            try data.write(to: output.appendingPathComponent(enabled ? "work-enabled.png" : "work-locked.png"))
        }
        let palette = appearance.palette
        let settingsView = WorkStatusSettingsView(controller: controller).frame(width: 780, height: 800)
            .preferredColorScheme(palette.scheme).tint(palette.color).fontDesign(style.skin.fontDesign)
            .environment(\.colorScheme, palette.scheme).environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
        let settings = try render(settingsView, size: NSSize(width: 780, height: 800), scheme: palette.scheme)
        try png(settings).write(to: output.appendingPathComponent("work-status-settings.png"))
        #expect(work)
        let persistedAfter = defaults.persistentDomain(forName: domain) ?? [:]
        #expect((persistedAfter as NSDictionary).isEqual(to: saved))
        let mergedAfter = defaults.dictionaryRepresentation()
        let mergedChanges = Set(mergedBefore.keys).union(mergedAfter.keys).filter { key in
            !NSDictionary(dictionary: [key: mergedBefore[key] ?? NSNull()]).isEqual(to: [key: mergedAfter[key] ?? NSNull()])
        }.sorted()
        print("测试持久域键：\(persistedAfter.keys.sorted())；合并全域变化键：\(mergedChanges)")
        #expect(rendered[0] != rendered[1])
        #expect(appearance.style == style && appearance.theme == theme && appearance.background == background)
        #expect((UserDataStore.shared.dictionaryRepresentation() as NSDictionary).isEqual(to: userSnapshot))
        var preview = BrewStylePreviewSession()
        preview.statuses.enabled = true
        preview.statuses.allowsDirectWorkToggle = false
        #expect(!preview.canDirectlySetWorking)
        preview.statuses.enabled = false
        #expect(preview.canDirectlySetWorking)
        print("在岗状态设置与开关原生离屏图：\(output.path)")
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func lockedPageKeepsStatusAndClockOutActionsWithoutPayrollFields() throws {
        let domain = "app.dayperk.tests.locked-status-actions." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkStatusController(defaults: defaults)
        controller.setAllowsDirectWorkToggle(false)
        var actions = 0
        var images: [String: Data] = [:]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkWorkStatusUIReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for recording in [false, true] {
            controller.setEnabled(recording)
            for allowed in [false, true] {
                let palette = BrewVisualStyle.ink.palette()
                let controls = LockedWorkStatusActions(controller: controller, clockOutTitle: L10n.text("clockout.action"),
                    canClockOut: allowed, clockOut: { actions += 1 })
                let content = controls.padding(16).frame(width: 386, height: 72)
                    .background(palette.surface).foregroundStyle(.primary).environment(\.colorScheme, .light)
                    .environment(\.brewPaletteOverride, palette).environment(\.brewVisualStyleOverride, .ink)
                let bitmap = try render(content, size: NSSize(width: 386, height: 72), scheme: .light) { host in
                    let buttons = nativeButtons(host)
                    let menus = buttons.filter { $0.menu != nil }
                    #expect((!menus.isEmpty) == recording)
                    if recording {
                        #expect(menus.allSatisfy { $0.isEnabled && $0.bounds.width > 0 && $0.bounds.height > 0 })
                    }
                    let values = buttons.map { ["type": String(describing: type(of: $0)), "title": $0.title,
                        "menu": $0.menu == nil ? "false" : "true", "enabled": $0.isEnabled ? "true" : "false"] }
                    try? JSONEncoder().encode(values).write(to: directory.appendingPathComponent("locked-actions-\(recording)-\(allowed)-controls.json"))
                }
                let data = try png(bitmap)
                images["\(recording)-\(allowed)"] = data
                try data.write(to: directory.appendingPathComponent("locked-actions-\(recording)-\(allowed).png"))
                let recognized = try recognizedText(bitmap)
                if recording && allowed {
                    #expect(recognized.replacingOccurrences(of: " ", with: "").contains(L10n.text("clockout.action").replacingOccurrences(of: " ", with: "")))
                }
                for key in ["ui.time_value_rate.7f5be965", "ui.today_s_expected_income.2bf2322e", "ui.monthly_time_value.f7582b0b"] {
                    #expect(!recognized.contains(L10n.text(key)))
                }
                #expect(recognized.range(of: #"[$€¥]|\d{2}:\d{2}"#, options: .regularExpression) == nil)
                let before = actions
                controls.activateClockOut()
                #expect(actions == before + (recording && allowed ? 1 : 0))
            }
        }
        #expect(images["false-false"] == images["false-true"])
        #expect(images["true-false"] != images["true-true"])
        #expect(images["false-true"] != images["true-true"])
        #expect(actions == 1)
    }

    @MainActor private func nativeButtons(_ root: NSView) -> [NSButton] {
        ((root as? NSButton).map { [$0] } ?? []) + root.subviews.flatMap { nativeButtons($0) }
    }

    private func recognizedText(_ bitmap: NSBitmapImageRep) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        let image = try #require(bitmap.cgImage)
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    @MainActor private func render<V: View>(_ content: V, size: NSSize, scheme: ColorScheme, inspect: (NSHostingView<V>) -> Void = { _ in }) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: content)
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: size.width, height: size.height), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        inspect(host)
        #expect(!window.isVisible && !window.isKeyWindow && !window.isMainWindow)
        #expect(NSScreen.screens.allSatisfy { !$0.frame.intersects(window.frame) })
        return bitmap
    }


    private func png(_ image: NSBitmapImageRep) throws -> Data {
        try #require(image.representation(using: .png, properties: [:]))
    }
}
