import SwiftUI

struct WorkStatusChartFocus: Equatable {
    var hoveredStatus: String?
    var hoveredSegment: UUID?
    var keyboardStatus: String?
    var selectedStatus: String?
    var selectedSegment: UUID?
    var statusID: String? { hoveredStatus ?? keyboardStatus ?? selectedStatus }
    var segmentID: UUID? { hoveredStatus == nil ? (keyboardStatus == nil ? selectedSegment : nil) : hoveredSegment }

    mutating func select(status: String?, segment: UUID? = nil) {
        if selectedStatus == status && selectedSegment == segment {
            selectedStatus = nil
            selectedSegment = nil
        } else {
            selectedStatus = status
            selectedSegment = segment
        }
    }
}

struct WorkStatusDistributionView: View {
    var totals: [WorkStatusTotal]
    var timeline: WorkStatusTimeline?
    var definitions: [WorkStatusDefinition]
    var calendar: Calendar
    var maskDurations = false
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focus = WorkStatusChartFocus()
    @FocusState private var keyboardStatus: String?
    private var sum: Double { totals.reduce(0) { $0 + $1.seconds } }
    private var selected: WorkStatusTotal? { totals.first { $0.id == focus.statusID } }

    var body: some View {
        VStack(spacing: 22) {
            if !totals.isEmpty {
            HStack(alignment: .center, spacing: 24) {
                ring.frame(width: 220, height: 220)
                Group {
                    if totals.count > 6 {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 2), spacing: 8) {
                            ForEach(totals) { row in legendItem(row, compact: true) }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(totals) { row in legendItem(row, compact: false) }
                        }
                    }
                }.frame(minWidth: 220, maxWidth: 420)

            }.frame(maxWidth: .infinity, alignment: .center)
            }
            if let timeline {
                if !totals.isEmpty { Divider() }
                WorkStatusTimelineView(timeline: timeline, definitions: definitions, calendar: calendar,
                    hoveredStatus: $focus.hoveredStatus, hoveredSegment: $focus.hoveredSegment,
                    selectedStatus: focus.keyboardStatus ?? focus.selectedStatus,
                    selectedSegment: focus.keyboardStatus == nil ? focus.selectedSegment : nil,
                    select: { focus.select(status: $0?.statusID, segment: $0?.id) })
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: focus.statusID)
        .onChange(of: timeline?.interval) { _, _ in focus = WorkStatusChartFocus() }
        .onChange(of: totals.map(\.id)) { _, _ in focus = WorkStatusChartFocus() }
        .onChange(of: keyboardStatus) { _, value in focus.keyboardStatus = value }
    }

    private func legendItem(_ row: WorkStatusTotal, compact: Bool) -> some View {
        Button { focus.select(status: row.id) } label: {
            VStack(alignment: .leading, spacing: 7) {
                if compact {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Circle().fill(row.definition.color).frame(width: 8, height: 8)
                            Text(verbatim: row.definition.title).font(.caption).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: 6) {
                            Text(duration(row.seconds)).monospacedDigit()
                            Spacer(minLength: 0)
                            Text((row.seconds / (sum > 0 ? sum : 1)).formatted(.percent.locale(locale).precision(.fractionLength(0))))
                                .foregroundStyle(.secondary)
                        }.font(.caption2)
                    }
                } else {
                    HStack(spacing: 8) {
                        Circle().fill(row.definition.color).frame(width: 9, height: 9)
                        Text(verbatim: row.definition.title).lineLimit(2)
                        Spacer(minLength: 8)
                        Text(duration(row.seconds)).monospacedDigit()
                        Text((row.seconds / (sum > 0 ? sum : 1)).formatted(.percent.locale(locale).precision(.fractionLength(0))))
                            .foregroundStyle(.secondary).frame(minWidth: 36, alignment: .trailing)
                    }
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(row.definition.color.opacity(0.14))
                        WorkStatusChartMaterial(shape: Capsule(), color: row.definition.color)
                            .frame(width: geometry.size.width * min(1, max(0, row.seconds / (sum > 0 ? sum : 1))))
                    }
                }.frame(height: 5).accessibilityHidden(true)
            }.padding(.horizontal, 8).padding(.vertical, compact ? 5 : 7)
                .background(row.definition.color.opacity(focus.statusID == row.id ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(row.definition.color.opacity(keyboardStatus == row.id ? 1 : 0), lineWidth: 2))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .focused($keyboardStatus, equals: row.id)
            .opacity(focus.statusID == nil || focus.statusID == row.id ? 1 : 0.35)
            .onHover { inside in
                focus.hoveredSegment = nil
                if inside { focus.hoveredStatus = row.id }
                else if focus.hoveredStatus == row.id { focus.hoveredStatus = nil }
            }
            .accessibilityAddTraits(focus.selectedStatus == row.id ? .isSelected : [])
            .accessibilityIdentifier("workstatus-legend-" + row.id)
    }

    private var ring: some View {
        ZStack {
            ForEach(Array(totals.enumerated()), id: \.element.id) { index, row in
                let start = totals.prefix(index).reduce(0) { $0 + $1.seconds } / (sum > 0 ? sum : 1)
                let end = start + row.seconds / (sum > 0 ? sum : 1)
                WorkStatusChartMaterial(shape: WorkStatusRingSlice(start: start, end: end),
                    color: row.definition.color,
                    highlighted: focus.statusID == row.id)
                    .opacity(focus.statusID == nil || focus.statusID == row.id ? 1 : 0.22)
                    .accessibilityHidden(true)
            }
            VStack(spacing: 4) {
                Text(duration(selected?.seconds ?? sum)).font(.title3.monospacedDigit().weight(.semibold))
                    .accessibilityLabel(L10n.text(selected == nil ? "workstatus.total" : "workstatus.duration"))
                Text(verbatim: selected?.definition.title ?? L10n.text("workstatus.total"))
                    .font(.caption2).lineLimit(2).multilineTextAlignment(.center)
                    .frame(width: 100, height: 28, alignment: .top)
            }.allowsHitTesting(false)
        }
        .overlay {
            GeometryReader { geometry in
                Color.clear.contentShape(Rectangle())
                    .onContinuousHover { phase in
                        focus.hoveredSegment = nil
                        switch phase {
                        case .active(let point): focus.hoveredStatus = status(at: point, size: geometry.size)
                        case .ended: focus.hoveredStatus = nil
                        }
                    }
                    .onTapGesture { point in focus.select(status: status(at: point, size: geometry.size)) }
            }
        }
        .accessibilityIdentifier("workstatus-ring")
    }

    private func status(at point: CGPoint, size: CGSize) -> String? {
        let x = point.x - size.width / 2, y = point.y - size.height / 2
        let radius = hypot(x, y), outer = min(size.width, size.height) / 2 - 5
        guard radius >= outer * 0.62, radius <= outer else { return nil }
        let angle = atan2(x, -y)
        return WorkStatusTimeline.status(at: (angle < 0 ? angle + 2 * .pi : angle) / (2 * .pi), totals: totals)
    }

    private func duration(_ seconds: Double) -> String {
        maskDurations ? "XX:XX:XX" : WorkDurationInput.formatSeconds(WorkDurationInput.wholeSeconds(seconds))
    }
}

struct WorkStatusChartMaterial<S: Shape>: View {
    var shape: S
    var color: Color
    var highlighted = false

    var body: some View {
        shape.fill(color).allowsHitTesting(false)
    }
}

struct WorkStatusRingSlice: Shape {
    var start: Double
    var end: Double

    func path(in rect: CGRect) -> Path {
        guard end > start else { return Path() }
        let radius = max(0, min(rect.width, rect.height) / 2 - 5)
        let gap = min(0.007, (end - start) * 0.12)
        let first = (start + gap) * 2 * .pi - .pi / 2
        let last = (end - gap) * 2 * .pi - .pi / 2
        let count = max(2, Int(ceil((last - first) * 32)))
        func point(_ angle: Double, inner: Bool) -> CGPoint {
            let length = inner ? radius * 0.62 : radius
            return CGPoint(x: rect.midX + cos(angle) * length, y: rect.midY + sin(angle) * length)
        }
        var path = Path()
        for step in 0 ... count {
            let value = point(first + (last - first) * Double(step) / Double(count), inner: false)
            if step == 0 { path.move(to: value) } else { path.addLine(to: value) }
        }
        for step in (0 ... count).reversed() {
            path.addLine(to: point(first + (last - first) * Double(step) / Double(count), inner: true))
        }
        path.closeSubpath()
        return path
    }
}

struct WorkStatusTimelinePiece: Shape {
    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: 2).path(in: rect)
    }
}
