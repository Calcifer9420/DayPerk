import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewGothicInkMaterialTests {
    @Test func gothicMaterialLeavesTheReadingAreaQuiet() throws {
        let palette = BrewVisualStyle.gothic.palette()
        let image = try render(BrewMaterialTexture(style: .gothic, palette: palette).frame(width: 320, height: 180))
        let bitmap = NSBitmapImageRep(cgImage: image)
        var centerAlpha = 0.0, edgeAlpha = 0.0, centerCount = 0, edgeCount = 0
        for y in 0 ..< image.height {
            for x in 0 ..< image.width {
                let alpha = try #require(bitmap.colorAt(x: x, y: y)).alphaComponent
                if x > 64 && x < image.width - 64 && y > 36 && y < image.height - 36 {
                    centerAlpha += alpha; centerCount += 1
                } else { edgeAlpha += alpha; edgeCount += 1 }
            }
        }
        #expect(centerAlpha / Double(centerCount) < 0.001)
        #expect(edgeAlpha > 0)
        #expect(edgeAlpha / Double(edgeCount) < 0.015)
        let directory = try reviewDirectory()
        try png(image).write(to: directory.appendingPathComponent("gothic-material-edge-only.png"))
    }

    @Test func inkAppAndDashboardCardsRevealTheBackdropAndKeepPaperFibers() throws {
        let palette = BrewVisualStyle.ink.palette()
        let app = BrewSurface(appearance: .shared).frame(width: 340, height: 120)
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette)
        let panel = BrewDashboardMaterial(style: .ink, palette: palette, placement: .card).frame(width: 340, height: 120)
        let pairs = [(try render(app.background(.black)), try render(app.background(.white))),
                     (try render(panel.background(.black)), try render(panel.background(.white)))]
        var transmission: [Double] = []
        for (dark, light) in pairs {
            let first = NSBitmapImageRep(cgImage: dark), second = NSBitmapImageRep(cgImage: light)
            var delta = 0.0, samples = 0
            for y in 75 ..< 165 {
                for x in 100 ..< 580 {
                    let a = try #require(first.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    let b = try #require(second.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    delta += abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent)
                    samples += 3
                }
            }
            transmission.append(delta / Double(samples))
        }
        #expect(transmission[0] > 0.25 && transmission[0] < 0.5)
        #expect(transmission[1] > 0.55 && transmission[1] < 0.78)
        let paper = try render(BrewMaterialTexture(style: .ink, palette: palette).frame(width: 320, height: 180))
        let paperBitmap = NSBitmapImageRep(cgImage: paper)
        var visibleFiberPixels = 0
        for y in stride(from: 0, to: paper.height, by: 2) {
            for x in stride(from: 0, to: paper.width, by: 2) {
                if try #require(paperBitmap.colorAt(x: x, y: y)).alphaComponent > 0.01 { visibleFiberPixels += 1 }
            }
        }
        #expect(visibleFiberPixels > 100)
        try JSONSerialization.data(withJSONObject: ["appCardBackdropTransmission": transmission[0], "panelCardBackdropTransmission": transmission[1],
            "paperFiberSamplePixels": visibleFiberPixels], options: [.prettyPrinted, .sortedKeys])
            .write(to: reviewDirectory().appendingPathComponent("ink-transmission.json"))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.gothic-ink-material"))
    func actualAppAndPanelUseTheSameSubtleMaterialsWithoutTouchingUserData() async throws {
        try #require(Bundle.main.bundleIdentifier == "app.dayperk.tests.gothic-ink-material")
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
        let directory = try reviewDirectory()
        for style in [BrewVisualStyle.gothic, .ink] {
            await Task.detached { BrewStyleArtworkPreparation.prepare(style, windowPixelSize: 2048, panelPixelSize: 1024) }.value
            model.appearance.selectStyle(style)
            let app = DayPerkPreferencesView(model: model, initialPage: .salary)
                .frame(width: 980, height: 820).environment(\.brewArtworkPixelSize, 2048)
                .environment(\.colorScheme, style.palette().scheme).transaction { $0.disablesAnimations = true }
            let appImage = try await capture(app, size: CGSize(width: 980, height: 820), style: style, naturalHeight: false)
            let panel = DayPerkDashboardView(model: model, openSettings: { _ in })
                .fixedSize(horizontal: false, vertical: true).frame(width: 430)
                .environment(\.brewArtworkPixelSize, 1024).environment(\.colorScheme, style.palette().scheme)
                .transaction { $0.disablesAnimations = true }
            let panelImage = try await capture(panel, size: CGSize(width: 430, height: 700), style: style, naturalHeight: true)
            try png(appImage).write(to: directory.appendingPathComponent(style.rawValue + "-actual-app.png"))
            try png(panelImage).write(to: directory.appendingPathComponent(style.rawValue + "-actual-panel.png"))
            #expect(appImage.width == 1960 && panelImage.width == 860)
        }
        print("哥特与水墨真实App/浮窗屏外截图：" + directory.path)
    }

    private func capture<V: View>(_ content: V, size: CGSize, style: BrewVisualStyle, naturalHeight: Bool) async throws -> CGImage {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear
        window.appearance = style.palette().appKitAppearance; window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        var previous: Data?
        var steady = 0
        var result: CGImage?
        for _ in 0 ..< 24 {
            await Task.yield()
            pumpRunLoop()
            host.layoutSubtreeIfNeeded()
            if naturalHeight {
                let height = ceil(host.fittingSize.height)
                try #require(height > 300 && height < 1200)
                if host.frame.height != height {
                    window.setContentSize(CGSize(width: size.width, height: height))
                    host.frame = CGRect(x: 0, y: 0, width: size.width, height: height)
                    host.layoutSubtreeIfNeeded()
                }
            }
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            result = try #require(bitmap.cgImage)
            let bytes = Data(bytes: try #require(bitmap.bitmapData), count: bitmap.bytesPerRow * bitmap.pixelsHigh)
            let digest = Data(SHA256.hash(data: bytes))
            steady = digest == previous ? steady + 1 : 1
            previous = digest
            if steady >= 3 { break }
        }
        #expect(steady >= 3)
        #expect(!window.isVisible)
        return try #require(result)
    }

    private func pumpRunLoop() { RunLoop.main.run(until: Date().addingTimeInterval(0.002)) }
    private func render<V: View>(_ content: V) throws -> CGImage {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        return try #require(renderer.cgImage)
    }
    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }
    private func reviewDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGothicInkMaterialReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
