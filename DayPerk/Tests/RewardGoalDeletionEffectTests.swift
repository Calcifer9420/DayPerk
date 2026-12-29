import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor
struct RewardGoalDeletionEffectTests {
    @Test func deletionStylesAreOptIn() {
        #expect(BrewVisualStyle.cyberpunk.skin.goalDeletionEffect == .beam)
        #expect(BrewVisualStyle.ink.skin.goalDeletionEffect == .wash)
        #expect(BrewVisualStyle.gothic.skin.goalDeletionEffect == .glass)
        #expect(BrewVisualStyle.custom.skin.goalDeletionEffect == nil)
        #expect(BrewVisualStyle.bauhaus.skin.goalDeletionEffect == nil)
    }

    @Test func cardDisappearsWithoutLeavingParticles() throws {
        func frame(_ effect: RewardGoalDeletionEffect, _ progress: Double) throws -> Data {
            let view = Color.blue.frame(width: 360, height: 108)
                .modifier(RewardGoalDissolve(effect: effect, time: progress * effect.duration)).background(.black)
            let image = try #require(ImageRenderer(content: view).cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        }
        let start = try frame(.beam, 0)
        let end = try frame(.beam, 1)
        #expect(start != end)
        var halfway = Set<Data>()
        for effect in RewardGoalDeletionEffect.allCases {
            #expect(try frame(effect, 0) == start)
            #expect(try frame(effect, 1) == end)
            let middle = try frame(effect, 0.3)
            #expect(middle != start && middle != end)
            #expect(halfway.insert(middle).inserted)
        }
    }

    @Test(arguments: RewardGoalDeletionEffect.allCases)
    func departureFinishesOnceTheCollapseEnds(effect: RewardGoalDeletionEffect) async throws {
        var now = Date(timeIntervalSinceReferenceDate: 2_000_000)
        RewardGoalDeletionEffect.clock = { now }
        defer { RewardGoalDeletionEffect.clock = Date.init }
        var finished = 0
        let host = NSHostingView(rootView: Color.blue.frame(width: 360, height: 108)
            .modifier(RewardGoalDeparture(effect: effect, spacing: 12) { finished += 1 }))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 400, height: 160),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        for _ in 0 ..< 120 {
            now += 1.0 / 60
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            if finished > 0 { break }
        }
        #expect(finished == 1)
        #expect(now.timeIntervalSinceReferenceDate - 2_000_000 >= RewardGoalDeletionEffect.sheetDelay + effect.duration)
    }
}
