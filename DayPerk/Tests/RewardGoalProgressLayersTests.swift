import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct RewardGoalProgressLayersTests {
    @Test func anExactHundredPercentRemainsOneFullyVisibleLayer() {
        let first = RewardGoalProgressLayers(fraction: -1)
        #expect(first.completeLayers == 1 && first.hasBaseLayer)
        #expect(first.currentLayerFraction == 0 && first.baseColorStep == 0)
        let second = RewardGoalProgressLayers(fraction: -2)
        #expect(second.completeLayers == 2 && second.hasBaseLayer)
        #expect(second.currentLayerFraction == 0 && second.baseColorStep == 1)
    }

    @Test func excessLossFillsANewShadeOverThePreviousCompleteLayer() {
        let first = RewardGoalProgressLayers(fraction: -1.1)
        #expect(first.hasBaseLayer && first.baseColorStep == 0 && first.currentColorStep == 1)
        #expect(abs(first.currentLayerFraction - 0.1) < 0.000001)
        let second = RewardGoalProgressLayers(fraction: -2.1)
        #expect(second.hasBaseLayer && second.baseColorStep == 1 && second.currentColorStep == 2)
        #expect(abs(second.currentLayerFraction - 0.1) < 0.000001)
    }

    @Test func veryLargeLossesHaveBoundedRenderingWorkAndAccurateRemainders() {
        let exact = RewardGoalProgressLayers(fraction: -100)
        #expect(exact.completeLayers == 100 && exact.hasBaseLayer)
        #expect(exact.baseColorStep == 3 && exact.currentLayerFraction == 0)
        let partial = RewardGoalProgressLayers(fraction: -100.01)
        #expect(partial.completeLayers == 100 && partial.currentColorStep == 0)
        #expect(abs(partial.currentLayerFraction - 0.01) < 0.000001)
        let maximum = RewardGoalProgressLayers(fraction: -.greatestFiniteMagnitude)
        #expect(maximum.completeLayers.isFinite && maximum.hasBaseLayer)
        #expect((0 ..< 4).contains(maximum.baseColorStep) && (0 ..< 4).contains(maximum.currentColorStep))
    }

    @Test func emptyAndInvalidValuesDoNotDrawAFilledLayer() {
        for fraction in [0.0, Double.nan, Double.infinity, -Double.infinity] {
            let layers = RewardGoalProgressLayers(fraction: fraction)
            #expect(layers.completeLayers == 0 && !layers.hasBaseLayer && layers.currentLayerFraction == 0)
        }
        let quarter = RewardGoalProgressLayers(fraction: -0.25)
        #expect(!quarter.hasBaseLayer && quarter.currentLayerFraction == 0.25 && quarter.currentColorStep == 0)
    }

    @Test @MainActor func theDefaultTrackShowsTwoDifferentLossShadesAfterOneFullLayer() throws {
        func pixel(fraction: Double, x: Int) throws -> NSColor {
            let presentation = RewardGoalProgressPresentation(fraction: fraction, label: "", accent: .blue)
            let renderer = ImageRenderer(content: RewardGoalDefaultTrack(presentation: presentation)
                .frame(width: 240, height: 28).background(.white).environment(\.rewardGoalReducedMotionOverride, true))
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            return try #require(bitmap.colorAt(x: x, y: 14)?.usingColorSpace(.sRGB))
        }
        let completed = try pixel(fraction: -1, x: 24)
        let base = try pixel(fraction: -1.1, x: 24)
        let overlay = try pixel(fraction: -1.1, x: 228)
        #expect(base.greenComponent > completed.greenComponent + 0.18)
        #expect(base.greenComponent > overlay.greenComponent + 0.18)
    }
}
