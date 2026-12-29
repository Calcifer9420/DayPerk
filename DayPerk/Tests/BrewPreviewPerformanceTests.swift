import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized) struct BrewPreviewPerformanceTests {
    @Test func windowResizesReuseLargerArtworkWithoutUpscalingThumbnails() throws {
        let name = UUID().uuidString
        var sizes = [Int]()
        func request(_ pixels: Int) throws -> BrewDecodedArtwork {
            try #require(BrewArtworkCache.artwork(name, pixelSize: pixels, native: 2048) { size in
                sizes.append(size)
                return NSImage(size: CGSize(width: size, height: size))
            })
        }
        let medium = try request(1024)
        let large = try request(1536)
        #expect(large !== medium)
        #expect(try request(1024) === large)
        #expect(try request(1280) === large)
        #expect(try request(512) !== large)
        #expect(sizes == [1024, 1536, 512])
    }

    @Test func inkPigmentLookupPreservesEveryReferenceColor() {
        let references: [(Double, Double, String)] = [
            (0.78, 0.61, "279278baf9f8886d8087cb93f0293c71bbfea6a503a3bc0a721ba90152723cda"),
            (0.86, 0.61, "76f920659ede5f55117e68ebb436631dbe6fc48132a254eef31961dc638b3956"),
            (0.84, 0.28, "4164e3ef2b28e94cfc63025d75b85fdb7243b8a46b883a7c2e44d59d7b49bc65"),
            (0.67, 0.61, "251d102c17a54c64b89f013d1273bcb5d0b4c8289eec7db725809fcb30065124")
        ]
        for (paperWhite, inkRange, expected) in references {
            let colors = BrewInkPigment.colors(paperWhite: paperWhite, inkRange: inkRange)
            #expect(colors.count == 256)
            let bytes = colors.flatMap { [$0.x, $0.y, $0.z, $0.w] }
            let digest = SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
            #expect(digest == expected)
            #expect(colors[255] == .zero && colors[0].w == 255)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func previewButtonOwnsItsPresentationWithoutRebuildingTheGalleryParent() async throws {
        let counter = PreviewGalleryRenderCounter()
        let host = NSHostingView(rootView: PreviewGalleryRenderFixture(counter: counter))
        let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 980, height: 820),
            styleMask: .titled, backing: .buffered, defer: false)
        window.title = "预览按钮隔离检查（临时窗口）"
        window.isReleasedWhenClosed = false; window.contentView = host
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        defer {
            if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
            window.orderOut(nil); window.contentView = nil; window.close()
        }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        let renderCount = counter.count
        let start = DispatchTime.now().uptimeNanoseconds
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: 490, y: 410),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            NSApp.postEvent(event, atStart: false)
            if type == .leftMouseDown { try await Task.sleep(for: .milliseconds(60)) }
        }
        for _ in 0 ..< 100 {
            if window.attachedSheet != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let sheet = try #require(window.attachedSheet)
        #expect(sheet.frame.size == CGSize(width: 900, height: 740))
        #expect(window.contentLayoutRect.size == CGSize(width: 980, height: 820))
        #expect(counter.count == renderCount)
        print("独立预览按钮至原生sheet创建：\(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)ms；父Gallery绘制次数\(renderCount)→\(counter.count)")
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func reportsFirstAndRepeatResourcePreparationAndPreviewLayout() throws {
        let identifier = try #require(Bundle.main.bundleIdentifier)
        #expect(identifier.hasPrefix("app.dayperk.tests."))
        let settingsFile = UserDataStore.directory.appendingPathComponent("settings.plist")
        if !FileManager.default.fileExists(atPath: settingsFile.path) {
            try FileManager.default.createDirectory(at: UserDataStore.directory, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: [String: String](), format: .binary, options: 0)
                .write(to: settingsFile, options: .atomic)
        }
        let before = UserDataStore.shared.dictionaryRepresentation()
        let style = AppearanceSettings.shared.style
        let theme = AppearanceSettings.shared.theme
        let background = AppearanceSettings.shared.background
        var rows: [[String: Any]] = []
        for preset in [BrewVisualStyle.ink, .porcelain, .persian] {
            let host = measure(preset.rawValue + ".host.beforeResourcePreparation", rows: &rows) {
                NSHostingView(rootView: BrewStylePreviewView(style: preset))
            }
            measure(preset.rawValue + ".layout.beforeResourcePreparation", rows: &rows) {
                host.frame = CGRect(x: 0, y: 0, width: 900, height: 740)
                host.layoutSubtreeIfNeeded()
                #expect(host.fittingSize.width > 0)
            }
        }
        measure("ink.prepare.first", rows: &rows) { BrewInkScene.prepareArtwork() }
        measure("ink.prepare.repeat", rows: &rows) { BrewInkScene.prepareArtwork() }
        measure("porcelain.prepare.first", rows: &rows) { BrewPorcelainPatternScene.prepareArtwork() }
        measure("porcelain.prepare.repeat", rows: &rows) { BrewPorcelainPatternScene.prepareArtwork() }
        measure("persian.prepare.first", rows: &rows) { BrewPersianPatternScene.prepareArtwork() }
        measure("persian.prepare.repeat", rows: &rows) { BrewPersianPatternScene.prepareArtwork() }
        let cracks = measure("porcelain.crackle.first", rows: &rows) { BrewCeramicCrackle.make(size: CGSize(width: 900, height: 700)) }
        #expect(!cracks.isEmpty)
        let repeatedCracks = measure("porcelain.crackle.repeat", rows: &rows) { BrewCeramicCrackle.make(size: CGSize(width: 900, height: 700)) }
        #expect(repeatedCracks == cracks)
        for preset in [BrewVisualStyle.ink, .porcelain, .persian, .western, .cyberpunk] {
            for pass in ["firstAfterResourcePreparation", "repeatAfterResourcePreparation"] {
                let host = measure(preset.rawValue + ".host." + pass, rows: &rows) {
                    NSHostingView(rootView: BrewStylePreviewView(style: preset))
                }
                measure(preset.rawValue + ".layout." + pass, rows: &rows) {
                    host.frame = CGRect(x: 0, y: 0, width: 900, height: 740)
                    host.layoutSubtreeIfNeeded()
                    let size = host.fittingSize
                    #expect(size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0)
                }
            }
        }
        #expect(AppearanceSettings.shared.style == style)
        #expect(AppearanceSettings.shared.theme == theme)
        #expect(AppearanceSettings.shared.background == background)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        let report: [String: Any] = ["bundleIdentifier": identifier,
            "measurementScope": "离屏资源准备与组件布局，不代表鼠标点击至屏幕首帧",
            "measuredColdLayoutBeforeExplicitPreparation": true, "samples": rows]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewPerformance", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("first-and-repeat.json")
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: file)
        print("预览离屏准备与布局测量：" + file.path)
        for row in rows { print(row["stage"]!, row["milliseconds"]!) }
    }

    @Test func artworkQueueRunsOneDecodeAtATimeAndSkipsCancelledRequests() async throws {
        let probe = ArtworkQueueProbe()
        let gate = DispatchSemaphore(value: 0)
        let first = Task.detached { await BrewArtworkQueue.run { probe.enter(); _ = gate.wait(timeout: .now() + 10); probe.leave(); return 1 } }
        for _ in 0 ..< 200 where probe.started == 0 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(probe.started == 1)
        let cancelled = Task.detached { await BrewArtworkQueue.run { probe.enter(); probe.leave(); return 2 } }
        cancelled.cancel()
        let last = Task.detached { await BrewArtworkQueue.run { probe.enter(); probe.leave(); return 3 } }
        try await Task.sleep(for: .milliseconds(50))
        gate.signal()
        #expect(await first.value == 1)
        #expect(await cancelled.value == nil)
        #expect(await last.value == 3)
        #expect(probe.started == 2 && probe.peak == 1)
    }

    @Test func artworkDecodeSizeFollowsTheTargetPixelsInsteadOfAFixedBudget() {
        #expect(BrewArtworkCache.normalized(300, native: 4000) == 512)
        #expect(BrewArtworkCache.normalized(5000, native: 1600) == 1600)
        let painting = CGSize(width: 3840, height: 3041)
        let thumbnail = BrewArtworkResolution.pixelSize(image: painting, viewport: CGSize(width: 120, height: 64), scale: 2, limit: 3072)
        let bubble = BrewArtworkResolution.pixelSize(image: painting, viewport: CGSize(width: 360, height: 300), scale: 2, limit: 3072)
        let window = BrewArtworkResolution.pixelSize(image: painting, viewport: CGSize(width: 1728, height: 1117), scale: 2, limit: 3072)
        #expect(thumbnail <= 512 && bubble <= 1280 && window == 3072)
        #expect(BrewArtworkResolution.pixelSize(image: painting, viewport: CGSize(width: 120, height: 64), scale: 2, limit: 256) == 256)
        #expect(BrewArtworkResolution.pixelSize(image: painting, viewport: .zero, scale: 2, limit: 3072) == 0)
    }

    private func measure<Value>(_ stage: String, rows: inout [[String: Any]], action: () -> Value) -> Value {
        let start = DispatchTime.now().uptimeNanoseconds
        let value = action()
        let milliseconds = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
        rows.append(["stage": stage, "milliseconds": milliseconds, "onMainThread": Thread.isMainThread])
        return value
    }
}

@MainActor private final class PreviewGalleryRenderCounter {
    var count = 0
}

private struct PreviewGalleryRenderFixture: View {
    let counter: PreviewGalleryRenderCounter

    var body: some View {
        counter.count += 1
        return BrewStylePreviewButton(style: .ink)
            .environment(\.brewVisualStyleOverride, .ink)
            .environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .frame(width: 980, height: 820).preferredColorScheme(.light)
    }
}

private final class ArtworkQueueProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0, total = 0, maximum = 0
    var started: Int { lock.lock(); defer { lock.unlock() }; return total }
    var peak: Int { lock.lock(); defer { lock.unlock() }; return maximum }
    func enter() { lock.lock(); running += 1; total += 1; maximum = max(maximum, running); lock.unlock() }
    func leave() { lock.lock(); running -= 1; lock.unlock() }
}
