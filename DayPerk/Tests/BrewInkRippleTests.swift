import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewInkRippleTests {
    @Test func ripplePixelsStayInsideTheFixedPoolAndDisappearAtTheirDeadline() throws {
        let started = Date(timeIntervalSinceReferenceDate: 0)
        let event = BrewInkRippleEvent(origin: CGPoint(x: 17, y: 9), started: started, reducedMotion: false)
        let mask = try render(Canvas { context, _ in
            context.fill(Path(ellipseIn: BrewInkToggleGeometry.pool), with: .color(.white))
        }.frame(width: 44, height: 24))
        var visibleFrames = 0
        for phase in [0.0, 0.25, 0.5, 0.75, 0.95, 1] {
            let bitmap = try render(BrewInkRippleVisual(origin: event.origin, progress: phase))
            let pixels = try alpha(bitmap)
            if pixels.reduce(0, +) > 0 { visibleFrames += 1 }
            for y in 0 ..< bitmap.pixelsHigh {
                for x in 0 ..< bitmap.pixelsWide {
                    let limit = try #require(mask.colorAt(x: x, y: y)).alphaComponent
                    let value = pixels[y * bitmap.pixelsWide + x]
                    #expect(value <= limit + 1.0 / 255)
                    if limit == 0 { #expect(value == 0) }
                }
            }
        }
        #expect(visibleFrames == 5)
        let deadline = event.progress(at: started.addingTimeInterval(event.duration))
        #expect(deadline == 1)
        #expect(try alpha(render(BrewInkRippleVisual(origin: event.origin, progress: deadline))).allSatisfy { $0 == 0 })
        #expect(try alpha(render(BrewInkRippleVisual(origin: event.origin, progress: .nan))).allSatisfy { $0 == 0 })
        for phase in [0.0, 0.5, 1] {
            #expect(try alpha(render(BrewInkRippleVisual(origin: event.origin, progress: phase, enabled: false))).allSatisfy { $0 == 0 })
        }
    }

    @Test func pointerChangesTheRenderedRippleOriginAndReducedMotionOnlyFades() throws {
        let left = CGPoint(x: 17, y: 9), right = CGPoint(x: 27, y: 15)
        #expect(BrewInkToggleGeometry.rippleOrigin(left) == left)
        #expect(BrewInkToggleGeometry.rippleOrigin(right) == right)
        let center = CGPoint(x: BrewInkToggleGeometry.pool.midX, y: BrewInkToggleGeometry.pool.midY)
        for point: CGPoint? in [nil, CGPoint(x: 1, y: 1), CGPoint(x: CGFloat.nan, y: 5), CGPoint(x: 22, y: CGFloat.infinity)] {
            #expect(BrewInkToggleGeometry.rippleOrigin(point) == center)
        }
        let a = try statistics(render(BrewInkRippleVisual(origin: left, progress: 0.1)))
        let b = try statistics(render(BrewInkRippleVisual(origin: right, progress: 0.1)))
        #expect(b.x - a.x > 38 && b.y - a.y > 22)
        let reduced = try [0.0, 0.5, 0.8].map { phase in
            try statistics(render(BrewInkRippleVisual(origin: center, progress: phase, reducedMotion: true)))
        }
        #expect(reduced[0].mass > reduced[1].mass && reduced[1].mass > reduced[2].mass)
        for item in reduced.dropFirst() {
            #expect(abs(item.bounds.width - reduced[0].bounds.width) <= 2)
            #expect(abs(item.bounds.height - reduced[0].bounds.height) <= 2)
        }
        let normal = try statistics(render(BrewInkRippleVisual(origin: center, progress: 0.25)))
        let weak = try statistics(render(BrewInkRippleVisual(origin: center, progress: 0.25, reducedMotion: true)))
        #expect(weak.mass < normal.mass)
        let event = BrewInkRippleEvent(origin: center, started: Date(timeIntervalSinceReferenceDate: 0), reducedMotion: true)
        #expect(event.duration == 0.22 && event.duration < BrewInkToggleGeometry.rippleDuration)
        #expect(try alpha(render(BrewInkRippleVisual(origin: center, progress: event.progress(at: event.started.addingTimeInterval(event.duration)), reducedMotion: true))).allSatisfy { $0 == 0 })
    }

    @Test func pressedFeedbackChangesTheRimWithoutChangingInkDensityOrControlBounds() throws {
        let palette = BrewVisualStyle.ink.palette()
        let idle = try render(BrewInkCraftToggle(progress: 0.5, palette: palette, hovered: false, enabled: true))
        let pressed = try render(BrewInkCraftToggle(progress: 0.5, palette: palette, hovered: false, enabled: true, pressed: true))
        #expect(idle.pixelsWide == 176 && idle.pixelsHigh == 96)
        #expect(pressed.pixelsWide == idle.pixelsWide && pressed.pixelsHigh == idle.pixelsHigh)
        #expect(idle.colorAt(x: 88, y: 48) == pressed.colorAt(x: 88, y: 48))
        #expect(idle.representation(using: .png, properties: [:]) != pressed.representation(using: .png, properties: [:]))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func inkstoneAndPorcelainTeapotProduceNativeScaleReviewWithoutChangingSettings() throws {
        let preferences = UserDataStore.shared.dictionaryRepresentation()
        let appearance = AppearanceSettings.shared
        let savedStyle = appearance.style, savedTheme = appearance.theme, savedBackground = appearance.background
        let ink = BrewVisualStyle.ink.palette(), porcelain = BrewVisualStyle.porcelain.palette()
        let content = VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text("宣纸 · 固定砚台墨色浓淡 / 44×24 pt").font(.headline)
                HStack(spacing: 18) {
                    ForEach(0 ..< 5) { index in
                        VStack(spacing: 8) {
                            BrewInkCraftToggle(progress: Double(index) / 4, palette: ink, hovered: false, enabled: true)
                            Text(Double(index).formatted()).font(.caption)
                        }
                    }
                }
                Text("模拟点击波纹相位 · 左上落点 / 右下落点 / 减少动态效果").font(.caption)
                HStack(spacing: 24) {
                    rippleReview(origin: CGPoint(x: 17, y: 9), phase: 0.25, palette: ink)
                    rippleReview(origin: CGPoint(x: 27, y: 15), phase: 0.25, palette: ink)
                    rippleReview(origin: CGPoint(x: 17, y: 9), phase: 0.55, palette: ink)
                    rippleReview(origin: CGPoint(x: 22, y: 12), phase: 0.25, palette: ink, reducedMotion: true)
                }
            }.padding(20).frame(width: 560, alignment: .leading).foregroundStyle(ink.color).background(ink.canvas)
            VStack(alignment: .leading, spacing: 12) {
                Text("青花瓷 · 完整莲纹茶壶 / 左关右开 / 开启热气").font(.headline)
                HStack(spacing: 18) {
                    ForEach(0 ..< 5) { index in
                        VStack(spacing: 8) {
                            BrewPorcelainCraftToggle(progress: Double(index) / 4, palette: porcelain, hovered: false, enabled: true)
                            Text(Double(index).formatted()).font(.caption)
                        }
                    }
                }
                HStack(spacing: 26) {
                    BrewPorcelainCraftToggle(progress: 0, palette: porcelain, hovered: false, enabled: true).scaleEffect(4).frame(width: 176, height: 96)
                    BrewPorcelainCraftToggle(progress: 1, palette: porcelain, hovered: false, enabled: true).scaleEffect(4).frame(width: 176, height: 96)
                }
            }.padding(20).frame(width: 560, alignment: .leading).foregroundStyle(porcelain.color).background(porcelain.canvas)
        }.padding(12).background(Color.gray.opacity(0.1))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkInkPorcelainReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            let image = try native(content, scale: scale)
            try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent("ink-teapot-native-\(scale)x.png"))
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: preferences))
        #expect(appearance.style == savedStyle && appearance.theme == savedTheme && appearance.background == savedBackground)
        print("水墨波纹与青花茶壶原生图：" + directory.path)
    }

    private func rippleReview(origin: CGPoint, phase: Double, palette: BrewPalette, reducedMotion: Bool = false) -> some View {
        ZStack {
            BrewInkCraftToggle(progress: 1, palette: palette, hovered: false, enabled: true)
            BrewInkRippleVisual(origin: origin, progress: phase, reducedMotion: reducedMotion)
        }.frame(width: 44, height: 24).scaleEffect(2).frame(width: 88, height: 48)
    }

    private func render<V: View>(_ content: V) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 4; renderer.isOpaque = false
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func alpha(_ bitmap: NSBitmapImageRep) throws -> [Double] {
        try (0 ..< bitmap.pixelsHigh).flatMap { y in
            try (0 ..< bitmap.pixelsWide).map { x in Double(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent) }
        }
    }

    private func statistics(_ bitmap: NSBitmapImageRep) throws -> (mass: Double, x: Double, y: Double, bounds: CGRect) {
        var mass = 0.0, xSum = 0.0, ySum = 0.0
        var minX = bitmap.pixelsWide, minY = bitmap.pixelsHigh, maxX = -1, maxY = -1
        for y in 0 ..< bitmap.pixelsHigh {
            for x in 0 ..< bitmap.pixelsWide {
                let value = Double(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent)
                mass += value; xSum += Double(x) * value; ySum += Double(y) * value
                if value > 1.0 / 255 {
                    minX = min(minX, x); minY = min(minY, y); maxX = max(maxX, x); maxY = max(maxY, y)
                }
            }
        }
        try #require(mass > 0 && maxX >= minX && maxY >= minY)
        return (mass, xSum / mass, ySum / mass, CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }

    private func native<V: View>(_ content: V, scale: Int) throws -> CGImage {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 650), styleMask: [.borderless], backing: .buffered, defer: false)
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
