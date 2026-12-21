import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewGothicToggleTests {
    @Test func thickGlazingKeepsDirectionalOpeningsAcrossContinuousPhases() throws {
        let directory = try reviewDirectory()
        var previous: [UInt8]?
        var signatures = Set<Data>()
        var rows: [[String: Any]] = []
        var warmSides: [(Int, Int)] = []
        var luminance: [Double] = []
        for step in 0 ... 16 {
            let phase = Double(step) / 16
            let image = try render(phase: phase, scale: 4)
            #expect(image.width == 176 && image.height == 96)
            let data = try png(image)
            #expect(signatures.insert(Data(SHA256.hash(data: data))).inserted)
            let bitmap = NSBitmapImageRep(cgImage: image)
            let current = try pixels(image)
            var leftWarm = 0, rightWarm = 0
            var light = 0.0, lightSamples = 0
            for y in 8 ..< 88 {
                for x in 4 ..< 172 {
                    let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    if color.alphaComponent > 0.9 {
                        light += color.redComponent * 0.2126 + color.greenComponent * 0.7152 + color.blueComponent * 0.0722
                        lightSamples += 1
                    }
                    if color.alphaComponent > 0.9, color.redComponent > 0.7, color.greenComponent > 0.55, color.blueComponent < 0.75 {
                        if x < 88 { leftWarm += 1 } else { rightWarm += 1 }
                    }
                }
            }
            warmSides.append((leftWarm, rightWarm))
            luminance.append(light / Double(max(1, lightSamples)))
            var difference = 0.0
            if let previous {
                var sum = 0
                for index in current.indices where index % 4 != 3 {
                    sum += abs(Int(current[index]) - Int(previous[index]))
                }
                difference = Double(sum) / Double(image.width * image.height * 3 * 255)
            }
            #expect(difference < 0.08)
            for (x, y) in [(0, 0), (175, 0), (0, 95), (175, 95)] {
                #expect(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent < 0.01)
            }
            rows.append(["progress": phase, "leftWarmPixels": leftWarm, "rightWarmPixels": rightWarm,
                         "previousFrameMeanRGBDifference": difference, "meanLuminance": luminance.last!])
            try data.write(to: directory.appendingPathComponent("gothic-glass-motion-step-\(step)-4x.png"))
            previous = current
        }
        #expect(warmSides[0].0 + warmSides[0].1 < (warmSides[16].0 + warmSides[16].1) / 4)
        #expect(warmSides[16].1 > warmSides[16].0 + 100)
        #expect(luminance[16] > luminance[0] + 0.18)
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("gothic-glass-motion.json"))
    }

    @Test func glassHasInteriorColorDepthAndDisabledFeedbackStaysStill() throws {
        let image = try render(phase: 1, scale: 4)
        let bitmap = NSBitmapImageRep(cgImage: image)
        var colors = Set<Int>()
        var bluePixels = 0, violetPixels = 0
        for y in 32 ..< 83 {
            for x in 12 ..< 75 {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                guard color.alphaComponent > 0.9 else { continue }
                let r = Int(color.redComponent * 15), g = Int(color.greenComponent * 15), b = Int(color.blueComponent * 15)
                colors.insert(r * 256 + g * 16 + b)
                if color.blueComponent > color.redComponent * 1.6 && color.blueComponent > color.greenComponent * 1.2 { bluePixels += 1 }
                if color.blueComponent > color.greenComponent * 1.35 && color.redComponent > color.greenComponent * 1.15 { violetPixels += 1 }
            }
        }
        #expect(colors.count > 80)
        #expect(bluePixels > 250 && violetPixels > 100)
        let disabled = try pixels(render(phase: 1, scale: 4, enabled: false))
        #expect(try pixels(render(phase: 1, scale: 4, hovered: true, enabled: false, pressed: true)) == disabled)
        #expect(try pixels(render(phase: -1, scale: 4)) == pixels(render(phase: 0, scale: 4)))
        #expect(try pixels(render(phase: 2, scale: 4)) == pixels(render(phase: 1, scale: 4)))
        #expect(try pixels(render(phase: 1, scale: 4, hovered: true)) != pixels(render(phase: 1, scale: 4)))
        #expect(try pixels(render(phase: 1, scale: 4, pressed: true)) != pixels(render(phase: 1, scale: 4)))
    }

    @Test func openLeftCasementShowsColdMoonlightAndOpenRightShowsWarmMorningLight() throws {
        let off = NSBitmapImageRep(cgImage: try render(phase: 0, scale: 4))
        let on = NSBitmapImageRep(cgImage: try render(phase: 1, scale: 4))
        var moonPixels = 0, coldPixels = 0, morningPixels = 0
        var nightLuminance = 0.0, nightSamples = 0
        for y in 20 ..< 80 {
            for x in 28 ..< 76 {
                let color = try #require(off.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                guard color.alphaComponent > 0.9 else { continue }
                nightLuminance += color.redComponent * 0.2126 + color.greenComponent * 0.7152 + color.blueComponent * 0.0722
                nightSamples += 1
                if color.blueComponent > color.redComponent + 0.14 && color.greenComponent > color.redComponent + 0.05 { coldPixels += 1 }
                if color.redComponent > 0.7 && color.greenComponent > 0.8 && color.blueComponent > 0.9 { moonPixels += 1 }
            }
        }
        for y in 32 ..< 80 {
            for x in 112 ..< 152 {
                let color = try #require(on.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                if color.alphaComponent > 0.9 && color.redComponent > color.blueComponent + 0.12 && color.greenComponent > color.blueComponent + 0.06 { morningPixels += 1 }
            }
        }
        #expect(nightSamples > 2000 && nightLuminance / Double(nightSamples) > 0.2)
        #expect(coldPixels > 1800 && moonPixels > 20)
        #expect(morningPixels > 1500)
    }

    @Test func actualPointSizeAndMagnifiedReviewUseTheSameArtwork() throws {
        let directory = try reviewDirectory()
        let phases = [0.0, 1.0 / 6, 1.0 / 3, 0.5, 2.0 / 3, 5.0 / 6, 1.0]
        let gallery = VStack(alignment: .leading, spacing: 16) {
            Text("哥特琉璃窗 · 左窗冷月夜 / 右窗暖晨光").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 14) {
                ForEach(Array(phases.enumerated()), id: \.offset) { index, phase in
                    VStack(spacing: 6) {
                        BrewGothicToggle(progress: phase, palette: BrewVisualStyle.gothic.palette(), hovered: false, enabled: true)
                        Text(index == 0 ? "关闭" : index == 6 ? "开启" : String(format: "%.2f", phase)).font(.system(size: 10))
                    }
                }
            }
            HStack(spacing: 14) {
                ForEach(0 ..< 6) { index in
                    VStack(spacing: 6) {
                        BrewGothicToggle(progress: index == 0 || index == 2 ? 0 : 1, palette: BrewVisualStyle.gothic.palette(),
                            hovered: index == 2 || index == 3, enabled: index != 5, pressed: index == 4)
                            .opacity(index == 5 ? 0.4 : 1)
                        Text(["关闭", "开启", "关悬停", "开悬停", "按下", "禁用"][index]).font(.system(size: 10))
                    }
                }
            }
        }.padding(18).background(BrewVisualStyle.gothic.palette().canvas)
            .foregroundStyle(BrewVisualStyle.gothic.palette().color)
        for scale in [1, 4] {
            let image = try native(gallery, scale: scale)
            try png(image).write(to: directory.appendingPathComponent("gothic-glass-states-\(scale)x.png"))
            for (index, phase) in phases.enumerated() {
                try png(render(phase: phase, scale: Double(scale))).write(to: directory.appendingPathComponent("gothic-glass-review-phase-\(index)-\(scale)x.png"))
            }
        }
        print("哥特厚玻璃开关实尺寸及放大图：" + directory.path)
    }

    private func render(phase: Double, scale: Double, hovered: Bool = false, enabled: Bool = true, pressed: Bool = false) throws -> CGImage {
        let renderer = ImageRenderer(content: BrewGothicToggle(progress: phase, palette: BrewVisualStyle.gothic.palette(),
            hovered: hovered, enabled: enabled, pressed: pressed))
        renderer.scale = scale; renderer.isOpaque = false
        return try #require(renderer.cgImage)
    }

    private func pixels(_ image: CGImage) throws -> [UInt8] {
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Array(UnsafeBufferPointer(start: try #require(context.data?.assumingMemoryBound(to: UInt8.self)), count: image.width * image.height * 4))
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }

    private func native<V: View>(_ content: V, scale: Int) throws -> CGImage {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 220), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .darkAqua); window.contentView = host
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

    private func reviewDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGothicGlassToggleReview")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
