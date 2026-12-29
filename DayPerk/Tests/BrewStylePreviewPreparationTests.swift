import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewStylePreviewPreparationTests {
    @Test func adjacentWindowWrapsAndAlwaysRetainsOnlyTheCurrentAndTwoNeighbors() {
        let styles = BrewVisualStyle.presets
        for (index, style) in styles.enumerated() {
            #expect(BrewStylePreviewPreparation.neighborhood(around: style) == [style, styles[(index + 1) % styles.count], styles[(index + styles.count - 1) % styles.count]])
        }
        #expect(BrewStylePreviewPreparation.neighborhood(around: .custom) == [.custom])
    }

    @Test func adjacentPreparationRunsOffMainSharesSelectedWorkAndDropsDistantResources() async {
        let probe = PreviewArtworkLoadProbe()
        let preparation = BrewStylePreviewPreparation(load: { probe.load($0) })
        await preparation.prewarm(around: .ink)
        #expect(Set(preparation.artwork.paintings.keys) == Set(["ink", "gothic", "monet"]))
        #expect(preparation.retainedStyleCount == 3 && preparation.retainedDecodedBytes == 12)
        async let first = preparation.prepareSelection(.gothic)
        async let second = preparation.prepareSelection(.gothic)
        let (a, b) = await (first, second)
        #expect(a.paintings["gothic"] === b.paintings["gothic"])
        preparation.activate(.gothic, artwork: a)
        await preparation.prewarm(around: .gothic)
        #expect(Set(preparation.artwork.paintings.keys) == Set(["gothic", "ukiyoe", "ink"]))
        #expect(preparation.retainedStyleCount == 3 && preparation.retainedDecodedBytes == 12)
        #expect(probe.count(for: .gothic) == 1 && !probe.wasMainThread)
        preparation.cancel()
        #expect(preparation.retainedStyleCount == 0)
    }

    @Test func cancelledSelectionCannotReplaceTheLatestSelectionOrRestartOldPrefetch() async throws {
        let probe = PreviewArtworkLoadProbe(delay: 0.02)
        let preparation = BrewStylePreviewPreparation(load: { probe.load($0) })
        let previous = Task { await preparation.prepareSelection(.gothic) }
        await Task.yield()
        previous.cancel()
        let latest = await preparation.prepareSelection(.ukiyoe)
        preparation.activate(.ukiyoe, artwork: latest)
        _ = await previous.value
        await preparation.prewarm(around: .ukiyoe)
        #expect(Set(preparation.artwork.paintings.keys) == Set(["ukiyoe", "anime", "gothic"]))
        #expect(preparation.retainedStyleCount <= 3 && !probe.wasMainThread)
    }

    @Test func returningToTheOriginalStyleStillPreparesBothNeighbors() async {
        let probe = PreviewArtworkLoadProbe(delay: 0.01)
        let preparation = BrewStylePreviewPreparation(load: { probe.load($0) })
        let originalWarmup = Task { await preparation.prewarm(around: .ink) }
        await Task.yield()
        let forward = Task { await preparation.prepareSelection(.gothic) }
        await Task.yield()
        forward.cancel()
        let original = await preparation.prepareSelection(.ink)
        preparation.activate(.ink, artwork: original)
        await preparation.prewarm(around: .ink)
        _ = await forward.value
        await originalWarmup.value
        #expect(Set(preparation.artwork.paintings.keys) == Set(["ink", "gothic", "monet"]))
        #expect(preparation.retainedStyleCount == 3)
    }

    @Test func anUncachedPaintingUsesThePinnedResourceInItsVeryFirstRender() throws {
        let provider = try #require(CGDataProvider(data: Data([[UInt8]](repeating: [0, 0, 255, 255], count: 4).flatMap { $0 }) as CFData))
        let cgImage = try #require(CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        let image = NSImage(cgImage: cgImage, size: CGSize(width: 2, height: 2))
        let host = NSHostingView(rootView: BrewCollectionPainting(name: "UnbundledPinnedPreviewFixture")
            .frame(width: 64, height: 64)
            .environment(\.brewPreparedArtwork, BrewPreparedArtwork(paintings: ["UnbundledPinnedPreviewFixture:original:3072": image])))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 64, height: 64),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 64, height: 64); host.layoutSubtreeIfNeeded()
        let result = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: result)
        let center = try #require(result.colorAt(x: result.pixelsWide / 2, y: result.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        #expect(center.blueComponent > 0.9 && center.redComponent < 0.1 && center.alphaComponent > 0.9, Comment(rawValue: String(describing: center)))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func reportsBoundedRealDecodedArtworkCostsWithoutChangingInstalledSettings() async {
        let preparation = BrewStylePreviewPreparation()
        for style in BrewVisualStyle.presets {
            await preparation.prewarm(around: style)
            #expect(preparation.retainedStyleCount <= 3)
            print("预览资源保留 \(style.rawValue) styles=\(preparation.retainedStyleCount) images=\(preparation.artwork.paintings.count) decodedBytes=\(preparation.retainedDecodedBytes)")
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func firstTargetPaletteFrameAlreadyContainsTheTargetBackgroundAndRapidIntentWins() async throws {
        let policy = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        defer { NSApp.setActivationPolicy(policy) }
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.english)
        defer {
            LocalizationManager.shared.setLanguage(language)
            if saved["appLanguage"] == nil { UserDataStore.shared.removeObject(forKey: "appLanguage") }
        }
        let baseline = UserDataStore.shared.dictionaryRepresentation()
        let host = NSHostingView(rootView: BrewStylePreviewView(style: .ink))
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = PreviewAtomicFixtureWindow(contentRect: CGRect(x: 120, y: 100, width: 900, height: 740),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 900, height: 740)
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded(); window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(160))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewAtomicSwitchReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (name, x, dark) in [("cold-gothic", 809.0, true), ("warm-ink", 761.0, false)] {
            try await click(x, host: host, window: window)
            let started = DispatchTime.now().uptimeNanoseconds
            var first: NSBitmapImageRep?
            for _ in 0 ..< 180 {
                let frame = try capture(host)
                let sample = try #require(frame.colorAt(x: frame.pixelsWide - 60, y: 180)?.usingColorSpace(.sRGB))
                let luminance = sample.redComponent * 0.2126 + sample.greenComponent * 0.7152 + sample.blueComponent * 0.0722
                if dark ? luminance < 0.25 : luminance > 0.65 { first = frame; break }
                try await Task.sleep(for: .milliseconds(8))
            }
            if first == nil {
                let failure = try capture(host)
                try #require(failure.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + "-missing-target.png"))
                print("目标Palette未匹配", try title(failure), NSApp.isActive)
            }
            let firstFrame = try #require(first)
            try #require(firstFrame.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + "-first-target-ui.png"))
            let observed = Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
            try await Task.sleep(for: .milliseconds(350))
            let settled = try capture(host)
            try #require(settled.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + "-settled.png"))
            let difference = backgroundDifference(firstFrame, settled)
            #expect(difference < 0.025, Comment(rawValue: name + " first target UI/background mismatch " + String(difference)))
            #expect(try title(firstFrame).contains(dark ? BrewVisualStyle.gothic.title : BrewVisualStyle.ink.title))
            #expect(host.frame.size == CGSize(width: 900, height: 740))
            print("原生预览首个目标Palette位图 \(name) observedMs=\(observed) backgroundMeanDifference=\(difference)")
        }
        for x in [809.0, 809.0, 761.0] { try await click(x, host: host, window: window) }
        for _ in 0 ..< 50 {
            if try title(capture(host)).contains(BrewVisualStyle.gothic.title) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let rapidFrame = try capture(host)
        let rapidTitle = try title(rapidFrame)
        try #require(rapidFrame.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("rapid-final.png"))
        print("快速前前后最终标题", rapidTitle)
        #expect(rapidTitle.contains(BrewVisualStyle.gothic.title), Comment(rawValue: rapidTitle))
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: baseline))
    }

    private func capture(_ view: NSView) throws -> NSBitmapImageRep {
        view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
        let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: image)
        return image
    }

    private func backgroundDifference(_ first: NSBitmapImageRep, _ last: NSBitmapImageRep) -> Double {
        let scale = CGFloat(first.pixelsWide) / 900
        let region = CGRect(x: 861 * scale, y: 245 * scale, width: 8 * scale, height: 400 * scale).integral
        var total = 0.0, count = 0
        for y in stride(from: Int(region.minY), to: Int(region.maxY), by: 3) {
            for x in Int(region.minX) ..< Int(region.maxX) {
                guard let a = first.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), let b = last.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                total += abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent)
                count += 3
            }
        }
        return total / Double(max(1, count))
    }

    private func title(_ image: NSBitmapImageRep) throws -> String {
        let scale = CGFloat(image.pixelsWide) / 900
        let cgImage = try #require(image.cgImage?.cropping(to: CGRect(x: 24 * scale, y: 24 * scale, width: 430 * scale, height: 38 * scale)))
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    private func click(_ x: CGFloat, host: NSView, window: NSWindow) async throws {
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        for _ in 0 ..< 30 {
            if NSApp.isActive && window.isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(NSApp.isActive && window.isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier, "隔离测试窗口需要成为前台后才能发送鼠标事件")
        let point = host.convert(CGPoint(x: x, y: host.isFlipped ? 52 : host.bounds.height - 52), to: nil)
        let moved = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
        NSApp.sendEvent(moved)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            NSApp.postEvent(event, atStart: false)
            try await Task.sleep(for: .milliseconds(16))
        }
    }
}

private final class PreviewArtworkLoadProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [BrewVisualStyle: Int] = [:]
    private var mainThread = false
    let delay: TimeInterval
    init(delay: TimeInterval = 0) { self.delay = delay }
    var wasMainThread: Bool { lock.lock(); defer { lock.unlock() }; return mainThread }
    func count(for style: BrewVisualStyle) -> Int { lock.lock(); defer { lock.unlock() }; return counts[style, default: 0] }
    func load(_ style: BrewVisualStyle) -> BrewPreparedArtwork {
        lock.lock(); counts[style, default: 0] += 1; mainThread = mainThread || Thread.isMainThread; lock.unlock()
        if delay > 0 { Thread.sleep(forTimeInterval: delay) }
        let image = NSImage(size: CGSize(width: 1, height: 1))
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1, pixelsHigh: 1, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 4, bitsPerPixel: 32)!
        image.addRepresentation(bitmap)
        return BrewPreparedArtwork(paintings: [style.rawValue: image])
    }
}

private final class PreviewAtomicFixtureWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
