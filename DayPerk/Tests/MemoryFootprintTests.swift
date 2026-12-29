import AppKit
import Darwin
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct MemoryFootprintTests {
    static let enabled = Bundle.main.bundleIdentifier == "app.dayperk.tests.memory"

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(300))
    }

    private func draw(_ view: NSView) {
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
    }

    @Test(.enabled(if: enabled)) func hiddenWindowsAndSkinSwitchesReturnMemory() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        let original = model.appearance.style
        defer {
            model.appearance.selectStyle(original)
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
        }
        let controller = StatusBarController(model: model, statusItem: nil)
        await settle()
        let baseline = Self.footprintMB()
        var settingsPeak = baseline
        for page in PreferencePage.allCases {
            let window = controller.prepareSettingsWindow(page: page)
            if let view = window.contentView { draw(view) }
            await settle()
            settingsPeak = max(settingsPeak, Self.footprintMB())
        }
        weak var root = controller.prepareSettingsWindow().contentView?.subviews.first
        #expect(root != nil)
        controller.releaseHiddenWindows()
        await settle()
        #expect(root == nil, "设置页视图在释放后仍被持有")
        malloc_zone_pressure_relief(nil, 0)
        await settle()
        let afterRelease = Self.footprintMB()
        var rounds: [Double] = []
        for _ in 0..<3 {
            for style in BrewVisualStyle.registered {
                await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(style) }.value
                model.appearance.selectStyle(style)
                if let view = controller.preparePopoverContent() { draw(view) }
                await settle()
            }
            rounds.append(Self.footprintMB())
        }
        malloc_zone_pressure_relief(nil, 0)
        await settle()
        let relieved = Self.footprintMB()
        BrewArtworkCache.clearDecodedImages()
        malloc_zone_pressure_relief(nil, 0)
        await settle()
        let cleared = Self.footprintMB()
        print(String(format: "内存拆分 MB：整理分配器后 %.1f，清空解码原画后 %.1f", relieved, cleared))
        let cache = PreferencesPageCache()
        for page in PreferencePage.allCases { _ = cache.host(for: page, content: AnyView(EmptyView()), environment: EnvironmentValues()) }
        #expect(cache.cachedPages.count <= PreferencesPageCache.retainedPages)
        let report = String(format: "内存采样 MB：基线 %.1f，设置页峰值 %.1f，释放隐藏窗口后 %.1f，三轮切换皮肤后 %@",
                            baseline, settingsPeak, afterRelease, rounds.map { String(format: "%.1f", $0) }.joined(separator: " / "))
        print(report)
        #expect(afterRelease < settingsPeak)
        #expect(rounds[2] - rounds[1] < 24, Comment(rawValue: report))
    }
}
