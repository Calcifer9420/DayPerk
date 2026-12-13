import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct ConfirmDeleteButtonTests {
    @MainActor @Test func destructiveIconStaysRedInsideAProminentButton() throws {
        let content = ConfirmDeleteButton("Remove fixture") {} label: {
            Image(systemName: "trash").font(.system(size: 24)).frame(width: 40, height: 40)
        }.buttonStyle(.borderedProminent).tint(.blue).padding(20).background(.white)
        let renderer = ImageRenderer(content: content)
        let image = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var redPixels = 0
        for y in 0 ..< image.pixelsHigh {
            for x in 0 ..< image.pixelsWide {
                if let color = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   color.redComponent > 0.65, color.greenComponent < 0.45, color.blueComponent < 0.45 {
                    redPixels += 1
                }
            }
        }
        #expect(redPixels > 20)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func deletingRequiresConfirmationAndCancelPreservesTheItem() async throws {
        var deletions = 0
        let policy = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        defer { NSApp.setActivationPolicy(policy) }
        let title = "Remove fixture"
        let view = NSHostingView(rootView: ConfirmDeleteButton(title, message: "Isolated test item") { deletions += 1 } label: {
            Image(systemName: "trash").font(.system(size: 22)).frame(width: 36, height: 36)
        }.accessibilityIdentifier("confirm-delete-fixture").padding(20).frame(width: 220, height: 100))
        view.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 220, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.center(); window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        defer {
            if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
            window.orderOut(nil); window.contentView = nil; window.close()
        }
        try await Task.sleep(for: .milliseconds(420))
        try await click(window)
        await waitForSheet(in: window, presented: true)
        #expect(deletions == 0)
        let cancelledSheet = try #require(window.attachedSheet)
        let cancel = try #require(buttons(cancelledSheet.contentView).first { $0.title == L10n.text("ui.cancel.2cd0f3be") })
        cancel.performClick(nil)
        await waitForSheet(in: window, presented: false)
        #expect(deletions == 0 && window.attachedSheet == nil)
        try await click(window)
        await waitForSheet(in: window, presented: true)
        #expect(deletions == 0)
        let confirmedSheet = try #require(window.attachedSheet)
        let confirm = try #require(buttons(confirmedSheet.contentView).first { $0.title == title })
        confirm.performClick(nil)
        await waitForSheet(in: window, presented: false)
        #expect(deletions == 1 && window.attachedSheet == nil)
    }

    @MainActor private func click(_ window: NSWindow) async throws {
        if let button = buttons(window.contentView).first { button.performClick(nil); return }
        let bounds = try #require(window.contentView?.bounds)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: NSPoint(x: bounds.midX, y: bounds.midY), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            window.sendEvent(event)
            if type == .leftMouseDown { try await Task.sleep(for: .milliseconds(60)) }
        }
    }

    @MainActor private func waitForSheet(in window: NSWindow, presented: Bool) async {
        for _ in 0 ..< 30 {
            if (window.attachedSheet != nil) == presented { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    @MainActor private func buttons(_ view: NSView?) -> [NSButton] {
        guard let view else { return [] }
        return ((view as? NSButton).map { [$0] } ?? []) + view.subviews.flatMap { buttons($0) }
    }
}
