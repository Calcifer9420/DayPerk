import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor
final class RewardGoalDepartureProbe: ObservableObject {
    @Published var departing = true
    var lastTop: CGFloat = 0
}

@MainActor
struct RewardGoalDepartureLayoutTests {
    @Test(arguments: RewardGoalDeletionEffect.allCases)
    func cardBelowDoesNotMoveWhenTheDepartedCardIsRemoved(effect: RewardGoalDeletionEffect) async throws {
        var now = Date(timeIntervalSinceReferenceDate: 3_000_000)
        RewardGoalDeletionEffect.clock = { now }
        defer { RewardGoalDeletionEffect.clock = Date.init }
        let probe = RewardGoalDepartureProbe()
        let host = NSHostingView(rootView: RewardGoalDepartureList(effect: effect, probe: probe))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 420, height: 420),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        var tops: [CGFloat] = []
        for _ in 0 ..< 90 {
            now += 1.0 / 60
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            host.layoutSubtreeIfNeeded()
            tops.append(probe.lastTop)
        }
        #expect(!probe.departing)
        let settled = tops.last ?? 0
        let collapsed = tops[Int((RewardGoalDeletionEffect.sheetDelay + effect.collapse.upperBound) * 60) + 2]
        #expect(abs(collapsed - settled) < 0.5)
    }
}

private struct RewardGoalDepartureList: View {
    let effect: RewardGoalDeletionEffect
    @ObservedObject var probe: RewardGoalDepartureProbe

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                Color.blue.frame(height: 90).padding(.bottom, 10)
                if probe.departing {
                    Color.red.frame(height: 108)
                        .modifier(RewardGoalDeparture(effect: effect, spacing: 10) { probe.departing = false })
                }
                Color.green.frame(height: 90)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { probe.lastTop = $0 }
            }.padding(24)
        }
    }
}
