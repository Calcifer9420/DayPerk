import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewDecorativeToggleTests {
    private let styles: [BrewVisualStyle] = [.anime, .artDeco, .bauhaus, .cubism, .persian]

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func decorativeObjectsStayInsideTheirBoundsAndMoveAcrossIntermediatePhases() throws {
        for style in styles {
            let states = try [0.0, 0.25, 0.5, 0.75, 1.0].map { phase in
                try render(BrewDecorativeToggle(style: style, progress: phase, palette: style.palette(), hovered: false, enabled: true)
                    .frame(width: 44, height: 24))
            }
            let data = try states.map(pixels)
            #expect(Set(data.map { Data(SHA256.hash(data: $0)) }).count == states.count, "器物没有连续相位：\(style.rawValue)")
            for image in states {
                #expect(image.width == 88 && image.height == 48)
                let values = [UInt8](try pixels(image))
                #expect(stride(from: 3, to: values.count, by: 4).filter { values[$0] > 32 }.count > 100)
                for y in 0 ..< image.height {
                    for x in 0 ..< image.width where x == 0 || y == 0 || x == image.width - 1 || y == image.height - 1 {
                        #expect(values[(y * image.width + x) * 4 + 3] == 0, "器物越过44×24边界：\(style.rawValue)")
                    }
                }
            }
            let invalid = try render(BrewDecorativeToggle(style: style, progress: .nan, palette: style.palette(), hovered: false, enabled: true)
                .frame(width: 44, height: 24))
            #expect(try pixels(invalid) == data[0])
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativePhaseStripsShowActualAndEnlargedObjectsWithoutDisabledPressEffects() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkDecorativeToggleReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in styles {
            let palette = style.palette()
            let first = try render(BrewDecorativeToggle(style: style, progress: 0.5, palette: palette, hovered: true, enabled: false, pressed: true)
                .frame(width: 44, height: 24))
            let second = try render(BrewDecorativeToggle(style: style, progress: 0.5, palette: palette, hovered: false, enabled: false)
                .frame(width: 44, height: 24))
            #expect(try pixels(first) == pixels(second))
            let view = VStack(spacing: 12) {
                Text(style.title).font(.headline)
                HStack(spacing: 12) {
                    ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { phase in
                        VStack(spacing: 6) {
                            BrewDecorativeToggle(style: style, progress: phase, palette: palette, hovered: false, enabled: true)
                                .frame(width: 44, height: 24)
                            Text(phase.formatted()).font(.caption)
                        }
                    }
                }
                HStack(spacing: 16) {
                    ForEach([0.0, 1.0], id: \.self) { phase in
                        BrewDecorativeToggle(style: style, progress: phase, palette: palette, hovered: false, enabled: true)
                            .frame(width: 44, height: 24).scaleEffect(4).frame(width: 176, height: 96)
                    }
                }
            }.padding(16).frame(width: 420).foregroundStyle(palette.color).background(palette.canvas)
                .environment(\.colorScheme, palette.scheme)
            let image = try render(view)
            let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
            try png.write(to: directory.appendingPathComponent(style.rawValue + "-phases.png"))
        }
        print("五套器物开关原生相位图：" + directory.path)
    }

    private func render<Content: View>(_ content: Content) throws -> CGImage {
        let host = NSHostingView(rootView: content.transaction { $0.disablesAnimations = true })
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 440, height: 240),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear
        window.ignoresMouseEvents = true; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        try #require(size.width.isFinite && size.height.isFinite && size.width > 0 && size.height > 0)
        window.setContentSize(size); host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * 2)),
            pixelsHigh: Int(ceil(size.height * 2)), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return try #require(bitmap.cgImage)
    }

    private func pixels(_ image: CGImage) throws -> Data {
        var data = Data(count: image.width * image.height * 4)
        try data.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return data
    }
}
