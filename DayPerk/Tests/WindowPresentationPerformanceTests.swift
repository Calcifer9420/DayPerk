import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct WindowPresentationPerformanceTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.presentation"))
    func reportsColdAndRepeatedNativeWindowPreparationWithoutShowingWindows() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
        }
        var samples: [[String: Any]] = []
        let initialHeight = model.preferredPanelHeight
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
        for theme in [BrewTheme.cyan, .amber, .indigo] {
            model.appearance.select(theme)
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
