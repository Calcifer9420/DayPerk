import AppKit
import CryptoKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewCraftToggleTests {
    private let styles: [BrewVisualStyle] = [.ink, .porcelain, .western]

    @Test func craftObjectsHaveDistinctPhasesAndKeepTheirInteractionBounds() throws {
        for style in styles {
            var signatures = Set<Data>(), counts: [Int] = []
            for step in 0 ... 16 {
                let bitmap = try render(style, progress: Double(step) / 16)
                #expect(bitmap.pixelsWide == 176 && bitmap.pixelsHigh == 96)
                signatures.insert(Data(SHA256.hash(data: try #require(bitmap.representation(using: .png, properties: [:])))))
                for (x, y) in [(0, 0), (175, 0), (0, 95), (175, 95)] {
                    #expect(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent < 0.01)
                }
                var themed = 0
                for y in 0 ..< 96 {
                    for x in 0 ..< 176 {
                        let c = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        guard c.alphaComponent > 0.9 else { continue }
                        if style == .ink && max(c.redComponent, c.greenComponent, c.blueComponent) < 0.26 { themed += 1 }
                        if style == .porcelain && c.blueComponent > c.redComponent + 0.1 && c.redComponent < 0.6 { themed += 1 }
                        if style == .western && c.redComponent > c.greenComponent * 1.3 && c.redComponent - c.blueComponent > 0.17 { themed += 1 }
                    }
                }
                counts.append(themed)
            }
            #expect(signatures.count >= 14, Comment(rawValue: style.rawValue))
            let growth = try #require(counts.last) - #require(counts.first)
            if style == .ink { #expect(growth > 400, Comment(rawValue: style.rawValue)) }
        }
    }

    @Test func roundInkstoneKeepsItsPoolStillWhileInkDarkensContinuously() throws {
        let samples = [(17, 11), (22, 12), (27, 13), (21, 16)]
        var previous: [Double] = [], first: [Double] = [], footprint: [UInt8] = []
        for step in 0 ... 16 {
            let bitmap = try render(.ink, progress: Double(step) / 16)
            let values = try samples.map { x, y -> Double in
                let c = try #require(bitmap.colorAt(x: x * 4, y: y * 4)?.usingColorSpace(.sRGB))
                return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
            }
            var alpha: [UInt8] = []
            for y in 0 ..< bitmap.pixelsHigh {
                for x in 0 ..< bitmap.pixelsWide {
                    alpha.append(UInt8((try #require(bitmap.colorAt(x: x, y: y)).alphaComponent * 255).rounded()))
                }
            }
            if step == 0 { first = values; footprint = alpha }
            else {
                #expect(footprint.elementsEqual(alpha))
                for index in samples.indices {
                    #expect(values[index] <= previous[index] + 1.0 / 255)
                    #expect(previous[index] - values[index] < 0.09)
                }
            }
            previous = values
        }
        for index in samples.indices {
            #expect(first[index] - previous[index] > 0.25)
            #expect(first[index] > previous[index] * 2)
        }
    }


    @Test func routedCraftControlsProduceNativeInteractionReview() async throws {
        let gallery = VStack(spacing: 12) {
            ForEach(styles) { style in
                HStack(spacing: 12) {
                    Text(style.title).font(.system(size: 13)).frame(width: 92, alignment: .leading)
                    ForEach(0 ..< 8) { index in
                        BrewToggleIndicator(progress: index < 5 ? Double(index) / 4 : 1, style: style, palette: style.palette(),
                            hovered: index == 5, enabled: index != 7)
                            .environment(\.brewTogglePressed, index == 6)
                            .opacity(index == 7 ? 0.4 : 1)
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
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCraftToggleReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            let context = try #require(CGContext(data: nil, width: 600 * scale, height: 210 * scale, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: 0, y: CGFloat(210 * scale)); context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
            try #require(host.layer).render(in: context)
            let bitmap = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("craft-native-interactions-\(scale)x.png"))
        }
    }

    private func render(_ style: BrewVisualStyle, progress: Double) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: BrewToggleIndicator(progress: progress, style: style, palette: style.palette()))
        renderer.scale = 4; renderer.isOpaque = false
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }
}
