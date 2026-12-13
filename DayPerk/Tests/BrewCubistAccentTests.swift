import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewCubistAccentTests {
    private let palette = BrewVisualStyle.cubism.palette()

    @Test func collageFeedbackIsQuietAtRestAndKeepsTheLabelAreaClear() throws {
        let resting = try renderAccent(active: false)
        #expect(try alpha(resting).allSatisfy { $0 == 0 })
        let hover = try renderAccent(active: true), press = try renderAccent(active: true, pressed: true)
        #expect(try png(hover) != png(press))
        var visible = 0
        for y in 0 ..< hover.pixelsHigh {
            for x in 0 ..< hover.pixelsWide {
                let value = try #require(hover.colorAt(x: x, y: y)).alphaComponent
                if value > 0.01 {
                    visible += 1
                    #expect(x >= 120 * 4 * 3 / 4 && y >= 32 * 2)
                }
            }
        }
        #expect(visible > 400 && visible < hover.pixelsWide * hover.pixelsHigh / 8)
        for treatment in [WorkStatusChartTreatment.impasto, .plain] {
            let image = try bitmap(BrewInteractionAccent(treatment: treatment, palette: palette, active: true).frame(width: 120, height: 32))
            #expect(try alpha(image).allSatisfy { $0 == 0 })
        }
    }

    @Test func paperPlanesSeparateContinuouslyWithinSmallAndLargeControls() throws {
        for size in [CGSize(width: 17, height: 17), CGSize(width: 32, height: 24), CGSize(width: 120, height: 32)] {
            var signatures = Set<Data>()
            for step in 0 ... 16 {
                let image = try bitmap(BrewCubistControlAccent(palette: palette, separation: Double(step) / 16).frame(width: size.width, height: size.height))
                signatures.insert(Data(SHA256.hash(data: try png(image))))
                for (x, y) in [(0, 0), (image.pixelsWide - 1, 0), (0, image.pixelsHigh - 1)] {
                    #expect(try #require(image.colorAt(x: x, y: y)).alphaComponent == 0)
                }
            }
            #expect(signatures.count == 17)
        }
    }

    @Test func trackingReadoutKeepsArtworkVisibleAndHonorsReducedTransparency() throws {
        func timer() -> some View {
            DashboardTrackingSection(appearance: .shared, summary: "Tracked 06:00:00")
                .frame(width: 300, height: 36)
                .environment(\.brewVisualStyleOverride, .cubism).environment(\.brewPaletteOverride, palette)
                .environment(\.colorScheme, .light)
        }
        let clear = try bitmap(timer())
        #expect(clear.pixelsWide == 1200 && clear.pixelsHigh == 144)
        var softAlpha: [CGFloat] = []
        for y in 32 ..< 36 {
            for x in 112 ..< 280 {
                softAlpha.append(try #require(clear.colorAt(x: x, y: y)).alphaComponent)
            }
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            #expect(try #require(softAlpha.min()) > 0.95)
        } else {
            #expect(try #require(softAlpha.max()) < 0.82)
            #expect(try #require(softAlpha.min()) > 0.05)
        }
        let before = UserDataStore.shared.dictionaryRepresentation()
        let gallery = VStack(spacing: 18) {
            timer().padding(12).background(.black)
            timer().padding(12).background(.white)
            timer().padding(12)
                .background(BrewStyleBackdrop(style: .cubism, palette: palette, panel: true))
        }.padding(12).background(palette.canvas)
        BrewStyleArtworkPreparation.prepare(.cubism, windowPixelSize: 2048, panelPixelSize: 1024)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCubistAccentReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try png(native(gallery, scale: 2)).write(to: directory.appendingPathComponent("cubist-tracking-readability.png"))
        let panel = BrewStylePreviewPanel(style: .cubism, session: .constant(BrewStylePreviewSession()))
            .environment(\.colorScheme, .light).transaction { $0.disablesAnimations = true }
        try png(native(panel, scale: 2)).write(to: directory.appendingPathComponent("cubist-tracking-panel-after.png"))
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func realButtonsProduceNativeScaleFeedbackReviewWithoutWritingSettings() throws {
        let preferences = UserDataStore.shared.dictionaryRepresentation()
        let appearance = AppearanceSettings.shared
        let style = appearance.style, theme = appearance.theme, background = appearance.background
        let gallery = VStack(alignment: .leading, spacing: 18) {
            Text("立体主义 · 角落拼贴切面").font(.headline)
            HStack(spacing: 18) {
                ForEach(0 ..< 4) { index in
                    VStack(spacing: 10) {
                        Button("保存配置") {}.buttonStyle(BrewButtonStyle())
                            .environment(\.brewButtonInteractionOverride, index == 0 || index == 3 ? .normal : index == 2 ? .pressed : .hovered)
                            .disabled(index == 3)
                        Text(["正常", "悬停", "按下", "禁用"][index]).font(.caption)
                    }
                }
            }
            HStack(spacing: 18) {
                ForEach(0 ..< 4) { index in
                    BrewInteractionAccent(treatment: .collage, palette: palette, active: index != 0 && index != 3, pressed: index == 2)
                        .frame(width: 120, height: 32).background(palette.surface)
                }
            }
        }.padding(22).background(palette.canvas).foregroundStyle(palette.color)
            .environment(\.brewPaletteOverride, palette).environment(\.brewVisualStyleOverride, .cubism).environment(\.colorScheme, palette.scheme)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCubistAccentReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            try png(native(gallery, scale: scale)).write(to: directory.appendingPathComponent("cubist-control-feedback-\(scale)x.png"))
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: preferences))
        #expect(appearance.style == style && appearance.theme == theme && appearance.background == background)
        print("立体主义拼贴控件原生对照：" + directory.path)
    }

    private func renderAccent(active: Bool, pressed: Bool = false) throws -> NSBitmapImageRep {
        try bitmap(BrewInteractionAccent(treatment: .collage, palette: palette, active: active, pressed: pressed)
            .frame(width: 120, height: 32))
    }

    private func bitmap<V: View>(_ view: V) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view); renderer.scale = 4
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func alpha(_ image: NSBitmapImageRep) throws -> [CGFloat] {
        try (0 ..< image.pixelsHigh).flatMap { y in
            try (0 ..< image.pixelsWide).map { x in try #require(image.colorAt(x: x, y: y)).alphaComponent }
        }
    }

    private func png(_ image: NSBitmapImageRep) throws -> Data { try #require(image.representation(using: .png, properties: [:])) }

    private func native<V: View>(_ view: V, scale: Int) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 760, height: 220), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: .aqua); window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = NSRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * Double(scale))), pixelsHigh: Int(ceil(size.height * Double(scale))),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        image.size = size; host.cacheDisplay(in: host.bounds, to: image)
        #expect(!window.isVisible && !window.isKeyWindow && !window.isMainWindow)
        return image
    }
}
