import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewCulturalControlTests {
    private let styles: [BrewVisualStyle] = [.artDeco, .persian, .porcelain]

    @Test func oilLampHasNoFireWhenOffAndAVisibleFlameAndReflectionWhenOn() throws {
        let off = try render(.persian, progress: 0), on = try render(.persian, progress: 1)
        func warmCount(_ image: CGImage, x: Range<Int>, y: Range<Int>) throws -> Int {
            let bitmap = NSBitmapImageRep(cgImage: image)
            return y.reduce(0) { count, row in
                count + x.filter { column in
                    guard let c = bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB) else { return false }
                    return c.alphaComponent > 0.5 && c.redComponent > 0.75 && c.greenComponent > 0.4 && c.blueComponent < 0.75
                }.count
            }
        }
        #expect(try warmCount(off, x: 138 ..< 172, y: 0 ..< 32) == 0)
        #expect(try warmCount(on, x: 138 ..< 172, y: 0 ..< 32) > 100)
        #expect(try warmCount(on, x: 104 ..< 136, y: 52 ..< 72) > warmCount(off, x: 104 ..< 136, y: 52 ..< 72))
    }

    @Test func allThreeControlsHaveContinuousReversiblePhasesAndNoDisabledPressEffects() throws {
        for style in styles {
            let phases = (0 ... 16).map { Double($0) / 16 }
            let frames = try phases.map { try pixels(render(style, progress: $0)) }
            #expect(Set(frames.map { Data(SHA256.hash(data: $0)) }).count == frames.count)
            for index in phases.indices {
                #expect(try equivalent(pixels(render(style, progress: phases[phases.count - 1 - index])), frames[phases.count - 1 - index]), "\(style.rawValue) reverse \(index)")
            }
            #expect(try equivalent(pixels(render(style, progress: .nan)), frames[0]), "\(style.rawValue) nan")
            #expect(try equivalent(pixels(render(style, progress: -3)), frames[0]), "\(style.rawValue) negative")
            #expect(try equivalent(pixels(render(style, progress: 9)), frames[16]))
            #expect(try equivalent(pixels(render(style, progress: 0.5, hovered: true, enabled: false, pressed: true)), pixels(render(style, progress: 0.5, enabled: false))))
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeAndEnlargedStateStripsKeepSharedRoutingAndDoNotWriteSettings() throws {
        let original = UserDataStore.shared.dictionaryRepresentation()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCulturalControlReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in styles {
            let palette = style.palette()
            let view = VStack(alignment: .leading, spacing: 10) {
                Text(style.title).font(.headline)
                HStack(spacing: 12) {
                    ForEach(0 ..< 9) { step in
                        VStack(spacing: 5) {
                            BrewToggleIndicator(progress: Double(min(step, 4)) / 4, style: style, palette: palette,
                                hovered: step == 5, enabled: step != 8).environment(\.brewTogglePressed, step == 6)
                            Text(step < 5 ? (Double(step) / 4).formatted() : step == 5 ? "悬停" : step == 6 ? "按下" : step == 7 ? "开启" : "禁用").font(.system(size: 9))
                        }
                    }
                }
            }.padding(14).foregroundStyle(palette.color).background(palette.canvas)
                .environment(\.colorScheme, palette.scheme)
            for scale in [1, 4] {
                let host = NSHostingView(rootView: view.transaction { $0.disablesAnimations = true })
                host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
                let size = host.fittingSize; host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
                let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * Double(scale))), pixelsHigh: Int(ceil(size.height * Double(scale))),
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
                bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
                try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(style.rawValue + "-" + String(scale) + "x.png"))
            }
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: original))
        print("三套文化形态开关原生导图：" + directory.path)
    }

    private func render(_ style: BrewVisualStyle, progress: Double, hovered: Bool = false, enabled: Bool = true, pressed: Bool = false) throws -> CGImage {
        let image = ImageRenderer(content: BrewCraftToggle(style: style, progress: progress, palette: style.palette(), hovered: hovered, enabled: enabled, pressed: pressed).transaction { $0.disablesAnimations = true })
        image.scale = 4
        return try #require(image.cgImage)
    }

    private func equivalent(_ first: Data, _ second: Data) -> Bool {
        guard first.count == second.count, !first.isEmpty else { return false }
        let differences = zip(first, second).map { abs(Int($0) - Int($1)) }
        return (differences.max() ?? 0) <= 1 && Double(differences.reduce(0, +)) / Double(first.count) <= 0.002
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
