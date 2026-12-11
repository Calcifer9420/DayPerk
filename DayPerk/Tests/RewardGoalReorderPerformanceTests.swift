import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct RewardGoalReorderPerformanceTests {
    @Test func pointerUpdatesMoveRowsWithoutRebuildingTheirCardMaterials() async throws {
        let coordinator = RewardGoalDragCoordinator()
        let counter = GoalDragRenderCounter()
        let goals = (0 ..< 3).map { RewardGoal(name: "目标 \($0)", reward: "奖励", targetAmount: 100,
            currencyCode: "CNY", startDay: "2026-12-01") }
        let ids = goals.map(\.id)
        coordinator.configure(ids: ids, spacing: 14)
        let host = NSHostingView(rootView: GoalDragRenderHarness(goals: goals, coordinator: coordinator, counter: counter)
            .environment(\.rewardGoalReducedMotionOverride, true).transaction { $0.disablesAnimations = true })
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 760, height: 700),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(x: 0, y: 0, width: 760, height: 700)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 8 { await pump(host) }
        let initialParentBuilds = counter.parentBuilds
        let initialMaterialBuilds = counter.materialBuilds
        let source = try #require(counter.positions[ids[0]])
        let neighbor = try #require(counter.positions[ids[1]])
        let initialSourceY = source.convert(.zero, to: host).y
        let initialNeighborY = neighbor.convert(.zero, to: host).y
        #expect(initialMaterialBuilds >= 3)
        coordinator.update(id: ids[0], translation: 0)
        await pump(host)
        let draggingMaterialBuilds = counter.materialBuilds
        for step in 1 ... 80 {
            coordinator.update(id: ids[0], translation: CGFloat(step) * 2)
            await pump(host)
        }
        #expect(counter.parentBuilds == initialParentBuilds)
        #expect(counter.materialBuilds == draggingMaterialBuilds)
        let finalDraggingMaterialBuilds = counter.materialBuilds
        #expect(abs(source.convert(.zero, to: host).y - initialSourceY - 160) < 1)
        #expect(neighbor.convert(.zero, to: host).y < initialNeighborY)
        #expect(coordinator.frame?.layout.target == 1)
        #expect(coordinator.finish(id: ids[0]) == 1)
        await pump(host)
        #expect(coordinator.frame == nil)
        #expect(abs(source.convert(.zero, to: host).y - initialSourceY) < 1)
        print("目标拖动80帧：父视图构造 \(initialParentBuilds)→\(counter.parentBuilds)，卡片材质进入拖动 \(initialMaterialBuilds)→\(draggingMaterialBuilds)，持续拖动 \(draggingMaterialBuilds)→\(finalDraggingMaterialBuilds)，指针位移160pt已验证")
    }

    @Test func reorderKeepsMeasuredHeightsAndCancelsWhenTheOrderChanges() {
        let coordinator = RewardGoalDragCoordinator()
        let ids = [UUID(), UUID(), UUID()]
        coordinator.configure(ids: ids, spacing: 14)
        coordinator.recordHeight(130, for: ids[0])
        coordinator.recordHeight(180, for: ids[1])
        coordinator.recordHeight(110, for: ids[2])
        coordinator.update(id: ids[0], translation: 100)
        #expect(coordinator.frame?.layout.target == 1)
        #expect(coordinator.frame?.layout.offset(at: 1) == -144)
        coordinator.update(id: ids[1], translation: -400)
        #expect(coordinator.frame?.id == ids[0])
        #expect(coordinator.finish(id: ids[2]) == nil)
        coordinator.configure(ids: ids.reversed(), spacing: 14)
        #expect(coordinator.frame == nil)
        coordinator.update(id: ids[0], translation: -300)
        #expect(coordinator.finish(id: ids[0]) == -2)
    }

    private func pump<V: View>(_ host: NSHostingView<V>) async {
        await Task.yield()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.003))
    }
}

@MainActor private final class GoalDragRenderCounter {
    var parentBuilds = 0
    var materialBuilds = 0
    var positions: [UUID: NSView] = [:]
}

private struct GoalDragRenderHarness: View {
    var goals: [RewardGoal]
    var coordinator: RewardGoalDragCoordinator
    var counter: GoalDragRenderCounter

    var body: some View {
        counter.parentBuilds += 1
        return VStack(spacing: 14) {
            ForEach(Array(goals.enumerated()), id: \.element.id) { index, goal in
                RewardGoalReorderRow(id: goal.id, index: index, coordinator: coordinator,
                    content: RewardGoalCard(goal: goal, edit: {}, delete: {})
                        .background(GoalDragPositionProbe(id: goal.id, counter: counter)))
            }
            Spacer(minLength: 0)
        }.padding(20)
            .environment(\.rewardGoalSurfaceRenderer, RewardGoalSurfaceRenderer { _ in
                counter.materialBuilds += 1
                return AnyView(RoundedRectangle(cornerRadius: 10).fill(Color.blue.opacity(0.12)))
            })
    }
}

private struct GoalDragPositionProbe: NSViewRepresentable {
    var id: UUID
    var counter: GoalDragRenderCounter
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        counter.positions[id] = view
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
