import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.shortcut-layout"))
struct ShortcutCardNativeLayoutTests {
    @Test func regularCardsKeepTheirPickersOnOneLineAndDragTogether() async throws {
        let language = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        language.setLanguage(.chinese)
        defer { language.setLanguage(previous); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let controller = GlobalShortcutController(defaults: defaults)
        let statuses = WorkStatusController(defaults: defaults)
        var draft = [GlobalShortcutBinding.defaultStatusItemLock]
        let view = GlobalShortcutSettingsView(controller: controller, workStatus: statuses, draft: Binding(get: { draft }, set: { draft = $0 }))
            .buttonStyle(BrewButtonStyle()).environment(\.brewVisualStyleOverride, .ink)
            .environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette()).environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 760, height: 900), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        try await settle(host)
        let pickers = menus(in: host)
        #expect(pickers.count == 6)
        let actions = pickers.suffix(5)
        let frames = actions.map { host.convert($0.bounds, from: $0) }
        #expect((frames.map(\.midY).max() ?? 0) - (frames.map(\.midY).min() ?? 0) < 2)
        let trigger = try #require(pickers.first)
        let beforeFrame = host.convert(trigger.bounds, from: trigger)
        let before = try capture(host, name: "before")
        window.orderFront(nil)
        let point = CGPoint(x: host.bounds.width - 162, y: beforeFrame.midY - 41)
        let local = CGPoint(x: point.x, y: host.isFlipped ? point.y : host.bounds.height - point.y)
        let start = host.convert(local, to: nil)
        func event(_ type: NSEvent.EventType, y: CGFloat) throws {
            window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: start.x, y: y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
        }
        try event(.leftMouseDown, y: start.y)
        try await Task.sleep(for: .milliseconds(20))
        try event(.leftMouseDragged, y: start.y - 40)
        try await Task.sleep(for: .milliseconds(20))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let afterFrame = host.convert(trigger.bounds, from: trigger)
        let after = try capture(host, name: "during")
        try event(.leftMouseUp, y: start.y - 40)
        #expect(abs(afterFrame.midY - beforeFrame.midY - 40) < 1)
        let scale = Double(before.pixelsWide) / host.bounds.width
        var error = 0.0
        for y in 0 ..< 20 { for x in 0 ..< 20 {
            let column = Int((host.bounds.width - 168 + Double(x)) * scale)
            let row = Int((beforeFrame.midY - 10 + Double(y)) * scale)
            let a = try #require(before.colorAt(x: column, y: row)?.usingColorSpace(.sRGB))
            let b = try #require(after.colorAt(x: column, y: row + Int(40 * scale))?.usingColorSpace(.sRGB))
            error += abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent)
        } }
        #expect(error / 1200 < 0.02)
        let initialTrash = try trashRow(before)
        let inkRect = CGRect(x: (host.bounds.width - 168) * scale, y: (beforeFrame.midY - 10) * scale, width: 20 * scale, height: 20 * scale)
        let initialInk = try inkRow(before, in: inkRect)
        for index in 0 ..< 3 {
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            let bitmap = try capture(host, name: "release-" + String(index))
            let displacement = Int((try trashRow(bitmap) - initialTrash).rounded())
            let ink = try inkRow(bitmap, in: inkRect.offsetBy(dx: 0, dy: CGFloat(displacement)))
            let mismatch = abs(ink - initialInk - Double(displacement)) / scale
            print("卡片回位帧", index, "偏移", displacement, "勾选框位置误差", mismatch)
            #expect(mismatch < 2)
        }
        window.orderOut(nil)
        #expect(draft == [.defaultStatusItemLock] && !window.isKeyWindow)
    }

    private func capture(_ host: NSView, name: String) throws -> NSBitmapImageRep {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkShortcutMotionReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
        return bitmap
    }

    private func menus(in view: NSView) -> [NSPopUpButton] {
        ((view as? NSPopUpButton).map { [$0] } ?? []) + view.subviews.flatMap { menus(in: $0) }
    }

    private func trashRow(_ bitmap: NSBitmapImageRep) throws -> Double {
        var total = 0.0, count = 0.0
        for y in 0 ..< min(600, bitmap.pixelsHigh) {
            for x in Int(Double(bitmap.pixelsWide) * 0.88) ..< bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.redComponent > 0.7, color.greenComponent < 0.4, color.blueComponent < 0.4 else { continue }
                total += Double(y); count += 1
            }
        }
        try #require(count > 0)
        return total / count
    }

    private func inkRow(_ bitmap: NSBitmapImageRep, in rect: CGRect) throws -> Double {
        var total = 0.0, count = 0.0
        for y in Int(rect.minY) ..< Int(rect.maxY) {
            for x in Int(rect.minX) ..< Int(rect.maxX) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      max(color.redComponent, color.greenComponent, color.blueComponent) < 0.3 else { continue }
                total += Double(y); count += 1
            }
        }
        try #require(count > 20)
        return total / count
    }

    private func settle(_ host: NSView) async throws {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(120))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
    }
}
