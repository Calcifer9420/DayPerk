import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewButtonHoverTests {
    @Test func everyThemeRespondsWithoutChangingLayoutAndDisabledButtonsStayStill() throws {
        for style in BrewVisualStyle.allCases {
            for prominent in [false, true] {
                let idle = try render(button(style, state: .normal, prominent: prominent))
                let hover = try render(button(style, state: .hovered, prominent: prominent))
                let press = try render(button(style, state: .pressed, prominent: prominent))
                #expect(idle.pixelsWide == hover.pixelsWide && idle.pixelsHigh == hover.pixelsHigh)
                #expect(idle.pixelsWide == press.pixelsWide && idle.pixelsHigh == press.pixelsHigh)
                #expect(try png(idle) != png(hover), "\(style.rawValue)/\(prominent) 缺少悬浮反馈")
                #expect(try png(hover) != png(press), "\(style.rawValue)/\(prominent) 缺少按压反馈")
                let disabled = try png(render(button(style, state: .normal, enabled: false, prominent: prominent)))
                #expect(disabled == (try png(render(button(style, state: .hovered, enabled: false, prominent: prominent)))))
                #expect(disabled == (try png(render(button(style, state: .pressed, enabled: false, prominent: prominent)))))
            }
        }
    }

    @Test func porcelainReturnButtonHasASoftGlazeInsteadOfAnInteriorWhiteBar() throws {
        let style = BrewVisualStyle.porcelain
        let idle = try render(button(style, state: .normal, icon: true).padding(16).background(style.palette().canvas))
        let hover = try render(button(style, state: .hovered, icon: true).padding(16).background(style.palette().canvas))
        var longest = 0
        for y in 39 ..< 44 {
            var run = 0
            for x in 46 ..< 79 {
                let first = try #require(idle.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                let second = try #require(hover.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                func luminance(_ c: NSColor) -> Double { c.redComponent * 0.2126 + c.greenComponent * 0.7152 + c.blueComponent * 0.0722 }
                if luminance(second) - luminance(first) > 0.04 { run += 1; longest = max(longest, run) }
                else { run = 0 }
            }
        }
        #expect(longest < 14, "青花瓷内部仍出现成段白横线：\(longest)像素")
    }

    @Test func ornamentsStayQuietAtRestKeepInkSubtleAndAvoidGothicOrImpastoSweep() throws {
        for style in BrewVisualStyle.allCases {
            let idle = try accent(style, active: false)
            #expect(try alphas(idle).allSatisfy { $0 == 0 })
        }
        #expect(try alphas(accent(.postImpressionism, active: true)).allSatisfy { $0 == 0 })
        let ink = try alphas(accent(.ink, active: true))
        #expect(try #require(ink.max()) < 0.25 && ink.contains { $0 > 0.05 })
        let gothic = try accent(.gothic, active: true)
        for y in 16 ..< 48 {
            for x in 36 ..< 204 { #expect(try #require(gothic.colorAt(x: x, y: y)).alphaComponent == 0) }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func exportActualButtonNormalHoverPressAndDisabledStates() throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let gallery = VStack(alignment: .leading, spacing: 10) {
            ForEach(BrewVisualStyle.allCases) { style in
                HStack(spacing: 16) {
                    Text(style.title).font(.system(size: 12)).frame(width: 110, alignment: .leading)
                    ForEach(0 ..< 4) { index in
                        HStack(spacing: 8) {
                            button(style, state: index == 1 ? .hovered : index == 2 ? .pressed : .normal, enabled: index != 3)
                            button(style, state: index == 1 ? .hovered : index == 2 ? .pressed : .normal, enabled: index != 3, icon: true)
                        }
                    }
                }.padding(12).foregroundStyle(style.palette().color).background(style.palette().canvas)
            }
        }.padding(12).background(Color.gray.opacity(0.12))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkButtonHoverReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try png(render(gallery)).write(to: directory.appendingPathComponent("all-theme-buttons.png"))
        for state in [BrewButtonInteraction.normal, .hovered, .pressed] {
            try png(render(button(.porcelain, state: state, icon: true).padding(16).background(BrewVisualStyle.porcelain.palette().canvas)))
                .write(to: directory.appendingPathComponent("porcelain-\(String(describing: state)).png"))
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("普通按钮原生状态对照：" + directory.path)
    }

    private func button(_ style: BrewVisualStyle, state: BrewButtonInteraction, enabled: Bool = true, icon: Bool = false, prominent: Bool = false) -> some View {
        Button {} label: {
            if icon { Image(systemName: "chevron.left").frame(width: 14, height: 16) }
            else { Text("Save") }
        }.buttonStyle(BrewButtonStyle(prominent: prominent)).disabled(!enabled)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).environment(\.brewButtonInteractionOverride, state)
            .transaction { $0.disablesAnimations = true }
    }

    private func render<V: View>(_ view: V) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 760, height: 620),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = CGRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * 2)),
            pixelsHigh: Int(ceil(size.height * 2)), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return bitmap
    }

    private func accent(_ style: BrewVisualStyle, active: Bool) throws -> NSBitmapImageRep {
        let image = ImageRenderer(content: Color.clear.frame(width: 120, height: 32)
            .overlay(BrewButtonInteractionAccent(style: style, palette: style.palette(), active: active)))
        image.scale = 2
        return NSBitmapImageRep(cgImage: try #require(image.cgImage))
    }

    private func alphas(_ image: NSBitmapImageRep) throws -> [CGFloat] {
        try (0 ..< image.pixelsHigh).flatMap { y in
            try (0 ..< image.pixelsWide).map { x in try #require(image.colorAt(x: x, y: y)).alphaComponent }
        }
    }

    private func png(_ bitmap: NSBitmapImageRep) throws -> Data {
        try #require(bitmap.representation(using: .png, properties: [:]))
    }
}
