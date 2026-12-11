import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewSemanticToggleTests {
    @Test func porcelainStonesHaveBlackOffWhiteOnAndSoftHighlightsWithoutSliding() throws {
        let off = try render(.porcelain, progress: 0), on = try render(.porcelain, progress: 1)
        let black = try measure(off) { max($0.redComponent, $0.greenComponent, $0.blueComponent) < 0.22 }
        let white = try measure(on) { min($0.redComponent, $0.greenComponent, $0.blueComponent) > 0.80 }
        #expect(black.count > 2000 && white.count > 2000)
        #expect(white.luminance > black.luminance + 0.65)
        let offFootprint = try measure(off) { _ in true }, onFootprint = try measure(on) { _ in true }
        #expect(abs(offFootprint.x - onFootprint.x) < 0.5)
        func luminance(_ image: NSBitmapImageRep, _ x: Int, _ y: Int) throws -> Double {
            let c = try #require(image.colorAt(x: x * 4, y: y * 4)?.usingColorSpace(.sRGB))
            return Double(c.redComponent * 0.2126 + c.greenComponent * 0.7152 + c.blueComponent * 0.0722)
        }
        for image in [off, on] {
            #expect(try luminance(image, 18, 6) > luminance(image, 29, 17) + 0.08)
            for x in [3, 40] { #expect(try #require(image.colorAt(x: x * 4, y: 12 * 4)).alphaComponent < 0.02) }
        }
        #expect(try luminance(off, 22, 12) < 0.20)
        #expect(try luminance(on, 22, 12) > 0.80)
    }

    @Test func bauhausToggleUsesPositionAndColorToDistinguishItsState() throws {
        let bauhausOff = try render(.bauhaus, progress: 0), bauhausOn = try render(.bauhaus, progress: 1)
        let dark = try measure(bauhausOff) { (0.15 ... 0.4).contains($0.redComponent) && (0.15 ... 0.4).contains($0.greenComponent) && (0.15 ... 0.4).contains($0.blueComponent) }
        let red = try measure(bauhausOn) { $0.redComponent > 0.65 && $0.greenComponent < 0.4 && $0.blueComponent < 0.35 }
        #expect(dark.count > 100 && red.count > 100)
        #expect(red.x - dark.x > 64)
        #expect(red.luminance > dark.luminance + 0.06)
    }

    @Test func artDecoRockerRevealsAContinuousWarmOpeningAndAMovingMetalFace() throws {
        let off = try render(.artDeco, progress: 0), on = try render(.artDeco, progress: 1)
        func luminance(_ image: NSBitmapImageRep, x: Int, y: Int) throws -> Double {
            let color = try #require(image.colorAt(x: x * 4, y: y * 4)?.usingColorSpace(.sRGB))
            return Double(color.redComponent * 0.2126 + color.greenComponent * 0.7152 + color.blueComponent * 0.0722)
        }
        #expect(try luminance(on, x: 30, y: 8) > luminance(off, x: 30, y: 8) + 0.4)
        #expect(try luminance(on, x: 8, y: 11) > luminance(off, x: 8, y: 11) + 0.2)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func fourStatefulThemesRenderTheirNativeAndEnlargedInteractionStatesWithoutWrites() throws {
        let snapshot = UserDataStore.shared.dictionaryRepresentation()
        let appearance = AppearanceSettings.shared
        let savedStyle = appearance.style, savedTheme = appearance.theme, savedBackground = appearance.background
        let styles: [BrewVisualStyle] = [.ink, .porcelain, .artDeco, .bauhaus]
        let content = VStack(spacing: 12) {
            ForEach(styles) { style in
                let palette = style.palette()
                VStack(alignment: .leading, spacing: 10) {
                    Text(style.title).font(.headline)
                    HStack(spacing: 14) {
                        ForEach(0 ..< 8) { index in
                            VStack(spacing: 7) {
                                BrewToggleIndicator(progress: index < 5 ? Double(index) / 4 : 1, style: style, palette: palette,
                                    hovered: index == 5, enabled: index != 7)
                                    .environment(\.brewTogglePressed, index == 6).opacity(index == 7 ? 0.4 : 1)
                                Text(index < 5 ? (Double(index) / 4).formatted() : index == 5 ? "悬停" : index == 6 ? "按下" : "禁用").font(.system(size: 10))
                            }
                        }
                    }
                }.padding(16).frame(width: 510, alignment: .leading).foregroundStyle(palette.color).background(palette.canvas)
                    .environment(\.colorScheme, palette.scheme).environment(\.brewPaletteOverride, palette).environment(\.brewVisualStyleOverride, style)
            }
        }.padding(12).background(Color.gray.opacity(0.14))
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 550, height: 450), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .aqua); window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSemanticToggleReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * Double(scale)), pixelsHigh: Int(size.height * Double(scale)),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("semantic-native-\(scale)x.png"))
        }
        #expect(!window.isVisible && !window.isKeyWindow && !window.isMainWindow)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: snapshot))
        #expect(appearance.style == savedStyle && appearance.theme == savedTheme && appearance.background == savedBackground)
        print("四套开关原生状态图：" + directory.path)
    }

    private func render(_ style: BrewVisualStyle, progress: Double) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: BrewToggleIndicator(progress: progress, style: style, palette: style.palette()))
        renderer.scale = 4
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func measure(_ bitmap: NSBitmapImageRep, where matches: (NSColor) -> Bool) throws -> (count: Int, x: Double, luminance: Double) {
        var count = 0, x = 0.0, luminance = 0.0
        for row in 0 ..< bitmap.pixelsHigh {
            for column in 0 ..< bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB))
                guard color.alphaComponent > 0.98 && matches(color) else { continue }
                count += 1; x += Double(column)
                luminance += Double(color.redComponent * 0.2126 + color.greenComponent * 0.7152 + color.blueComponent * 0.0722)
            }
        }
        try #require(count > 0)
        return (count, x / Double(count), luminance / Double(count))
    }
}
