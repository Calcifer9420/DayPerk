import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewProgressHierarchyTests {
    private var directory: URL { FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkProgressHierarchyReview") }

    @Test func currentLapRemainsMoreVisibleThanItsCompletedBaseInEveryTheme() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let before = UserDataStore.shared.dictionaryRepresentation()
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            let empty = try await capture(track(style, fraction: 0), size: CGSize(width: 400, height: 28))
            for fraction in [-1.35, -2.3, 1.35] {
                let rendered = try await capture(track(style, fraction: fraction), size: CGSize(width: 400, height: 28))
                let left = difference(rendered, empty, from: 0.10, through: 0.25)
                let right = difference(rendered, empty, from: 0.77, through: 0.90)
                let foreground = fraction < 0 ? right : left
                let background = fraction < 0 ? left : right
                #expect(foreground > background * 1.15 + 0.008,
                        "\(style.rawValue) \(fraction): foreground=\(foreground), base=\(background)")
            }
            let content = VStack(alignment: .leading, spacing: 13) {
                Text(style.title).font(.headline)
                ForEach([0.62, -0.2, -1.35, -2.3, 1.35], id: \.self) { fraction in
                    HStack {
                        Text(fraction.formatted(.percent)).font(.caption.monospacedDigit()).frame(width: 45, alignment: .trailing)
                        track(style, fraction: fraction)
                    }
                }
            }.padding(18).frame(width: 480, height: 260).background(palette.canvas).foregroundStyle(palette.color)
            let sheet = try await capture(content, size: CGSize(width: 480, height: 260))
            try png(sheet).write(to: directory.appendingPathComponent(style.rawValue + "-progress.png"))
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("多层进度条原生截图：" + directory.path)
    }

    @Test func previewTenStateColorsAreIndependentOfTheSkinAndAppearInTheActualRing() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let before = UserDataStore.shared.dictionaryRepresentation()
        for style in BrewVisualStyle.allCases {
            let sample = BrewStylePreviewActivityView(style: style)
            let definitions = sample.definitions
            let totals = WorkStatusReport.totals(BrewStylePreviewActivityView.timeline.segments, definitions: definitions,
                                                interval: BrewStylePreviewActivityView.timeline.interval)
            #expect(definitions.count == 10 && Set(definitions.map(\.colorHex)).count == 10 && totals.count == 10)
            #expect(definitions.map(\.colorHex) == BrewStylePreviewActivityView(style: .custom).definitions.map(\.colorHex))
            let palette = style.palette()
            let view = WorkStatusDistributionView(totals: totals, definitions: definitions, calendar: BrewStylePreviewActivityView.calendar)
                .frame(width: 680, height: 450).background(palette.canvas).foregroundStyle(palette.color)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .environment(\.colorScheme, palette.scheme)
            let rendered = try await capture(view, size: CGSize(width: 680, height: 450))
            try png(rendered).write(to: directory.appendingPathComponent(style.rawValue + "-ten-state-ring.png"))
            let bitmap = NSBitmapImageRep(cgImage: rendered)
            for color in definitions.map(\.color) {
                let expected = try #require(NSColor(color).usingColorSpace(.sRGB))
                let nearest = nearestHue(bitmap, to: expected, xRange: 50 ..< 270)
                #expect(nearest < 0.085, "\(style.rawValue) 缺少环中颜色 \(expected)：\(nearest)")
            }
        }
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        let preview = try await capture(BrewStylePreviewView(style: .ink, page: .statistics), size: CGSize(width: 900, height: 740))
        try png(preview).write(to: directory.appendingPathComponent("ink-full-preview-ten-colors.png"))
        #expect(preview.width == 1800 && preview.height == 1480)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
    }

    private func track(_ style: BrewVisualStyle, fraction: Double) -> some View {
        let palette = style.palette()
        return Group {
            if style == .custom {
                RewardGoalDefaultTrack(presentation: .init(fraction: fraction, label: "", accent: palette.color))
            } else {
                BrewRewardGoalTrackDrawing(style: style, palette: palette, fraction: fraction, phase: 0.25, hovered: false)
            }
        }.frame(height: 28).background(palette.canvas).environment(\.rewardGoalReducedMotionOverride, true)
    }

    private func capture<V: View>(_ content: V, size: CGSize) async throws -> CGImage {
        let host = NSHostingView(rootView: content.transaction { $0.disablesAnimations = true })
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 4 {
            await Task.yield(); host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible)
        return try #require(bitmap.cgImage)
    }

    private func difference(_ image: CGImage, _ baseline: CGImage, from start: Double, through end: Double) -> Double {
        let a = NSBitmapImageRep(cgImage: image), b = NSBitmapImageRep(cgImage: baseline)
        var sum = 0.0, count = 0.0
        for x in Int(Double(image.width) * start) ..< Int(Double(image.width) * end) {
            for y in Int(Double(image.height) * 0.25) ..< Int(Double(image.height) * 0.75) {
                guard let first = a.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      let second = b.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                sum += abs(first.redComponent - second.redComponent) + abs(first.greenComponent - second.greenComponent) + abs(first.blueComponent - second.blueComponent)
                count += 3
            }
        }
        return count > 0 ? sum / count : 0
    }

    private func nearestHue(_ bitmap: NSBitmapImageRep, to expected: NSColor, xRange: Range<Int>) -> Double {
        var best = 1.0
        let scale = Double(bitmap.pixelsWide) / 680
        for x in stride(from: Int(Double(xRange.lowerBound) * scale), to: Int(Double(xRange.upperBound) * scale), by: 2) {
            for y in stride(from: Int(70 * scale), to: Int(380 * scale), by: 2) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.saturationComponent > 0.2 else { continue }
                let hue = abs(color.hueComponent - expected.hueComponent)
                best = min(best, min(hue, 1 - hue) + abs(color.saturationComponent - expected.saturationComponent) * 0.03)
            }
        }
        return best
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }
}
