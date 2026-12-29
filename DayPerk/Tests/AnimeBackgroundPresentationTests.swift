import AppKit
import CryptoKit
import ImageIO
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct AnimeBackgroundPresentationTests {
    @Test func twoArtworkFilesMatchBundledHashesAndDecodeAtTheirNativeDimensions() throws {
        var hashes = Set<String>()
        for (artwork, width, height) in [(AnimeArtwork.window, 1586, 992), (.panel, 1086, 1448)] {
            let url = try #require(BrewArtworkSource.url(named: artwork.rawValue))
            let bundledBytes = try Data(contentsOf: url)
            let hash = sha256(bundledBytes)
            hashes.insert(hash)
            let provenanceURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Artwork/Provenance/" + artwork.rawValue + "-Provenance.json")
            #expect(Bundle.main.url(forResource: artwork.rawValue + "-Provenance", withExtension: "json") == nil)
            let provenance = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: provenanceURL)) as? [String: Any])
            #expect((provenance["originalSha256"] as? String)?.count == 64)
            #expect(hash == provenance["sha256"] as? String)
            #expect(provenance["bundledPixels"] as? [Int] == [width, height])
            #expect(provenance["bundledBytes"] as? Int == bundledBytes.count)
            let source = try #require(CGImageSourceCreateWithData(bundledBytes as CFData, nil))
            let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(decoded.width == width && decoded.height == height)
            let painting = try #require(BrewCollectionPainting.painting(named: artwork.rawValue, tone: .original, pixelSize: 3072))
            let rendered = try #require(painting.cgImage(forProposedRect: nil, context: nil, hints: nil))
            #expect(rendered.width == width && rendered.height == height)
            #expect(try Data(contentsOf: url) == bundledBytes)
            print("动漫内置素材：\(artwork.rawValue)，\(width)×\(height)，\(bundledBytes.count) bytes，SHA256=\(hash)")
        }
        #expect(hashes.count == 2)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.anime-background"))
    func nativeWindowAndPanelBackdropsActuallySelectTheirDistinctArtwork() async throws {
        let settings = makeSettings()
        await Task.detached { BrewStyleArtworkPreparation.prepare(.anime) }.value
        let directory = try reviewDirectory()
        var evidence: [[String: Any]] = []
        for (panel, size, expected) in [(false, CGSize(width: 980, height: 740), AnimeArtwork.window),
                                       (true, CGSize(width: 430, height: 600), AnimeArtwork.panel)] {
            let actual = try await capture(BrewBackground(appearance: settings, panel: panel), size: size)
            let matching = try await capture(reference(expected), size: size)
            let other = try await capture(reference(panel ? .window : .panel), size: size)
            let matchingDistance = try colorDistance(actual, matching)
            let otherDistance = try colorDistance(actual, other)
            #expect(matchingDistance < otherDistance * 0.25, "背景必须更接近本context的源图，而不是另一张源图")
            #expect(otherDistance > 10)
            let name = panel ? "panel" : "window"
            try write(actual, to: directory.appendingPathComponent("anime-" + name + "-background.png"))
            evidence.append(["surface": name, "artwork": expected.rawValue, "widthPoints": size.width, "heightPoints": size.height,
                "matchingSourceMeanRGBDistance": matchingDistance, "otherSourceMeanRGBDistance": otherDistance])
        }
        try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("artwork-selection.json"))
        print("动漫双背景原生渲染证据：" + directory.path)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.anime-background"))
    func sidebarRevealsTheBackdropAndRecordsTheSystemTransparencyPreference() async throws {
        let settings = makeSettings(), palette = BrewVisualStyle.anime.palette()
        let surface = BrewSidebarSurface(style: .anime, palette: palette).frame(width: 164, height: 140)
        let normalBlack = try await capture(surface.background(.black), size: CGSize(width: 164, height: 140))
        let normalWhite = try await capture(surface.background(.white), size: CGSize(width: 164, height: 140))
        let transmission = try colorDistance(normalBlack, normalWhite)
        let systemReducesTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        if systemReducesTransparency {
            #expect(try pixels(normalBlack) == pixels(normalWhite))
        } else {
            #expect(transmission > 100 && transmission < 220, "侧栏必须保留明显底图穿透，同时仍提供阅读底色")
        }
        await Task.detached { BrewStyleArtworkPreparation.prepare(.anime) }.value
        let directory = try reviewDirectory()
        let view = HStack(spacing: 0) {
                labels.frame(width: PreferencesWindowLayout.sidebarWidth, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(BrewSidebarSurface(style: .anime, palette: palette))
                labels.padding(.leading, 24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }.background(BrewBackground(appearance: settings))
        let image = try await capture(view, size: CGSize(width: 980, height: 740))
        try write(image, to: directory.appendingPathComponent(systemReducesTransparency ? "anime-sidebar-reduced-transparency.png" : "anime-sidebar-readable.png"))
        try JSONSerialization.data(withJSONObject: ["meanRGBBlackWhiteBackdropDifference": transmission,
            "systemReducesTransparency": systemReducesTransparency,
            "forcedAccessibilityOverride": false,
            "opaqueFallbackVerified": systemReducesTransparency,
            "scope": "离屏原生NSHosting；左右使用同组短标签及同一App背景，未操作已安装应用"], options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("sidebar-readability.json"))
        print("动漫侧栏原生可读性证据：" + directory.path)
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("薪酬设置").font(.system(size: 17, weight: .semibold, design: .rounded))
            Text("工作安排 Aa123")
            Text("收入统计 ¥200")
        }.font(.system(size: 14, weight: .medium, design: .rounded)).foregroundStyle(.black)
            .padding(.horizontal, 16).padding(.top, 32)
    }

    private func makeSettings() -> AppearanceSettings {
        AppearanceSettings(defaults: UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
    }

    private func reference(_ artwork: AnimeArtwork) throws -> some View {
        let image = try #require(BrewCollectionPainting.painting(named: artwork.rawValue, tone: .original, pixelSize: 3072))
        return CroppedBackgroundImage(image: image, crop: BackgroundCrop())
    }

    private func capture<V: View>(_ view: V, size: CGSize) async throws -> CGImage {
        let style = BrewVisualStyle.anime, palette = style.palette()
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
            .environment(\.brewArtworkPixelSize, 3072).environment(\.colorScheme, .light)
            .transaction { $0.disablesAnimations = true })
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.backgroundColor = .clear; window.isOpaque = false
        window.appearance = palette.appKitAppearance; window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        var previous: Data?, result: CGImage?, steady = 0
        for _ in 0 ..< 30 {
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            result = bitmap.cgImage
            let hash = Data(SHA256.hash(data: Data(bytes: try #require(bitmap.bitmapData), count: bitmap.bytesPerRow * bitmap.pixelsHigh)))
            steady = previous == hash ? steady + 1 : 1; previous = hash
            if steady >= 3 { break }
        }
        #expect(steady >= 3 && !window.isVisible && !window.isKeyWindow)
        return try #require(result)
    }

    private func pixels(_ image: CGImage) throws -> Data {
        var result = Data(count: image.width * image.height * 4)
        try result.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return result
    }

    private func colorDistance(_ first: CGImage, _ second: CGImage) throws -> Double {
        try #require(first.width == second.width && first.height == second.height)
        let a = try pixels(first), b = try pixels(second)
        var total = 0.0, count = 0
        for index in stride(from: 0, to: a.count, by: 16) {
            for channel in 0 ..< 3 { total += abs(Double(a[index + channel]) - Double(b[index + channel])); count += 1 }
        }
        return total / Double(count)
    }

    private func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private func reviewDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkAnimeBackgroundReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    private func write(_ image: CGImage, to url: URL) throws {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: url)
    }
}
