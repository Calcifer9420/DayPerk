import AppKit
import Combine
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewThemeTransitionTests {
    @Test func preparedThemeSwitchesRenderWithoutReturningToAnEmptyCanvas() async throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "theme-switch-frames-\(UUID().uuidString)"))
        let appearance = AppearanceSettings(defaults: defaults,
            imageURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"))
        let host = NSHostingView(rootView: ThemeTransitionProbe(appearance: appearance))
        host.frame = CGRect(x: 0, y: 0, width: 400, height: 250)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 400, height: 250),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false; window.backgroundColor = .clear
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkThemeSwitchFrames")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var rows: [[String: Any]] = []
        var publications = 0
        let token = appearance.objectWillChange.sink { publications += 1 }
        for style in [BrewVisualStyle.cyberpunk, .anime, .cyberpunk] {
            let previous = appearance.style
            let count = publications
            let initial = try luminance(host)
            await Task.detached(priority: .userInitiated) {
                BrewStyleArtworkPreparation.prepare(style, windowPixelSize: 512, panelPixelSize: 512)
            }.value
            #expect(appearance.style == previous && publications == count)
            withAnimation(.easeInOut(duration: 0.2)) { appearance.selectStyle(style) }
            #expect(publications == count + 1)
            var samples: [Double] = []
            var elapsed: [Double] = []
            var bitmaps: [NSBitmapImageRep] = []
            let start = DispatchTime.now().uptimeNanoseconds
            for _ in 0 ..< 16 {
                host.layoutSubtreeIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let image = try #require(bitmap.cgImage)
                let luminance = try averageLuminance(image)
                samples.append(luminance)
                elapsed.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
                bitmaps.append(bitmap)
                try await Task.sleep(for: .milliseconds(16))
            }
            let settled = try #require(samples.last)
            let expectedImage = try #require(ImageRenderer(content: ThemeTransitionProbe(appearance: appearance)
                .frame(width: 400, height: 250)).cgImage)
            let expected = try averageLuminance(expectedImage)
            #expect(abs(settled - expected) < 0.025)
            #expect(samples.allSatisfy { $0.isFinite && $0 >= min(initial, expected) - 0.025 && $0 <= max(initial, expected) + 0.025 })
            if abs(expected - initial) > 0.1 {
                let direction = expected > initial ? 1.0 : -1.0
                #expect(zip([initial] + samples, samples).allSatisfy { ($1 - $0) * direction >= -0.005 })
            }
            #expect(!window.isVisible)
            for (index, bitmap) in bitmaps.enumerated() {
                try #require(bitmap.representation(using: .png, properties: [:]))
                    .write(to: directory.appendingPathComponent("\(previous.rawValue)-\(style.rawValue)-\(index).png"))
            }
            rows.append(["from": previous.rawValue, "to": style.rawValue, "publications": publications - count,
                "minimumSampleIntervalMilliseconds": 16, "elapsedMilliseconds": elapsed,
                "allFramesOpaque": true, "initialLuminance": initial, "expectedLuminance": expected, "averageLuminance": samples])
        }
        withExtendedLifetime(token) {}
        try JSONSerialization.data(withJSONObject: ["scope": "离屏NSHostingView缓存帧；不代表屏幕合成或真实鼠标点击帧", "switches": rows],
            options: [.prettyPrinted, .sortedKeys]).write(to: directory.appendingPathComponent("luminance.json"))
        print("主题切换离屏帧：" + directory.path)
    }

    @Test func rapidSwitchesKeepTheFinalThemeAndDoNotDiscardTheCustomImageEarly() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("theme-custom-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let source = directory.appendingPathComponent("source.png")
        let context = try #require(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 1, green: 0.3, blue: 0.5, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let bitmap = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: source)
        let defaults = try #require(TemporaryTestDefaults(domain: "theme-rapid-\(UUID().uuidString)"))
        let appearance = AppearanceSettings(defaults: defaults, imageURL: directory.appendingPathComponent("stored.png"))
        try appearance.importBackground(from: source)
        let host = NSHostingView(rootView: ThemeTransitionProbe(appearance: appearance))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 400, height: 250),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 400, height: 250); host.layoutSubtreeIfNeeded()
        let initial = try luminance(host)
        await Task.yield()
        withAnimation(.easeInOut(duration: 0.2)) { appearance.selectStyle(.cyberpunk) }
        host.layoutSubtreeIfNeeded()
        #expect(abs(try luminance(host) - initial) < 0.025)
        await Task.detached { BrewStyleArtworkPreparation.prepare(.anime, windowPixelSize: 512, panelPixelSize: 512) }.value
        for style in [BrewVisualStyle.anime, .cyberpunk, .anime] {
            withAnimation(.easeInOut(duration: 0.2)) { appearance.selectStyle(style) }
            host.layoutSubtreeIfNeeded()
            _ = try luminance(host)
            try await Task.sleep(for: .milliseconds(30))
        }
        for _ in 0 ..< 16 {
            host.layoutSubtreeIfNeeded()
            _ = try luminance(host)
            try await Task.sleep(for: .milliseconds(20))
        }
        let expected = try #require(ImageRenderer(content: ThemeTransitionProbe(appearance: appearance)
            .frame(width: 400, height: 250)).cgImage)
        #expect(abs(try luminance(host) - averageLuminance(expected)) < 0.025)
        #expect(appearance.style == .anime && appearance.background.enabled && appearance.backgroundImage != nil)
        #expect(!window.isVisible)
    }

    private func luminance(_ host: NSView) throws -> Double {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try averageLuminance(#require(bitmap.cgImage))
    }

    private func averageLuminance(_ image: CGImage) throws -> Double {
        let width = image.width, height = image.height
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        var sum = 0.0
        var minimumAlpha: UInt8 = 255
        for offset in stride(from: 0, to: width * height * 4, by: 4) {
            sum += 0.2126 * Double(bytes[offset]) + 0.7152 * Double(bytes[offset + 1]) + 0.0722 * Double(bytes[offset + 2])
            minimumAlpha = min(minimumAlpha, bytes[offset + 3])
        }
        #expect(minimumAlpha >= 254)
        return sum / Double(width * height * 255)
    }
}

private struct ThemeTransitionProbe: View {
    @ObservedObject var appearance: AppearanceSettings
    var body: some View {
        BrewBackground(appearance: appearance)
            .environment(\.brewArtworkPixelSize, 512)
            .environment(\.colorScheme, appearance.palette.scheme)
    }
}
