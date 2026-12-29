import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewWesternPorcelainReadabilityTests {
    @Test func sharedAppAndPanelCardsRevealArtworkWhileRetainingAReadableSurface() throws {
        for style in [BrewVisualStyle.western, .porcelain] {
            let palette = style.palette()
            let surfaces = [AnyView(BrewSurface(appearance: .shared)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)),
                AnyView(BrewDashboardMaterial(style: style, palette: palette, placement: .card))]
            for (index, surface) in surfaces.enumerated() {
                let dark = try render(surface.frame(width: 320, height: 160).background(.black))
                let light = try render(surface.frame(width: 320, height: 160).background(.white))
                let rect = CGRect(x: 200, y: 100, width: 160, height: 80)
                let first = try pixels(#require(dark.cropping(to: rect))), second = try pixels(#require(light.cropping(to: rect)))
                let differences = zip(first, second).enumerated().filter { $0.offset % 4 != 3 }
                    .map { abs(Int($0.element.0) - Int($0.element.1)) }
                let mean = Double(differences.reduce(0, +)) / Double(differences.count)
                #expect(mean > 120 && mean < 190, Comment(rawValue: style.rawValue + " transmission=" + String(mean)))
                print("背景穿透像素差：style=\(style.rawValue), surface=\(index == 0 ? "Form" : "Panel"), meanRGB=\(mean)")
            }
            let opaque = BrewDashboardMaterial(style: style, palette: palette, placement: .card, reduceTransparency: true)
                .frame(width: 320, height: 160)
            let rect = CGRect(x: 200, y: 100, width: 160, height: 80)
            #expect(try pixels(#require(render(opaque.background(.black)).cropping(to: rect)))
                == pixels(#require(render(opaque.background(.white)).cropping(to: rect))))
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.western-porcelain"))
    func actualAppPanelAndPreviewsUseTheSameArtworkAndSharedSurfacesWithoutChangingStoredSettings() async throws {
        let file = UserDataStore.directory.appendingPathComponent("settings.plist")
        if !FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.createDirectory(at: UserDataStore.directory, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: [String: String](), format: .binary, options: 0).write(to: file)
        }
        let before = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: before)
            AppearanceSettings.shared.reloadFromStorage()
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkWesternPorcelainReadability", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var results: [[String: Any]] = []
        for style in [BrewVisualStyle.western, .porcelain] {
            await Task.detached { BrewStyleArtworkPreparation.prepare(style, windowPixelSize: 2048, panelPixelSize: 1024) }.value
            model.appearance.selectStyle(style)
            let app = DayPerkPreferencesView(model: model, initialPage: .salary).frame(width: 980, height: 820)
                .environment(\.brewArtworkPixelSize, 2048)
            let panel = DayPerkDashboardView(model: model, openSettings: { _ in })
                .fixedSize(horizontal: false, vertical: true).frame(width: 430).environment(\.brewArtworkPixelSize, 1024)
            let appImage = try await capture(app, size: CGSize(width: 980, height: 820), style: style, naturalHeight: false)
            let panelImage = try await capture(panel, size: CGSize(width: 430, height: 800), style: style, naturalHeight: true)
            let appPreview = try await capture(BrewStylePreviewView(style: style), size: CGSize(width: 900, height: 740), style: style, naturalHeight: false)
            let panelPreview = try await capture(BrewStylePreviewPanel(style: style, session: .constant(BrewStylePreviewSession())),
                size: CGSize(width: 430, height: 800), style: style, naturalHeight: true)
            for (name, image) in [("actual-app", appImage), ("actual-panel", panelImage), ("preview-app", appPreview), ("preview-panel", panelPreview)] {
                try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                    .write(to: directory.appendingPathComponent(style.rawValue + "-" + name + ".png"))
                results.append(["style": style.rawValue, "surface": name, "width": image.width, "height": image.height])
            }
            #expect(appImage.width == 1960 && panelImage.width == 860 && panelPreview.width == 860)
        }
        try JSONSerialization.data(withJSONObject: ["scope": "隔离测试数据下的真实DayPerkPreferencesView/DayPerkDashboardView与预览离屏NSHosting截图；未操作已安装应用", "captures": results], options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("capture-scope.json"))
        model.tracking.discardForRestore(); model.shortcuts.stop()
        try UserDataStore.shared.replace(with: before)
        AppearanceSettings.shared.reloadFromStorage()
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("西部与陶瓷真实页面及预览阅读性截图：" + directory.path)
    }

    private func capture<V: View>(_ view: V, size: CGSize, style: BrewVisualStyle, naturalHeight: Bool) async throws -> CGImage {
        let content = view.environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).transaction { $0.disablesAnimations = true }
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear; window.ignoresMouseEvents = true
        window.appearance = style.palette().appKitAppearance; window.contentView = host; host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        var previous: Data?, steady = 0
        var final: CGImage?
        for _ in 0 ..< 24 {
            await Task.yield()
            let end = Date(timeIntervalSinceNow: 0.005)
            while Date() < end, RunLoop.main.run(mode: .default, before: end) {}
            host.layoutSubtreeIfNeeded()
            if naturalHeight {
                let height = ceil(host.fittingSize.height)
                try #require(height > 300 && height < 1200)
                if host.frame.height != height {
                    window.setContentSize(CGSize(width: size.width, height: height))
                    host.frame = CGRect(x: 0, y: 0, width: size.width, height: height); host.layoutSubtreeIfNeeded()
                }
            }
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            final = try #require(bitmap.cgImage)
            let hash = Data(SHA256.hash(data: Data(bytes: try #require(bitmap.bitmapData), count: bitmap.bytesPerRow * bitmap.pixelsHigh)))
            steady = hash == previous ? steady + 1 : 1; previous = hash
            if steady >= 3 { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(steady >= 3 && !window.isVisible && !window.isKeyWindow)
        return try #require(final)
    }

    private func render<V: View>(_ view: V) throws -> CGImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return try #require(renderer.cgImage)
    }

    private func pixels(_ image: CGImage) throws -> Data {
        var values = Data(count: image.width * image.height * 4)
        try values.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return values
    }
}
