import AppKit
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct PopoverPositionTests {
    @Test func placeholderStatusFramesCannotAnchorAVisiblePanel() {
        let screen = NSRect(x: 0, y: 0, width: 1728, height: 1117)
        #expect(!StatusItemPopoverLayout.canAnchor(NSRect(x: 0, y: -33, width: 80, height: 24), screens: [screen]))
        #expect(!StatusItemPopoverLayout.canAnchor(.zero, screens: [screen]))
        #expect(!StatusItemPopoverLayout.canAnchor(NSRect(x: 2000, y: 0, width: 80, height: 24), screens: [screen]))
        #expect(StatusItemPopoverLayout.canAnchor(NSRect(x: 1000, y: 1093, width: 80, height: 24), screens: [screen]))
        #expect(StatusItemPopoverLayout.canAnchor(NSRect(x: -1000, y: 1093, width: 80, height: 24), screens: [NSRect(x: -1728, y: 0, width: 1728, height: 1117)]))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func coldStatusItemPresentationWaitsForItsRealPositionAndCanBeCancelled() async throws {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let popover = NSPopover()
        let layout = StatusItemPopoverLayout()
        defer { popover.close(); layout.close(); NSStatusBar.system.removeStatusItem(item) }
        let button = try #require(item.button)
        button.title = "ANCHOR"
        let content = NSViewController()
        content.view = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 150))
        popover.contentViewController = content
        popover.contentSize = NSSize(width: 240, height: 150)
        popover.behavior = .applicationDefined
        popover.animates = false
        var completions = 0
        layout.show(popover, from: button) { completions += 1 }
        let panel = try await positionedWindow { content.view.window }
        #expect(popover.isShown && panel.isVisible && !layout.isPending)
        #expect(completions == 1 && item.length == NSStatusItem.variableLength)
        popover.close(); layout.close()
        layout.show(popover, from: button)
        popover.close(); layout.close()
        await settle()
        #expect(!layout.isPending && !popover.isShown)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func aShownNativePopoverStaysPutWhileItsStatusNumberHidesAndReturns() async throws {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let popover = NSPopover()
        let layout = StatusItemPopoverLayout()
        defer { popover.close(); layout.close(); NSStatusBar.system.removeStatusItem(item) }
        let button = try #require(item.button)
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        button.image = CoffeeStatusIcon.make(active: false)
        button.imagePosition = .imageLeading
        button.attributedTitle = title("TEST")
        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 150))
        popover.contentViewController = controller
        popover.contentSize = NSSize(width: 240, height: 150)
        popover.behavior = .applicationDefined
        popover.animates = false
        _ = try await positionedWindow { button.window }
        let hiddenWidth = button.bounds.width
        layout.show(popover, from: button)
        #expect(item.length == NSStatusItem.variableLength)
        #expect(button.attributedTitle.string == " TEST")
        #expect(abs(button.bounds.width - hiddenWidth) < 1)
        _ = try await positionedWindow { button.window }
        let window = try await positionedWindow { controller.view.window }
        #expect(popover.isShown && window.isVisible)
        let origin = window.frame.origin
        var frames = [window.frame]
        var buttonWidths = [button.bounds.width]
        for text in ["TEST · 215", "TEST", "TEST · 215", "TEST · 1215", "TEST"] {
            button.attributedTitle = title(text)
            await settle()
            _ = try await positionedWindow { button.window }
            #expect(item.length == NSStatusItem.variableLength)
            #expect(button.attributedTitle.string == " " + text)
            if text == "TEST" { #expect(abs(button.bounds.width - hiddenWidth) < 1) }
            else { #expect(button.bounds.width > hiddenWidth + 15) }
            buttonWidths.append(button.bounds.width)
            #expect(window.frame.origin == origin)
            frames.append(window.frame)
        }
        let beforeResize = window.frame
        popover.contentSize = NSSize(width: 240, height: 300)
        _ = try await positionedWindow { controller.view.window }
        #expect(window.frame.height > beforeResize.height + 100)
        #expect(abs(window.frame.maxY - beforeResize.maxY) < 1)
        let screen = try #require(button.window?.screen)
        #expect(screen.frame.insetBy(dx: -1, dy: -1).contains(window.frame))
        frames.append(window.frame)
        popover.close()
        await settle()
        layout.close()
        _ = try await positionedWindow { button.window }
        #expect(!popover.isShown && item.length == NSStatusItem.variableLength)
        #expect(abs(button.bounds.width - hiddenWidth) < 1)
        button.attributedTitle = title("TEST · 123456")
        _ = try await positionedWindow { button.window }
        layout.show(popover, from: button)
        _ = try await positionedWindow { button.window }
        let reopened = try await positionedWindow { controller.view.window }
        #expect(popover.isShown && item.length == NSStatusItem.variableLength)
        #expect(button.bounds.width > hiddenWidth + 20)
        #expect(screen.frame.insetBy(dx: -1, dy: -1).contains(reopened.frame))
        frames.append(reopened.frame)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPopoverPositionReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let values = frames.map { ["x": $0.minX, "y": $0.minY, "width": $0.width, "height": $0.height] }
        try JSONSerialization.data(withJSONObject: ["frames": values, "statusButtonWidths": buttonWidths, "statusItemLength": item.length,
            "scope": "隔离测试宿主中的真实NSStatusItem与NSPopover；不操作已安装App"], options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("native-window-frames.json"))
        print("原生浮窗定位记录：" + directory.path)
    }

    private func title(_ value: String) -> NSAttributedString {
        NSAttributedString(string: " " + value, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)])
    }

    private func settle() async {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(40))
    }

    private func positionedWindow(_ current: () -> NSWindow?) async throws -> NSWindow {
        var previousWindow: NSWindow?
        var previousFrame: NSRect?
        var stableSamples = 0
        var settled: NSWindow?
        for _ in 0 ..< 125 {
            await settle()
            guard let window = current(), window.frame.width > 0, window.frame.height > 0,
                  NSScreen.screens.contains(where: { $0.frame.contains(window.frame) }) else {
                previousWindow = nil; previousFrame = nil; stableSamples = 0
                continue
            }
            if window === previousWindow, window.frame == previousFrame {
                stableSamples += 1
            } else {
                previousWindow = window; previousFrame = window.frame; stableSamples = 1
            }
            if stableSamples >= 3 { settled = window; break }
        }
        return try #require(settled, "原生窗口尚未在真实屏幕内稳定落位，不能建立定位基准")
    }
}
