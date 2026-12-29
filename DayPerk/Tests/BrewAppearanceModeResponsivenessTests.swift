import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized) struct BrewAppearanceModeResponsivenessTests {
    @Test func nativeModeBindingsKeepOneHighlightAndFillTheAvailableWidth() async throws {
        let domain = "appearance-mode-native-" + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        let appearance = AppearanceSettings(defaults: defaults, imageURL: FileManager.default.temporaryDirectory.appendingPathComponent(domain + ".png"))
        appearance.select(.rose)
        let background = BackgroundPreferences(enabled: true, dimming: 0.5, windowCrop: BackgroundCrop(x: 0.2, zoom: 1.4), panelCrop: BackgroundCrop(x: 0.8))
        appearance.updateBackground(background)
        appearance.selectStyle(.postImpressionism)
        let state = AppearanceModeNativeState()
        let host = NSHostingView(rootView: AppearanceModeNativeProbe(appearance: appearance, state: state))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 640, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close(); defaults.removePersistentDomain(forName: domain) }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkAppearanceModeResponse")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var samples: [[String: Any]] = []
        for (change, index) in [0, 1, 0, 1, 0].enumerated() {
            let start = DispatchTime.now().uptimeNanoseconds
            withAnimation(.easeInOut(duration: 0.2)) {
                state.selection = index == 0 ? .custom : .preset
                appearance.selectStyle(index == 0 ? .custom : .postImpressionism)
            }
            for frame in 0 ..< 12 {
                await Task.yield()
                host.layoutSubtreeIfNeeded()
                let bounds = state.frame
                #expect(abs(bounds.width - 608) < 1)
                #expect(abs(bounds.minX - 16) < 1 && abs(bounds.maxX - 624) < 1)
                let capture = host.isFlipped ? bounds : CGRect(x: bounds.minX, y: host.bounds.height - bounds.maxY, width: bounds.width, height: bounds.height)
                let image = try #require(host.bitmapImageRepForCachingDisplay(in: capture))
                host.cacheDisplay(in: capture, to: image)
                let scale = Double(image.pixelsWide) / bounds.width
                func luminance(x: Double, y: Double) throws -> Double {
                    let sx = min(image.pixelsWide - 1, max(0, Int(x * scale)))
                    let sy = min(image.pixelsHigh - 1, max(0, Int(y * scale)))
                    let color = try #require(image.colorAt(x: sx, y: sy)?.usingColorSpace(.sRGB))
                    return 0.2126 * color.redComponent + 0.7152 * color.greenComponent + 0.0722 * color.blueComponent
                }
                let points = try [12.0, bounds.width / 2 + 12].map { try luminance(x: $0, y: bounds.height / 2) }
                #expect(points.filter { $0 > 0.45 }.count == 1)
                #expect(points[index] > 0.45)
                var highlightedPixels = 0
                for x in 0 ..< image.pixelsWide {
                    if try luminance(x: Double(x) / scale, y: bounds.height - 6) > 0.45 { highlightedPixels += 1 }
                }
                let highlightedWidth = Double(highlightedPixels) / scale
                #expect(highlightedWidth > bounds.width * 0.45 && highlightedWidth < bounds.width * 0.52)
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                if frame == 0 { #expect(elapsed < 250) }
                try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("mode-\(change)-\(frame).png"))
                samples.append(["change": change, "frame": frame, "target": index, "elapsedMilliseconds": elapsed,
                    "brightSelectionCount": points.filter { $0 > 0.45 }.count, "luminance": points,
                    "coveredWidth": bounds.width, "highlightedWidth": highlightedWidth])
                try await Task.sleep(for: .milliseconds(16))
            }
        }
        #expect(appearance.style == .custom)
        #expect(appearance.theme == .rose && appearance.background == background)
        #expect(!window.isVisible)
        try JSONSerialization.data(withJSONObject: ["scope": "离屏原生NSHostingView的真实模式条Binding与缓存帧；不代表鼠标点击或显示器合成帧", "samples": samples], options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("native-mode-frames.json"))
        print("外观模式原生单选连续帧：" + directory.path)
    }

    @Test func thumbnailPreparationRunsOffMainAndReusesTheMatchingCachedImages() async throws {
        let names = ["StarryNight", "GreatWave", "CubistHarlequin", AnimeArtwork.panel.rawValue, "WesternFrontierTown", "GothicLeadlightPanel", "ArtDecoFans"]
        let preparation = Task.detached(priority: .utility) {
            let start = DispatchTime.now().uptimeNanoseconds
            let mainThread = { Thread.isMainThread }()
            BrewStyleArtworkPreparation.prepareThumbnails()
            let first = names.compactMap { BrewCollectionPainting.painting(named: $0, tone: .original, pixelSize: 512) }.map(ObjectIdentifier.init)
            BrewStyleArtworkPreparation.prepareThumbnails()
            let repeated = names.compactMap { BrewCollectionPainting.painting(named: $0, tone: .original, pixelSize: 512) }.map(ObjectIdentifier.init)
            return (mainThread, first, repeated, Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        }
        var finished = false
        let completion = Task { let value = await preparation.value; finished = true; return value }
        var ticks: [Double] = []
        let start = DispatchTime.now().uptimeNanoseconds
        while !finished {
            ticks.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            try await Task.sleep(for: .milliseconds(5))
        }
        let result = await completion.value
        #expect(!result.0)
        #expect(result.1.count == names.count && result.1 == result.2)
        #expect(!ticks.isEmpty)
        #expect(zip(ticks, ticks.dropFirst()).allSatisfy { $1 - $0 < 100 })
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkAppearanceModeResponse")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["scope": "真实512缩略图后台解码与主Actor心跳；缓存冷暖取决于同进程先前渲染", "preparationMilliseconds": result.3,
            "builtOnMainThread": result.0, "matchingCachedImageCount": result.1.count, "mainActorTickMilliseconds": ticks], options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("thumbnail-response.json"))
    }

}

@MainActor private final class AppearanceModeNativeState: ObservableObject {
    @Published var selection = BrewAppearanceMode.preset
    var frame = CGRect.zero
}

private struct AppearanceModeNativeProbe: View {
    @ObservedObject var appearance: AppearanceSettings
    @ObservedObject var state: AppearanceModeNativeState
    var body: some View {
        BrewSegmentedControl(title: L10n.text("style.title"), selection: $state.selection, options: [
            .init(value: .custom, title: L10n.text("style.custom.title")),
            .init(value: .preset, title: L10n.text("style.preset.title")),
        ], showsLabel: false)
            .frame(maxWidth: .infinity).transaction { $0.animation = nil }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("appearance-mode-probe")) } action: { state.frame = $0 }
            .padding(16).frame(width: 640, height: 80, alignment: .topLeading)
            .coordinateSpace(name: "appearance-mode-probe")
            .background(appearance.palette.canvas)
            .environment(\.brewVisualStyleOverride, appearance.style)
            .environment(\.brewPaletteOverride, appearance.palette)
            .environment(\.colorScheme, appearance.palette.scheme)
    }
}
