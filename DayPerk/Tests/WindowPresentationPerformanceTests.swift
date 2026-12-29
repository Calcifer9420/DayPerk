import AppKit
import Combine
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct WindowPresentationPerformanceTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.showcase"))
    func showcaseEndsWhenItsPanelCloses() throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        let controller = StatusBarController(model: model, statusItem: nil)
        defer {
            model.tracking.discardForRestore()
            model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
        }
        model.privacy.isStatisticsShowcaseEnabled = true
        controller.popoverDidClose(Notification(name: NSPopover.didCloseNotification))
        #expect(!model.privacy.isStatisticsShowcaseEnabled)
        let settings = controller.prepareSettingsWindow(page: .statistics)
        model.privacy.isStatisticsShowcaseEnabled = true
        controller.windowWillClose(Notification(name: NSWindow.willCloseNotification, object: NSWindow()))
        #expect(model.privacy.isStatisticsShowcaseEnabled)
        settings.close()
        #expect(!model.privacy.isStatisticsShowcaseEnabled)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.presentation"))
    func reportsColdAndRepeatedNativeWindowPreparationWithoutShowingWindows() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        model.appearance.selectStyle(.ink)
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
        }
        var samples: [[String: Any]] = []
        let initialHeight = model.preferredPanelHeight
        let artworkStart = ProcessInfo.processInfo.systemUptime
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        samples.append(["stage": "artwork", "totalMS": (ProcessInfo.processInfo.systemUptime - artworkStart) * 1000])
        let controller = StatusBarController(model: model, statusItem: nil)
        for pass in 0 ..< 3 {
            let start = ProcessInfo.processInfo.systemUptime
            let view = try #require(controller.preparePopoverContent())
            let laidOut = ProcessInfo.processInfo.systemUptime
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            samples.append(["stage": "dashboard", "pass": pass, "layoutMS": (laidOut - start) * 1000,
                "totalMS": (ProcessInfo.processInfo.systemUptime - start) * 1000,
                "proposedHeight": view.bounds.height, "measuredHeight": model.preferredPanelHeight])
            let height = view.bounds.height
            await Task.yield()
            #expect(height == model.preferredPanelHeight)
            #expect(view.window?.isVisible != true && view.window?.isKeyWindow != true)
            if pass == 0 { try save(bitmap, name: "dashboard.png") }
        }
        var firstWindow: NSWindow?
        var firstRoot: NSView?
        for pass in 0 ..< 3 {
            let start = ProcessInfo.processInfo.systemUptime
            let window = controller.prepareSettingsWindow()
            let view = try #require(window.contentView?.subviews.first)
            if pass == 0 { firstWindow = window; firstRoot = view }
            #expect(window === firstWindow && view === firstRoot)
            let laidOut = ProcessInfo.processInfo.systemUptime
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            samples.append(["stage": "settings", "pass": pass, "layoutMS": (laidOut - start) * 1000,
                "totalMS": (ProcessInfo.processInfo.systemUptime - start) * 1000])
            #expect(!window.isVisible && !window.isKeyWindow)
            if pass == 0 { try save(bitmap, name: "settings.png") }
            await Task.yield()
        }
        let root = try #require(firstRoot)
        let field = try #require(textFields(in: root).first { $0.isEditable })
        field.stringValue = "12345.67"
        field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        let changed = controller.prepareSettingsWindow(page: .linking)
        #expect(changed === firstWindow)
        await Task.yield()
        controller.prepareSettingsWindow().contentView?.layoutSubtreeIfNeeded()
        #expect(textFields(in: root).contains { $0.stringValue == "12345.67" })
        model.access.lockAllData()
        await Task.yield()
        controller.prepareSettingsWindow().contentView?.layoutSubtreeIfNeeded()
        #expect(textFields(in: root).filter { $0.isEditable }.isEmpty)
        model.access.unlockAllData(); model.access.unlockSettings()
        await controller.preparePanelWhenIdle().value
        #expect(textFields(in: root).contains { $0.stringValue == "12345.67" })
        firstWindow?.close()
        #expect(controller.prepareSettingsWindow() === firstWindow)
        #expect(firstWindow?.isVisible == false)
        let reopenedRoot = try #require(firstWindow?.contentView?.subviews.first)
        #expect(reopenedRoot !== root)
        #expect(textFields(in: reopenedRoot).contains { $0.isEditable })
        #expect(!textFields(in: reopenedRoot).contains { $0.stringValue == "12345.67" })
        let startupStart = ProcessInfo.processInfo.systemUptime
        let idleController = StatusBarController(model: model, statusItem: nil)
        await idleController.preparePanelWhenIdle().value
        samples.append(["stage": "idlePreparation", "totalMS": (ProcessInfo.processInfo.systemUptime - startupStart) * 1000])
        let preparedStart = ProcessInfo.processInfo.systemUptime
        let prepared = idleController.prepareSettingsWindow()
        samples.append(["stage": "firstSettingsAfterIdle", "layoutMS": (ProcessInfo.processInfo.systemUptime - preparedStart) * 1000])
        #expect(!prepared.isVisible && !prepared.isKeyWindow)
        #expect(prepared.initialFirstResponder is PreferencesWindowContainer)
        #expect(prepared.firstResponder === prepared.initialFirstResponder)
        prepared.close()
        for style in [BrewVisualStyle.gothic, .western, .ink] {
            model.appearance.selectStyle(style)
            await Task.yield()
            let panel = try #require(controller.preparePopoverContent())
            let height = panel.bounds.height
            await Task.yield()
            #expect(panel.bounds.width == 430 && height == model.preferredPanelHeight)
            #expect(panel.window?.isVisible != true)
        }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkLaunchPresentation")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["scope": "后台原生布局和绘制，不包含点击与系统弹出动画",
            "initialPanelHeight": initialHeight, "settledPanelHeight": model.preferredPanelHeight, "samples": samples], options: [.prettyPrinted, .sortedKeys])
            .write(to: output.appendingPathComponent("view-preparation.json"))
        print("窗口准备测量：", samples)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.presentation"))
    func leaveSegmentSavesReportTheirWorkWithoutOpeningWindows() throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        UserDataStore.shared.removeObject(forKey: LeaveLedger.storageKey)
        UserDataStore.shared.removeObject(forKey: LeaveRequests.storageKey)
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
        }
        var draft = LeaveRequestDraft(); draft.beginSelection()
        draft.base.start = try #require(model.workCalendar.date(from: DateComponents(year: 2027, month: 3, day: 1)))
        draft.base.end = try #require(model.workCalendar.date(from: DateComponents(year: 2027, month: 3, day: 26)))
        var publications = 0
        let subscription = model.$breakdown.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }
        var start = ProcessInfo.processInfo.systemUptime
        try model.saveLeaveRequest(&draft, addSegment: true)
        let first = (ProcessInfo.processInfo.systemUptime - start) * 1000
        publications = 0
        let unchangedData = UserDataStore.shared.dictionaryRepresentation()
        start = ProcessInfo.processInfo.systemUptime
        for _ in 0 ..< 5 { try model.saveLeaveRequest(&draft) }
        let unchanged = (ProcessInfo.processInfo.systemUptime - start) * 1000 / 5
        print("休假编辑测量：首次添加 \(first) ms；未修改再次保存 \(unchanged) ms；重复薪资发布 \(publications) 次")
        #expect(publications == 0)
        #expect(NSDictionary(dictionary: unchangedData).isEqual(to: UserDataStore.shared.dictionaryRepresentation()))
        #expect(model.leaveRequests.count == 1 && model.leaveRequests[0].segments.isEmpty)
        draft.base.end = try #require(model.workCalendar.date(byAdding: .day, value: 2, to: draft.base.end))
        try model.saveLeaveRequest(&draft)
        #expect(publications == 0)
        #expect(model.leaveRequests[0].base.end == draft.base.end)
        draft.selection.pay = .unpaid
        try model.saveLeaveRequest(&draft)
        #expect(publications == 1)
        #expect(model.leaveDays["2027-03-01"]?.unpaidFraction == 1)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.presentation"))
    func leaveSegmentsKeepScrollPositionWithoutReplacingTheEditor() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        UserDataStore.shared.removeObject(forKey: LeaveLedger.storageKey)
        UserDataStore.shared.removeObject(forKey: LeaveRequests.storageKey)
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        let probe = LeaveSegmentLayoutProbe()
        probe.draft.beginSelection()
        probe.draft.base.start = try #require(model.workCalendar.date(from: DateComponents(year: 2027, month: 5, day: 3)))
        probe.draft.base.end = try #require(model.workCalendar.date(from: DateComponents(year: 2027, month: 6, day: 18)))
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            LocalizationManager.shared.setLanguage(language)
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
        }
        LocalizationManager.shared.setLanguage(.chinese)
        model.appearance.selectStyle(.ink)
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        let page = LeaveSegmentLayoutSurface(model: model, probe: probe)
        let host = NSHostingView(rootView: page)
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 790, height: 720),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 790, height: 720)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        func scrollView(_ view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { scrollView($0) }.first
        }
        let scroll = try #require(scrollView(host))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 300))
        scroll.reflectScrolledClipView(scroll.contentView)
        try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkLeaveSegmentReview")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        @discardableResult func capture(_ name: String) throws -> Double {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let drawn = ProcessInfo.processInfo.systemUptime
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: output.appendingPathComponent(name))
            return drawn
        }
        try capture("before.png")
        try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
        print("休假原生框架初始：host=\(host.frame) window=\(window.frame) scroll=\(scroll.frame) clip=\(scroll.contentView.frame) inset=\(scroll.contentInsets) document=\(scroll.documentView!.frame)")
        let before = try #require(probe.frames["leave-inputs"])
        let calendarBefore = try #require(probe.frames["leave-calendar"])
        let offset = scroll.contentView.bounds.origin
        let start = ProcessInfo.processInfo.systemUptime
        try model.saveLeaveRequest(&probe.draft, addSegment: true)
        try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
        let firstMS = (try capture("first-segment.png") - start) * 1000
        let after = try #require(probe.frames["leave-inputs"])
        let calendarAfter = try #require(probe.frames["leave-calendar"])
        print("休假原生框架追加：host=\(host.frame) window=\(window.frame) scroll=\(scroll.frame) clip=\(scroll.contentView.frame) inset=\(scroll.contentInsets) document=\(scroll.documentView!.frame)")
        print("休假布局坐标：输入区 \(before) → \(after)，日历 \(calendarBefore) → \(calendarAfter)，滚动 \(offset) → \(scroll.contentView.bounds.origin)")
        let lineHeight = NSFont.preferredFont(forTextStyle: .body).boundingRectForFont.height
        #expect(abs(before.minY - after.minY) < lineHeight)
        #expect(abs(calendarBefore.height - calendarAfter.height) < 1)
        #expect(abs(scroll.contentView.bounds.origin.y - offset.y) < 1)
        probe.draft.selection.pay = .unpaid
        try model.saveLeaveRequest(&probe.draft, addSegment: true)
        try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
        let second = try #require(probe.frames["leave-inputs"])
        #expect(abs(before.minY - second.minY) < lineHeight)
        let editStart = ProcessInfo.processInfo.systemUptime
        try model.saveLeaveRequest(&probe.draft)
        probe.draft.selectedSegmentID = probe.draft.changes[0].id
        try await Task.sleep(for: .milliseconds(60)); host.layoutSubtreeIfNeeded()
        let editMS = (try capture("editing.png") - editStart) * 1000
        #expect(abs(before.minY - (probe.frames["leave-inputs"]?.minY ?? .infinity)) < lineHeight)
        #expect(!window.isVisible && !window.isKeyWindow)
        print("休假原生离屏测量：首次添加到布局绘制 \(firstMS) ms；编辑到布局绘制 \(editMS) ms；输入区位移 \(after.minY - before.minY) pt；日历高度变化 \(calendarAfter.height - calendarBefore.height) pt；截图：\(output.path)")
    }

    private func save(_ bitmap: NSBitmapImageRep, name: String) throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkLaunchPresentation")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: output.appendingPathComponent(name))
        print("后台界面截图：", output.appendingPathComponent(name).path)
    }

    private func textFields(in view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap { textFields(in: $0) }
    }
}

@MainActor private final class LeaveSegmentLayoutProbe: ObservableObject {
    @Published var draft = LeaveRequestDraft()
    var frames: [String: CGRect] = [:]
}

private struct LeaveSegmentLayoutSurface: View {
    @ObservedObject var model: DayPerkModel
    @ObservedObject var probe: LeaveSegmentLayoutProbe
    var body: some View {
        Form {
            Section {
                HolidayCalendarView(overrides: .constant(model.configuration.dateOverrides),
                    selectedDate: $probe.draft.selection.start, workCalendar: model.workCalendar,
                    selectionEnd: $probe.draft.selection.end, confirmedRange: probe.draft.confirmedBase.map { $0.start ... $0.end },
                    selectionBounds: probe.draft.selectionBounds, selectionID: probe.draft.selectedSegmentID)
                    .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["leave-calendar"] = anchor }
            }
            LeaveEditorSections(model: model, draft: $probe.draft)
            Section { Color.clear.frame(height: 500) }
        }.formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
            .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                GeometryReader { geometry in
                    let _ = { probe.frames = anchors.mapValues { geometry[$0] } }()
                    Color.clear.allowsHitTesting(false)
                }
            }
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
            .fontDesign(BrewVisualStyle.ink.skin.fontDesign).environment(\.locale, LocalizationManager.shared.currentLocale)
            .background { BrewBackground(appearance: model.appearance) }
    }
}
