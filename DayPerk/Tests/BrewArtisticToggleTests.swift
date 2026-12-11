import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewArtisticToggleTests {
    @Test func paperFanHasTransparentSurroundingsAndOpensContinuouslyWithoutABackingPanel() throws {
        var visibleCounts: [Int] = []
        for step in 0 ... 16 {
            let renderer = ImageRenderer(content: BrewArtisticToggle(style: .ukiyoe, progress: Double(step) / 16, palette: BrewVisualStyle.ukiyoe.palette(), hovered: false, enabled: true))
            renderer.scale = 4; renderer.isOpaque = false
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            var visible = 0
            var minX = 176, maxX = -1
            for y in 0 ..< 96 {
                for x in 0 ..< 176 {
                    let alpha = try #require(bitmap.colorAt(x: x, y: y)).alphaComponent
                    if alpha > 0.5 { visible += 1; minX = min(minX, x); maxX = max(maxX, x) }
                    if x < 16 || y < 6 || y > 91 { #expect(alpha < 0.01) }
                }
            }
            visibleCounts.append(visible)
            #expect(abs(Double(minX + maxX) / 2 - 87.5) <= 1)
            #expect(try #require(bitmap.colorAt(x: 88, y: 84)).alphaComponent > 0.95)
        }
        #expect(visibleCounts[0] > 100)
        #expect(visibleCounts[16] > visibleCounts[0] * 4)
        for pair in zip(visibleCounts, visibleCounts.dropFirst()) { #expect(pair.1 > pair.0) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkArtisticToggleReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let gallery = VStack(alignment: .leading, spacing: 12) {
            Text("浮世绘 · 扇轴固定 / 仅张合").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 12) {
                ForEach(0 ..< 9) { step in
                    VStack(spacing: 6) {
                        BrewArtisticToggle(style: .ukiyoe, progress: Double(step) / 8, palette: BrewVisualStyle.ukiyoe.palette(), hovered: false, enabled: true)
                        Text(step == 0 ? "关闭" : step == 8 ? "开启" : String(format: "%.2f", Double(step) / 8)).font(.system(size: 10))
                    }
                }
            }
        }.padding(12).background(BrewVisualStyle.ukiyoe.palette().canvas).foregroundStyle(BrewVisualStyle.ukiyoe.palette().color)
        for scale in [1, 4] {
            let image = try native(gallery, scale: scale)
            try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("ukiyoe-fan-only-\(scale)x.png"))
        }
        print("无底框扇面开合：" + directory.path)
    }

    @Test func cloudsWindowsAndPaperFansChangeContinuouslyWithoutChangingTheirSize() throws {
        let phases = [0.0, 0.16, 0.33, 0.5, 0.66, 0.83, 1.0]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkArtisticToggleReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in [BrewVisualStyle.postImpressionism, .gothic, .ukiyoe] {
            var signatures = Set<Data>()
            for (index, phase) in phases.enumerated() {
                let control = BrewArtisticToggle(style: style, progress: phase, palette: style.palette(), hovered: false, enabled: true)
                let renderer = ImageRenderer(content: control)
                renderer.scale = 6
                let image = try #require(renderer.cgImage)
                #expect(image.width == 264 && image.height == 144)
                let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                #expect(signatures.insert(Data(SHA256.hash(data: data))).inserted)
                try data.write(to: directory.appendingPathComponent(style.rawValue + "-phase-\(index).png"))
            }
            let gallery = HStack(spacing: 10) {
                ForEach(Array(phases.enumerated()), id: \.offset) { item in
                    BrewArtisticToggle(style: style, progress: item.element, palette: style.palette(), hovered: false, enabled: true)
                }
            }.padding(12).background(style.palette().canvas)
            let renderer = ImageRenderer(content: gallery); renderer.scale = 3
            let image = try #require(renderer.cgImage)
            try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent(style.rawValue + "-phases.png"))
        }
        print("艺术器物开关七相位：" + directory.path)
    }

    private func native<V: View>(_ content: V, scale: Int) throws -> CGImage {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 220), styleMask: [.borderless], backing: .buffered, defer: false)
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
}
