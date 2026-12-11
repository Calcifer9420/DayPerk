import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewCelebrationStyleTests {
    @Test func everyCurrentSkinKeepsBothOriginalRenderers() {
        #expect(BrewCelebrationEvent.allCases.count == 2)
        for skin in BrewVisualStyle.allCases {
            let configuration = skin.celebrationAnimations
            #expect(configuration.styleID(for: .payday) == PaydayAnimationRenderer.bean.rawValue)
            #expect(configuration.styleID(for: .clockOut) == ClockOutAnimationRenderer.confetti.rawValue)
            #expect(configuration.paydayRenderer == .bean && configuration.clockOutRenderer == .confetti)
        }
    }

    @Test func eachSkinAndEventCanSelectADifferentStyleWithoutChangingOtherMappings() {
        let catalog = BrewCelebrationCatalog(skins: [
            .ink: BrewCelebrationConfiguration(payday: "ink.payday", clockOut: "ink.clockOut"),
            .gothic: BrewCelebrationConfiguration(payday: "glass.payday", clockOut: "glass.clockOut"),
        ])
        #expect(catalog.configuration(for: .ink).styleID(for: .payday) == "ink.payday")
        #expect(catalog.configuration(for: .ink).styleID(for: .clockOut) == "ink.clockOut")
        #expect(catalog.configuration(for: .gothic).styleID(for: .payday) == "glass.payday")
        #expect(catalog.configuration(for: .gothic).styleID(for: .clockOut) == "glass.clockOut")
        #expect(catalog.configuration(for: .porcelain) == catalog.defaults)
        #expect(BrewCelebrationCatalog.bundled.skins.isEmpty)
    }

    @Test func unknownAndWrongEventStylesFallBackToTheOriginalEventRenderer() {
        for id in ["", "future.unregistered", "https://example.invalid/remote.js", "../not-an-asset"] {
            let configuration = BrewCelebrationConfiguration(payday: id, clockOut: id)
            #expect(configuration.paydayRenderer == .bean)
            #expect(configuration.clockOutRenderer == .confetti)
        }
        let wrongEvents = BrewCelebrationConfiguration(payday: ClockOutAnimationRenderer.confetti.rawValue,
            clockOut: PaydayAnimationRenderer.bean.rawValue)
        #expect(wrongEvents.paydayRenderer == .bean && wrongEvents.clockOutRenderer == .confetti)
    }

    @Test func missingSkinMappingsUseTheCatalogDefaultsForEachEvent() {
        let catalog = BrewCelebrationCatalog(defaults: BrewCelebrationConfiguration(payday: "default.payday", clockOut: "default.clockOut"))
        for skin in BrewVisualStyle.allCases {
            #expect(catalog.configuration(for: skin).styleID(for: .payday) == "default.payday")
            #expect(catalog.configuration(for: skin).styleID(for: .clockOut) == "default.clockOut")
        }
    }

    @Test func originalResourcesAndEventDurationsRemainAvailable() throws {
        #expect(PaydayAnimationRenderer.bean.isAvailable)
        let url = try #require(PaydayCelebrationView.resourceURL)
        #expect(url.lastPathComponent == "PaydayArtwork.json")
        #expect(try Data(contentsOf: url).isEmpty == false)
        #expect(PaydayArtwork.shared != nil)
        #expect(PaydayCelebrationState.duration == 10)
        #expect(ClockOutConfetti.duration == 5.8)
    }

    @Test func configuredFallbackScenesMatchTheOriginalScenesAndKeepTheirAlpha() throws {
        let configuration = BrewCelebrationConfiguration(payday: "unavailable.payday", clockOut: "unavailable.clockOut")
        let payday = try render(PaydayCelebrationScene(language: "zh-Hans", accent: NSColor.systemTeal, elapsed: 2.5))
        let selectedPayday = try render(PaydayCelebrationScene(language: "zh-Hans", accent: NSColor.systemTeal,
            elapsed: 2.5, renderer: configuration.paydayRenderer))
        #expect(payday == selectedPayday)
        #expect(payday.enumerated().contains { $0.offset % 4 == 3 && $0.element > 0 })
        #expect(payday[3] == 0)
        let clockOut = try render(ClockOutCelebrationScene(elapsed: 1.2))
        let selectedClockOut = try render(ClockOutCelebrationScene(elapsed: 1.2, renderer: configuration.clockOutRenderer))
        #expect(clockOut == selectedClockOut)
        #expect(clockOut.enumerated().contains { $0.offset % 4 == 3 && $0.element > 0 })
        #expect(clockOut[3] == 0)
        let finished = try render(ClockOutCelebrationScene(elapsed: ClockOutConfetti.duration))
        #expect(finished.enumerated().allSatisfy { $0.offset % 4 != 3 || $0.element == 0 })
    }

    private func render<V: View>(_ content: V) throws -> [UInt8] {
        let renderer = ImageRenderer(content: content.frame(width: 430, height: 600))
        renderer.isOpaque = false; renderer.scale = 1
        let image = try #require(renderer.cgImage)
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Array(UnsafeBufferPointer(start: try #require(context.data).assumingMemoryBound(to: UInt8.self), count: image.width * image.height * 4))
    }
}
