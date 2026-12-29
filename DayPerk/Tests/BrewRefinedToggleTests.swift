import AppKit
import CryptoKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewRefinedToggleTests {
    private let styles: [BrewVisualStyle] = [.postImpressionism, .gothic, .western]

    @Test func independentArtworkKeepsOriginalDimensionsAndTransparentCorners() throws {
        for (name, width, height, opaqueX) in [("PostImpressionCloud", 1774, 887, 887), ("PostImpressionSun", 1254, 1254, 627), ("PostImpressionMoon", 1254, 1254, 250)] {
            let artwork = try #require(NSImage(named: name))
            let image = try #require(artwork.cgImage(forProposedRect: nil, context: nil, hints: nil))
            #expect(image.width == width && image.height == height)
            let bitmap = NSBitmapImageRep(cgImage: image)
            for (x, y) in [(0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)] {
                #expect(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent < 0.01)
            }
            #expect(try #require(bitmap.colorAt(x: opaqueX, y: height / 2)).alphaComponent > 0.9)
        }
    }

    @Test func daylightBrightensTheSceneWhileSunAndMoonRemainDistinct() throws {
        var luminance: [Double] = [], suns: [Int] = [], moons: [Int] = []
        for phase in [0.0, 1.0] {
            let renderer = ImageRenderer(content: BrewToggleIndicator(progress: phase, style: .postImpressionism, palette: BrewVisualStyle.postImpressionism.palette()))
            renderer.scale = 4; renderer.isOpaque = false
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            var light = 0.0, count = 0, sun = 0, moon = 0
            for y in 0 ..< image.height {
                for x in 0 ..< image.width {
                    let c = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    guard c.alphaComponent > 0.9 else { continue }
                    light += 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
                    count += 1
                    if (8 ..< 56).contains(x), (8 ..< 36).contains(y), c.redComponent > 0.65, c.greenComponent > 0.4, c.blueComponent < 0.65 { sun += 1 }
                    if (120 ..< 172).contains(x), (8 ..< 36).contains(y), c.redComponent > 0.65, c.greenComponent > 0.6, c.blueComponent > 0.65 { moon += 1 }
                }
            }
            luminance.append(light / Double(max(1, count))); suns.append(sun); moons.append(moon)
        }
        #expect(luminance[1] > luminance[0] + 0.2)
        #expect(suns[1] > suns[0] + 40)
        #expect(moons[0] > moons[1] + 40)
    }

    @Test func independentCloudBrassBuckleAndCasementsKeepDirectionalStatesAcrossMotion() throws {
        for style in styles {
            var positions: [Double] = [], leftWarm: [Int] = [], rightWarm: [Int] = [], signatures = Set<Data>()
            var previousPixels: [Double]?
            for step in 0 ... 16 {
                let renderer = ImageRenderer(content: BrewToggleIndicator(progress: Double(step) / 16, style: style, palette: style.palette()))
                renderer.scale = 4; renderer.isOpaque = false
                let image = try #require(renderer.cgImage)
                #expect(image.width == 176 && image.height == 96)
                let bitmap = NSBitmapImageRep(cgImage: image)
                signatures.insert(Data(SHA256.hash(data: try #require(bitmap.representation(using: .png, properties: [:])))))
                var sumX = 0.0, count = 0, left = 0, right = 0
                var pixels: [Double] = []
                for y in 0 ..< 96 {
                    for x in 0 ..< 176 {
                        let c = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        if style == .postImpressionism { pixels += [c.redComponent, c.greenComponent, c.blueComponent] }
                        guard c.alphaComponent > 0.9 else { continue }
                        let metal = style == .western && (y < 20 || y > 76) && c.redComponent > 0.4 && c.greenComponent > 0.3 && c.greenComponent - c.blueComponent > 0.12
                        if metal { sumX += Double(x); count += 1 }
                        if style == .gothic && c.redComponent > 0.7 && c.greenComponent > 0.55 && c.blueComponent < 0.75 {
                            if x < 88 { left += 1 } else { right += 1 }
                        }
                    }
                }
                if style == .postImpressionism {
                    if let previousPixels {
                        let difference = zip(pixels, previousPixels).reduce(0.0) { $0 + abs($1.0 - $1.1) } / Double(pixels.count)
                        #expect(difference < 0.08)
                    }
                    previousPixels = pixels
                }
                if style == .western {
                    #expect(count > 30)
                    positions.append(sumX / Double(max(1, count)) / 4)
                }
                leftWarm.append(left); rightWarm.append(right)
                for (x, y) in [(0, 0), (175, 0), (0, 95), (175, 95)] {
                    #expect(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent < 0.01)
                }
            }
            #expect(signatures.count >= 14)
            if style == .gothic {
                #expect(leftWarm[0] + rightWarm[0] < (leftWarm[16] + rightWarm[16]) / 4)
                #expect(rightWarm[16] > leftWarm[16] + 100)
            } else if style == .western {
                for pair in zip(positions, positions.dropFirst()) { #expect(pair.1 >= pair.0 - 0.2) }
                #expect(positions[16] - positions[0] > 19)
            }
        }
    }

    @Test func nativeRefinedControlsShowActualSizeAndInteractionStates() async throws {
        let gallery = VStack(spacing: 12) {
            ForEach(styles) { style in
                HStack(spacing: 12) {
                    Text(style.title).font(.system(size: 13)).frame(width: 92, alignment: .leading)
                    ForEach(0 ..< 8) { index in
                        BrewToggleIndicator(progress: index < 5 ? Double(index) / 4 : 1, style: style, palette: style.palette(),
                            hovered: index == 5, enabled: index != 7)
                            .environment(\.brewTogglePressed, index == 6).opacity(index == 7 ? 0.4 : 1)
                    }
                }.padding(12).background(style.palette().canvas).foregroundStyle(style.palette().color)
            }
        }.padding(12).frame(width: 600, height: 210).background(.white)
        let host = NSHostingView(rootView: gallery)
        host.sizingOptions = []; host.wantsLayer = true
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 600, height: 210),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkDayNightToggleReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            let context = try #require(CGContext(data: nil, width: 600 * scale, height: 210 * scale, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: 0, y: CGFloat(210 * scale)); context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
            try #require(host.layer).render(in: context)
            let bitmap = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("refined-native-states-\(scale)x.png"))
        }
        print("厚涂云昼夜原生开关：" + directory.path)
    }
}
