import AppKit
import SwiftUI

@MainActor final class RewardGoalDragCoordinator: ObservableObject {
    struct Frame {
        var id: UUID
        var layout: DragReorderLayout
    }

    @Published private(set) var frame: Frame?
    private var ids: [UUID] = []
    private var heights: [UUID: CGFloat] = [:]
    private var spacing: CGFloat = 14

    func configure(ids: [UUID], spacing: CGFloat) {
        guard self.ids != ids || self.spacing != spacing else { return }
        self.ids = ids
        self.spacing = spacing
        heights = heights.filter { ids.contains($0.key) }
        cancel()
    }

    func recordHeight(_ height: CGFloat, for id: UUID) {
        guard height.isFinite, height > 0, heights[id] != height else { return }
        heights[id] = height
    }

    func update(id: UUID, translation: CGFloat) {
        guard frame == nil || frame?.id == id,
              let source = ids.firstIndex(of: id),
              let layout = DragReorderLayout(source: source, translation: translation,
                  heights: ids.map { heights[$0] ?? 220 }, spacing: spacing) else { return }
        frame = Frame(id: id, layout: layout)
    }

    func finish(id: UUID) -> Int? {
        guard let frame, frame.id == id else { return nil }
        let offset = frame.layout.target - frame.layout.source
        self.frame = nil
        return offset
    }

    func cancel() {
        if frame != nil { frame = nil }
    }
}

struct RewardGoalReorderRow<Content: View>: View {
    var id: UUID
    var index: Int
    @ObservedObject var coordinator: RewardGoalDragCoordinator
    var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dragging = coordinator.frame?.id == id
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { coordinator.recordHeight($0, for: id) }
            .offset(y: coordinator.frame?.layout.offset(at: index) ?? 0)
            .zIndex(dragging ? 1 : 0)
            .shadow(color: .black.opacity(dragging ? 0.18 : 0), radius: 8, y: 4)
            .animation(dragging || reduceMotion ? nil : .interactiveSpring(response: 0.25, dampingFraction: 0.85), value: coordinator.frame?.layout.target)
    }
}

struct RewardGoalReorderHandle: View {
    var id: UUID
    var name: String
    var coordinator: RewardGoalDragCoordinator
    var move: (Int) -> Void
    @GestureState private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var animation: Animation? { reduceMotion ? nil : .interactiveSpring(response: 0.25, dampingFraction: 0.85) }

    var body: some View {
        Button {} label: { Image(systemName: "line.3.horizontal").frame(width: 18, height: 20) }.buttonStyle(.plain)
            .highPriorityGesture(LongPressGesture(minimumDuration: 0.25, maximumDistance: 8)
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                .updating($pressed) { value, active, _ in
                    switch value {
                    case .first(let pressing): active = pressing
                    case .second(let pressing, _): active = pressing
                    }
                }
                .onChanged { value in
                    guard case .second(true, let drag?) = value else { return }
                    if coordinator.frame == nil { NSApp.keyWindow?.makeFirstResponder(nil) }
                    coordinator.update(id: id, translation: drag.translation.height)
                    NSCursor.closedHand.set()
                }
                .onEnded { value in
                    guard case .second(true, let drag?) = value else { cancel(); return }
                    coordinator.update(id: id, translation: drag.translation.height)
                    withAnimation(animation) {
                        if let offset = coordinator.finish(id: id), offset != 0 { move(offset) }
                    }
                    NSCursor.openHand.set()
                })
            .onChange(of: pressed) { _, active in if !active, coordinator.frame?.id == id { cancel() } }
            .onHover { inside in if coordinator.frame == nil { (inside ? NSCursor.openHand : .arrow).set() } }
            .help(L10n.text("workstatus.drag_reorder"))
            .accessibilityLabel(L10n.text("workstatus.drag_reorder") + ": " + name)
            .accessibilityIdentifier("goals.reorder." + id.uuidString)
            .accessibilityAction(named: Text(L10n.text("goals.move.up"))) { move(-1) }
            .accessibilityAction(named: Text(L10n.text("goals.move.down"))) { move(1) }
            .onMoveCommand { direction in
                if direction == .up { move(-1) }
                else if direction == .down { move(1) }
            }
    }

    private func cancel() {
        withAnimation(animation) { coordinator.cancel() }
        NSCursor.arrow.set()
    }
}
