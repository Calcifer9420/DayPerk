import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewWesternToggleTests {
    @Test func wornBuckleMovesContinuouslyAndKeepsItsMutedPaletteAndBounds() throws {
        var signatures = Set<Data>()
        for step in 0 ... 16 {
            let image = try isolated(progress: Double(step) / 16)
            let pixels = try #require(image.dataProvider?.data) as Data
            signatures.insert(Data(SHA256.hash(data: pixels)))
            let bitmap = NSBitmapImageRep(cgImage: image)
            #expect(bitmap.pixelsWide == 176 && bitmap.pixelsHigh == 96)
            var brightYellow = 0
            for y in 0 ..< bitmap.pixelsHigh {
                for x in 0 ..< bitmap.pixelsWide {
                    let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    if x == 0 || x == 175 || y == 0 || y == 95 { #expect(color.alphaComponent < 0.01) }
                    if color.alphaComponent > 0.9 && color.redComponent > 0.82 && color.greenComponent > 0.68 && color.blueComponent < 0.3 { brightYellow += 1 }
                }
            }
            #expect(brightYellow == 0)
        }
        #expect(signatures.count == 17)
        let disabled = try isolated(progress: 0.5, hovered: true, enabled: false, pressed: true)
        let ordinary = try isolated(progress: 0.5, enabled: false)
        #expect(try #require(disabled.dataProvider?.data) as Data == #require(ordinary.dataProvider?.data) as Data)
        let invalid = try isolated(progress: .nan)
        #expect(try #require(invalid.dataProvider?.data) as Data == #require(isolated(progress: 0).dataProvider?.data) as Data)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func westernBuckleRendersAtNativeSizeBesideItsActualArtworkWithoutWritingSettings() throws {
        let preferences = UserDataStore.shared.dictionaryRepresentation()
        let appearance = AppearanceSettings.shared
        let style = appearance.style, theme = appearance.theme, background = appearance.background
        let palette = BrewVisualStyle.western.palette()
        let photograph = try #require(BrewCollectionPainting.painting(named: "WesternFrontierTown", tone: .original, pixelSize: 1024))
        _ = BrewCollectionPainting.painting(named: "WesternFrontierTown", tone: .lightReading, pixelSize: 1024)
        let gallery = VStack(alignment: .leading, spacing: 18) {
            Text("西部牛仔 · 44×24 pt").font(.headline)
            HStack(spacing: 16) {
                ForEach(0 ..< 5) { index in
                    VStack(spacing: 8) {
                        BrewWesternCraftToggle(progress: Double(index) / 4, palette: palette, hovered: false, enabled: true)
                        Text(Double(index).formatted()).font(.caption)
                    }
                }
            }
            HStack(spacing: 18) {
                Text(L10n.text("ui.caffeine_keep_awake.06a5f5a3")).font(.headline)
                Spacer()
                BrewWesternCraftToggle(progress: 0, palette: palette, hovered: false, enabled: true)
                BrewWesternCraftToggle(progress: 1, palette: palette, hovered: false, enabled: true)
            }.padding(18).background(BrewDashboardSurface(appearance: appearance))
            HStack(spacing: 24) {
                BrewWesternCraftToggle(progress: 0, palette: palette, hovered: false, enabled: true).scaleEffect(4).frame(width: 176, height: 96)
                BrewWesternCraftToggle(progress: 1, palette: palette, hovered: false, enabled: true).scaleEffect(4).frame(width: 176, height: 96)
            }.padding(.vertical, 8)
        }.padding(24).frame(width: 560).foregroundStyle(palette.color).fontDesign(.serif)
            .background {
                Image(nsImage: photograph).resizable().scaledToFill().opacity(0.23)
                    .background(palette.canvas).clipped()
            }.clipped()
            .environment(\.brewVisualStyleOverride, .western).environment(\.brewPaletteOverride, palette)
            .environment(\.colorScheme, palette.scheme).environment(\.brewArtworkPixelSize, 1024)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkWesternToggleReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            let image = try native(gallery, scale: scale)
            try png(image).write(to: directory.appendingPathComponent("western-context-\(scale)x.png"))
        }
        let panel = BrewStylePreviewPanel(style: .western, session: .constant(BrewStylePreviewSession()))
            .environment(\.brewVisualStyleOverride, .western).environment(\.brewPaletteOverride, palette)
            .environment(\.colorScheme, palette.scheme).environment(\.brewArtworkPixelSize, 1024)
            .preferredColorScheme(palette.scheme).tint(palette.color).fontDesign(.serif)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle())
        try png(native(panel, scale: 2)).write(to: directory.appendingPathComponent("western-preview-panel.png"))
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: preferences))
        #expect(appearance.style == style && appearance.theme == theme && appearance.background == background)
        print("西部开关原生同框图：" + directory.path)
    }

    private func isolated(progress: Double, hovered: Bool = false, enabled: Bool = true, pressed: Bool = false) throws -> CGImage {
        let renderer = ImageRenderer(content: BrewWesternCraftToggle(progress: progress, palette: BrewVisualStyle.western.palette(), hovered: hovered, enabled: enabled, pressed: pressed))
        renderer.scale = 4
        return try #require(renderer.cgImage)
    }

    private func native<V: View>(_ content: V, scale: Int) throws -> CGImage {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 700), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .aqua); window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * Double(scale))), pixelsHigh: Int(ceil(size.height * Double(scale))),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow && !window.isMainWindow)
        return try #require(bitmap.cgImage)
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }
}
