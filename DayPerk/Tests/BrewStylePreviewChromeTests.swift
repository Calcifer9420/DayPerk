import AppKit
import ImageIO
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct BrewStylePreviewChromeTests {
    @MainActor @Test func animeChromeUsesCoolSkyColorsInsteadOfCream() async throws {
        let image = try await render(BrewStylePreviewChrome(style: .anime, palette: BrewVisualStyle.anime.palette()),
            size: CGSize(width: 300, height: 220))
        let center = try #require(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2)?.usingColorSpace(.sRGB))
        #expect(center.blueComponent > center.redComponent + 0.035)
        #expect(center.greenComponent > center.redComponent)
        #expect(center.alphaComponent > 0.99)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativePreviewChromeMatchesRepresentativeThemesWithoutChangingSize() async throws {
        let manager = LocalizationManager.shared, saved = LocalizationManager.shared.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { manager.setLanguage(saved); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        manager.setLanguage(.chinese)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewChromeReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let samples: [(BrewVisualStyle, BrewStylePreviewSurface)] = [
            (.anime, .window), (.anime, .panel), (.ink, .window),
            (.western, .panel), (.gothic, .window), (.porcelain, .panel)
        ]
        for (style, surface) in samples {
            await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(style) }.value
            let root = BrewStylePreviewView(style: style, surface: surface)
            let image = try await render(root, size: CGSize(width: 900, height: 740))
            try #require(image.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent(style.rawValue + "-" + surface.rawValue + ".png"))
        }
        print("预览主题外壳受控原生截图6张：" + directory.path)
    }

    @MainActor @Test func defaultArtworkBudgetPreservesBothNativeAnimeImageSizes() throws {
        #expect(EnvironmentValues().brewArtworkPixelSize == 3072)
        for artwork in AnimeArtwork.allCases {
            let url = try #require(Bundle.main.url(forResource: artwork.rawValue, withExtension: "heic"))
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
            let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
            let prepared = try #require(BrewCollectionPainting.painting(named: artwork.rawValue, tone: .original))
            #expect(prepared.size == CGSize(width: width, height: height))
        }
    }

    @MainActor private func render<Content: View>(_ view: Content, size: CGSize) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(350))
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        #expect(host.frame.size == size && host.bounds.size == size)
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }
}
