import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewArtDecoToggleTests {
    @Test func offRemainsCoolAndMatteEvenDuringHoverAndPressWhileOnRevealsAContinuousWarmOpening() throws {
        let canvas = try #require(NSColor(BrewVisualStyle.artDeco.palette().canvas).usingColorSpace(.sRGB))
        for hovered in [false, true] {
            for pressed in [false, true] {
                let off = try render(progress: 0, hovered: hovered, pressed: pressed)
                var brightest = 0.0, warm = 0
                for y in 0 ..< off.pixelsHigh {
                    for x in 0 ..< off.pixelsWide {
                        let color = try color(off, x: x, y: y)
                        guard color.alphaComponent > 0.05 else { continue }
                        if isWarm(color) { warm += 1 }
                        let visible = luminance(color) * color.alphaComponent + luminance(canvas) * (1 - color.alphaComponent)
                        brightest = max(brightest, visible)
                    }
                }
                #expect(warm == 0 && brightest < 0.48, Comment(rawValue: "hover=\(hovered), pressed=\(pressed), luminance=\(brightest)"))
            }
        }
        let off = try render(progress: 0), on = try render(progress: 1)
        for y in [9, 12, 15] {
            for x in 7 ... 18 { #expect(try isWarm(color(on, x: x * 4, y: y * 4))) }
        }
        #expect(try luminance(color(on, x: 31 * 4, y: 9 * 4)) > luminance(color(off, x: 31 * 4, y: 9 * 4)) + 0.45)
        #expect(try luminance(color(on, x: 10 * 4, y: 12 * 4)) > luminance(color(off, x: 10 * 4, y: 12 * 4)) + 0.25)
    }

    @Test func allSeventeenTransitionPhasesStayInTheOriginalBoundsAndDisabledHoverDoesNotChangeTheObject() throws {
        var hashes = Set<Data>()
        for index in 0 ... 16 {
            let image = try render(progress: Double(index) / 16)
            #expect(image.pixelsWide == 176 && image.pixelsHigh == 96)
            hashes.insert(Data(SHA256.hash(data: try #require(image.representation(using: .png, properties: [:])))))
            for y in 0 ..< image.pixelsHigh {
                for x in 0 ..< image.pixelsWide where x == 0 || y == 0 || x == image.pixelsWide - 1 || y == image.pixelsHigh - 1 {
                    #expect(try color(image, x: x, y: y).alphaComponent == 0)
                }
            }
        }
        #expect(hashes.count == 17)
        let neutral = try render(progress: 0.5, enabled: false)
        let interaction = try render(progress: 0.5, hovered: true, pressed: true, enabled: false)
        #expect(neutral.representation(using: .png, properties: [:]) == interaction.representation(using: .png, properties: [:]))
    }

    @Test func nativeGalleryShowsActualSizeAndEnlargedOffOnAndInteractionStates() throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let palette = BrewVisualStyle.artDeco.palette()
        let phases = [0.0, 0.25, 0.5, 0.75, 1.0, 0, 1, 0, 1]
        let labels = ["OFF", "0.25", "0.5", "0.75", "ON", "OFF hover", "ON hover", "OFF press", "ON press"]
        let content = HStack(alignment: .top, spacing: 14) {
            ForEach(phases.indices, id: \.self) { index in
                VStack(spacing: 6) {
                    BrewDecorativeToggle(style: .artDeco, progress: phases[index], palette: palette,
                        hovered: index == 5 || index == 6, enabled: true, pressed: index == 7 || index == 8).frame(width: 44, height: 24)
                    Text(labels[index]).font(.system(size: 9))
                }
            }
        }.padding(16).foregroundStyle(palette.color).background(palette.canvas)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkArtDecoToggleReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 600, height: 80), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = CGRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        for scale in [1, 4] {
            let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * Double(scale))),
                pixelsHigh: Int(ceil(size.height * Double(scale))), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            image.size = size; host.cacheDisplay(in: host.bounds, to: image)
            try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("art-deco-" + String(scale) + "x.png"))
        }
        #expect(!window.isVisible && !window.isKeyWindow)
        print("摩登开关关闭无光与开启光槽原生图：" + directory.path)
    }

    private func render(progress: Double, hovered: Bool = false, pressed: Bool = false, enabled: Bool = true) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: BrewDecorativeToggle(style: .artDeco, progress: progress, palette: BrewVisualStyle.artDeco.palette(),
            hovered: hovered, enabled: enabled, pressed: pressed).frame(width: 44, height: 24))
        renderer.scale = 4
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func color(_ image: NSBitmapImageRep, x: Int, y: Int) throws -> NSColor {
        try #require(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
    }

    private func isWarm(_ color: NSColor) -> Bool {
        color.redComponent > color.blueComponent + 0.08 && color.redComponent > color.greenComponent + 0.035
    }

    private func luminance(_ color: NSColor) -> Double {
        color.redComponent * 0.2126 + color.greenComponent * 0.7152 + color.blueComponent * 0.0722
    }
}
