import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

@MainActor @Suite(.serialized)
struct RewardGoalDeletionRecordingTests {
    private static let enabled = Bundle.main.bundleIdentifier == "app.dayperk.tests.goalfx"
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGoalDeletion")

    @Test(.enabled(if: enabled), arguments: [BrewVisualStyle.cyberpunk, .ink, .gothic])
    func previewEntryOpensWithTheMouseAndReopeningRestoresTheSamples(style: BrewVisualStyle) async throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        let host = NSHostingView(rootView: BrewStylePreviewButton(style: style).padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        host.sizingOptions = []
        let window = window(host, size: CGSize(width: 960, height: 800), style: [.titled])
        defer {
            LocalizationManager.shared.setLanguage(language)
            if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
            window.orderOut(nil); window.contentView = nil; window.close()
        }
        try await pause(0.4, host)
        for _ in 0 ..< 2 {
            let preview = try await open(from: window)
            let previewHost = try #require(preview.contentView)
            try await click(text: L10n.text(PreferencePage.goals.rawValue), in: preview, region: { $0.minX < 0.3 })
            try await pause(0.6, previewHost)
            #expect(try trashCenters(in: previewHost).count == 3)
            window.endSheet(preview); preview.orderOut(nil)
            try await pause(0.4, host)
        }
        #expect(!window.isKeyWindow && !NSApp.isActive)
    }

    @Test(.enabled(if: enabled), arguments: [BrewVisualStyle.cyberpunk, .ink, .gothic])
    func mouseConfirmsEachDeletionAndRecordsEveryFrame(style: BrewVisualStyle) async throws {
        let stored = UserDataStore.shared.object(forKey: RewardGoalsController.storageKey) as? Data
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        let session = BrewRewardGoalPreviewSession()
        let host = NSHostingView(rootView: BrewStylePreviewView(style: style, page: .goals, rewardPreview: session)
            .environment(\.rewardGoalReducedMotionOverride, false))
        let window = window(host, size: CGSize(width: 900, height: 740), style: .borderless)
        defer {
            RewardGoalDeletionEffect.clock = Date.init
            LocalizationManager.shared.setLanguage(language)
            if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
            window.orderOut(nil); window.contentView = nil; window.close()
        }
        let folder = directory.appendingPathComponent(style.rawValue)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await pause(0.8, host)

        var clockTime = Date(timeIntervalSinceReferenceDate: 1_000_000)
        RewardGoalDeletionEffect.clock = { clockTime }
        for round in 0 ..< 3 {
            let trashes = try trashCenters(in: host)
            let trash = try #require(round == 0 ? trashes.dropFirst().first : round == 1 ? trashes.last : trashes.first)
            try await click(at: trash, in: window)
            if (try? await sheet(of: window)) == nil { try await click(at: trash, in: window) }
            let dialog = try await sheet(of: window)
            dialog.alphaValue = 0
            dialog.ignoresMouseEvents = true
            var settled = dialog.frame
            for _ in 0 ..< 20 {
                try await pause(0.15, try #require(dialog.contentView))
                if dialog.frame == settled { break }
                settled = dialog.frame
            }
            try await pause(0.3, try #require(dialog.contentView))
            try capture(try #require(dialog.contentView), to: folder.appendingPathComponent("dialog-\(round).png"))
            let dialogHost = try #require(dialog.contentView)
            try await click(at: try #require(confirmCenter(in: dialogHost)), in: dialog)
            let total = Int((RewardGoalDeletionEffect.sheetDelay + duration(style) + 0.35) * 60)
            for frame in 0 ..< total {
                clockTime += 1.0 / 60
                try await pause(0.03, host)
                try capture(host, to: folder.appendingPathComponent(String(format: "r%d-%03d.png", round, frame)))
            }
            #expect(window.attachedSheet == nil)
            #expect(session.controller.goals.filter { $0.state == .active }.count == 2 - round)
        }
        #expect(try trashCenters(in: host).isEmpty)
        try await pause(0.6, host)
        try capture(host, to: folder.appendingPathComponent("empty.png"))
        #expect(try recognizedText(in: host).contains(L10n.text("goals.empty.title")))
        #expect(UserDataStore.shared.object(forKey: RewardGoalsController.storageKey) as? Data == stored)
        #expect(BrewRewardGoalPreviewSession().controller.goals.filter { $0.state == .active }.count == 3)
        #expect(!window.isKeyWindow && !NSApp.isActive)
        print("奖励目标删除帧：" + folder.path)
    }

    private func window(_ host: NSView, size: CGSize, style: NSWindow.StyleMask) -> NSWindow {
        let window = RecordingWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: style, backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        window.orderFront(nil)
        return window
    }

    private func open(from window: NSWindow) async throws -> NSWindow {
        try await click(at: CGPoint(x: 38, y: 38), in: window)
        let preview = try await sheet(of: window)
        preview.alphaValue = 0
        preview.ignoresMouseEvents = true
        try await pause(0.5, try #require(preview.contentView))
        return preview
    }

    private func duration(_ style: BrewVisualStyle) -> Double { style.skin.goalDeletionEffect?.duration ?? 0 }

    private func sheet(of window: NSWindow) async throws -> NSWindow {
        for _ in 0 ..< 40 {
            if let sheet = window.attachedSheet { return sheet }
            try await Task.sleep(for: .milliseconds(50))
        }
        if let root = window.contentView { try? capture(root, to: directory.appendingPathComponent("missing-sheet.png")) }
        throw RecordingError.missing("sheet \(window.frame.size)")
    }

    private func pause(_ seconds: Double, _ view: NSView) async throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            await Task.yield()
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.008))
        }
    }

    private func click(text: String, in window: NSWindow, region: (CGRect) -> Bool) async throws {
        let root = try #require(window.contentView)
        let image = try #require(root.bitmapImageRepForCachingDisplay(in: root.bounds))
        root.cacheDisplay(in: root.bounds, to: image)
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(cgImage: try #require(image.cgImage)).perform([request])
        let found = (request.results ?? []).filter { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces) == text && region($0.boundingBox) }
        let box = try #require(found.last?.boundingBox, "\(text) 不在 \((request.results ?? []).compactMap { $0.topCandidates(1).first?.string })")
        let point = CGPoint(x: box.midX * root.bounds.width, y: (1 - box.midY) * root.bounds.height)
        try await click(at: point, in: window)
    }

    private func recognizedText(in view: NSView) throws -> [String] {
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        try VNImageRequestHandler(cgImage: try #require(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    private func click(at point: CGPoint, in window: NSWindow) async throws {
        let root = try #require(window.contentView)
        let local = CGPoint(x: point.x, y: root.isFlipped ? point.y : root.bounds.height - point.y)
        let location = root.convert(local, to: nil)
        if window.canBecomeKey && !window.isKeyWindow, let target = root.hitTest(root.superview?.convert(location, from: nil) ?? location) {
            acceptFirstMouse(type(of: target))
        }
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
            try await pause(0.05, root)
        }
    }

    private func confirmCenter(in view: NSView) throws -> CGPoint? {
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        var xs: [Int] = [], ys: [Int] = []
        for y in Int(Double(bitmap.pixelsHigh) * 0.6) ..< bitmap.pixelsHigh {
            for x in Int(Double(bitmap.pixelsWide) * 0.82) ..< bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if color.redComponent > 0.45 && color.redComponent > 1.6 * max(color.greenComponent, color.blueComponent) { xs.append(x); ys.append(y) }
            }
        }
        guard xs.count > 20 else { return nil }
        let scale = view.bounds.width / CGFloat(bitmap.pixelsWide)
        return CGPoint(x: CGFloat(xs.reduce(0, +)) / CGFloat(xs.count) * scale, y: CGFloat(ys.reduce(0, +)) / CGFloat(ys.count) * scale)
    }

    private func acceptFirstMouse(_ type: AnyClass) {
        let selector = #selector(NSView.acceptsFirstMouse(for:))
        let block: @convention(block) (NSView, NSEvent?) -> Bool = { _, _ in true }
        let implementation = imp_implementationWithBlock(block)
        if !class_addMethod(type, selector, implementation, "c@:@"), let method = class_getInstanceMethod(type, selector) {
            method_setImplementation(method, implementation)
        }
    }

    private func trashCenters(in host: NSView) throws -> [CGPoint] {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let scaleX = host.bounds.width / CGFloat(bitmap.pixelsWide)
        let scaleY = host.bounds.height / CGFloat(bitmap.pixelsHigh)
        var groups: [CGRect] = []
        for y in 0 ..< bitmap.pixelsHigh {
            let red = (Int(Double(bitmap.pixelsWide) * 0.55) ..< Int(Double(bitmap.pixelsWide) * 0.9)).filter { x in
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                return color.redComponent > 0.45 && color.redComponent > 1.6 * max(color.greenComponent, color.blueComponent)
            }
            guard let minX = red.first, let maxX = red.last else { continue }
            let row = CGRect(x: minX, y: y, width: maxX - minX + 1, height: 1)
            if let last = groups.last, row.minY <= last.maxY + 2 { groups[groups.count - 1] = last.union(row) }
            else { groups.append(row) }
        }
        return groups.filter { $0.width * scaleX >= 9 && $0.width * scaleX < 40 && $0.height * scaleY >= 10 }.map {
            CGPoint(x: $0.midX * scaleX, y: $0.midY * scaleY)
        }
    }

    private func capture(_ view: NSView, to file: URL) throws {
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        try #require(image.representation(using: .png, properties: [:])).write(to: file)
    }

    private enum RecordingError: Error { case missing(String) }
}

private final class RecordingWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
