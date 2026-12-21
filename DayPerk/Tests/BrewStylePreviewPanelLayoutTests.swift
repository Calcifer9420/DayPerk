import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct BrewStylePreviewPanelLayoutTests {
    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativePanelFitsTheViewportOnFirstLayoutAndEveryGothicTransition() async throws {
        let language = LocalizationManager.shared
        let oldLanguage = language.currentLanguage
        let storedLanguage = UserDataStore.shared.object(forKey: "appLanguage")
        defer { language.setLanguage(oldLanguage); UserDataStore.shared.set(storedLanguage, forKey: "appLanguage") }
        language.setLanguage(.chinese)
        let styles: [BrewVisualStyle] = [.gothic, .ink, .gothic, .postImpressionism, .gothic, .ukiyoe, .gothic]
        for style in Set(styles) {
            await Task.detached { BrewStyleArtworkPreparation.prepare(style) }.value
        }
        let panel = BrewStylePreviewPanelContainer(panel: BrewStylePreviewPanel(style: .gothic, session: .constant(.init())))
        panel.frame = CGRect(x: 0, y: 0, width: 852, height: 553)
        let window = NSWindow(contentRect: panel.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.contentView = panel
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewPanelLayoutReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var rows: [[String: Any]] = []
        for (index, style) in styles.enumerated() {
            panel.update(BrewStylePreviewPanel(style: style, session: .constant(.init())))
            let firstFrame = panel.panelFrame
            let firstSize = panel.naturalSize
            #expect(firstFrame.minY == 0)
            #expect(firstFrame.maxY <= panel.bounds.height + 0.1)
            #expect(firstFrame.minX >= 0 && firstFrame.maxX <= panel.bounds.width + 0.1)
            #expect(panel.naturalSize.width == 430 && panel.naturalSize.height > 400)
            #expect(panel.panelScale > 0 && panel.panelScale <= 1)
            try await Task.sleep(for: .milliseconds(100))
            panel.layoutSubtreeIfNeeded()
            #expect(panel.panelFrame == firstFrame && panel.naturalSize == firstSize, Comment(rawValue: style.rawValue))
            let bitmap = try #require(panel.bitmapImageRepForCachingDisplay(in: panel.bounds))
            panel.cacheDisplay(in: panel.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent("transition-\(index)-\(style.rawValue).png"))
            rows.append(["style": style.rawValue, "viewport": [panel.bounds.width, panel.bounds.height],
                "natural": [panel.naturalSize.width, panel.naturalSize.height], "scale": panel.panelScale,
                "frame": [panel.panelFrame.minX, panel.panelFrame.minY, panel.panelFrame.width, panel.panelFrame.height],
                "firstNatural": [firstSize.width, firstSize.height],
                "firstFrame": [firstFrame.minX, firstFrame.minY, firstFrame.width, firstFrame.height]])
        }
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("native-panel-geometry.json"))
        print("浮窗双向切换原生几何：" + directory.path)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func completePreviewKeepsItsSizeAndShowsTheWholePanel() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewPanelLayoutReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in [BrewVisualStyle.gothic, .ink, .postImpressionism, .ukiyoe] {
            let host = NSHostingView(rootView: BrewStylePreviewView(style: style, surface: .panel))
            let size = CGSize(width: 900, height: 740)
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            window.contentView = host
            host.frame = CGRect(origin: .zero, size: size)
            window.orderFront(nil)
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(180))
            host.layoutSubtreeIfNeeded()
            let container = try #require(descendants(host).compactMap { $0 as? BrewStylePreviewPanelContainer }.first)
            #expect(host.frame.size == size && host.bounds.size == size)
            #expect(container.panelFrame.minY == 0)
            #expect(container.panelFrame.maxY <= container.bounds.height + 0.1)
            let panelFrame = container.convert(container.panelFrame, to: host)
            #expect(panelFrame.minY >= 0 && panelFrame.maxY <= size.height)
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent("whole-preview-\(style.rawValue).png"))
        }
    }

    @MainActor private func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(descendants)
    }

}
