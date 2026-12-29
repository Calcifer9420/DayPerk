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

enum WorkStatusChartTreatment: String, CaseIterable, Codable {
    case plain, ink, neon, impasto, stainedGlass, woodblock, cel, deco, geometric, porcelain, leather, collage, ornamental
}

struct WorkStatusDistributionView: View {
    var totals: [WorkStatusTotal]
    var timeline: WorkStatusTimeline?
    var definitions: [WorkStatusDefinition]
    var calendar: Calendar
    var maskDurations = false
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focus = WorkStatusChartFocus()
    @FocusState private var keyboardStatus: String?
    private var treatment: WorkStatusChartTreatment { (styleOverride ?? appearance.style).skin.chartTreatment }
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
                        WorkStatusChartMaterial(shape: Capsule(), color: row.definition.color, treatment: treatment)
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
                WorkStatusChartMaterial(shape: WorkStatusRingSlice(start: start, end: end, treatment: treatment),
                    color: row.definition.color, treatment: treatment, inkStroke: .arc(start: start, end: end),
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
    var treatment: WorkStatusChartTreatment
    var inkStroke: WorkStatusInkStroke = .horizontal
    var highlighted = false
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @ObservedObject private var appearance = AppearanceSettings.shared
    private var trim: Color { (paletteOverride ?? appearance.palette).color }
    private var outline: Color { colorScheme == .dark ? .black.opacity(0.75) : .black.opacity(0.65) }
    private var bright: Color { .white.opacity(reduceTransparency ? 1 : 0.48) }

    var body: some View {
        Group {
            if treatment == .ink {
                ZStack {
                    color.opacity(0.16).mask(WorkStatusInkBrushMask(stroke: inkStroke).blur(radius: 1.3))
                    color.mask(WorkStatusInkBrushMask(stroke: inkStroke))
                }.clipShape(shape)
            } else {
                ZStack {
                    if treatment == .neon {
                        shape.stroke(color.opacity(0.46), lineWidth: 2).blur(radius: 3)
                    }
                    shape.fill(color)
                    if !reduceTransparency && [.stainedGlass, .porcelain, .deco].contains(treatment) {
                        shape.fill(LinearGradient(colors: [.white.opacity(treatment == .porcelain ? 0.5 : 0.28), .clear,
                            .black.opacity(0.20)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    WorkStatusChartTexture(treatment: treatment, stroke: inkStroke, color: color).clipShape(shape)
                    switch treatment {
                    case .neon:
                        shape.stroke(.white.opacity(0.48), lineWidth: 0.7)
                    case .stainedGlass:
                        shape.stroke(outline, lineWidth: 2)
                        shape.stroke(bright.opacity(0.5), lineWidth: 0.5)
                    case .cel:
                        shape.stroke(outline, lineWidth: 1.3)
                    case .deco, .ornamental:
                        shape.stroke(trim.opacity(0.9), lineWidth: highlighted ? 1.8 : 1)
                    case .porcelain:
                        shape.stroke(LinearGradient(colors: [.white.opacity(0.95), color.opacity(0.25)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.3)
                    case .leather:
                        shape.stroke(outline.opacity(0.7), lineWidth: 1)
                    case .woodblock:
                        shape.stroke(outline.opacity(0.55), lineWidth: 0.8)
                    case .collage:
                        shape.stroke(outline.opacity(0.4), lineWidth: 0.7)
                    case .geometric:
                        shape.stroke(outline, lineWidth: 0.8)
                    case .plain, .ink, .impasto:
                        EmptyView()
                    }
                    if highlighted && treatment != .plain {
                        shape.stroke(colorScheme == .dark ? .white.opacity(0.6) : .black.opacity(0.35), lineWidth: 0.8)
                    }
                }
                .shadow(color: treatment == .cel ? outline.opacity(0.4) : .clear, radius: 0, x: 1, y: 1)
                .shadow(color: highlighted && [.neon, .stainedGlass, .porcelain].contains(treatment) && !reduceTransparency ? color.opacity(0.35) : .clear,
                    radius: treatment == .neon ? 5 : 2)
            }
        }.allowsHitTesting(false)
    }
}

enum WorkStatusInkStroke {
    case horizontal
    case arc(start: Double, end: Double)

    func length(in size: CGSize) -> CGFloat {
        switch self {
        case .horizontal: size.width
        case .arc(let start, let end): max(0, end - start) * 2 * .pi * max(0, min(size.width, size.height) / 2 - 5) * 0.81
        }
    }

    func thickness(in size: CGSize) -> CGFloat {
        switch self {
        case .horizontal: max(0, size.height - 1)
        case .arc: max(0, min(size.width, size.height) / 2 - 5) * 0.38
        }
    }

    func point(along progress: Double, across offset: Double, in size: CGSize) -> CGPoint {
        switch self {
        case .horizontal:
            return CGPoint(x: progress * size.width, y: size.height / 2 + offset * thickness(in: size) / 2)
        case .arc(let start, let end):
            let radius = max(0, min(size.width, size.height) / 2 - 5)
            let angle = (start + (end - start) * progress) * 2 * .pi - .pi / 2
            let distance = radius * (0.81 + offset * 0.19)
            return CGPoint(x: size.width / 2 + cos(angle) * distance, y: size.height / 2 + sin(angle) * distance)
        }
    }
}

struct WorkStatusInkBrushMask: View {
    var stroke: WorkStatusInkStroke

    var body: some View {
        Canvas { context, size in
            let length = stroke.length(in: size)
            let thickness = stroke.thickness(in: size)
            guard length > 0, thickness > 0 else { return }
            let steps = min(144, max(6, Int(length / 2)))
            let fibres = min(28, max(10, Int(thickness * 0.8)))
            for layer in 0 ..< 4 {
                let band = ribbon(from: 0, to: 1, centre: Double(layer - 2) * 0.07,
                    width: 1.72 - Double(layer) * 0.19, seed: layer + 11, steps: steps, size: size)
                context.fill(band, with: .color(.white.opacity(0.10 + Double(layer) * 0.05)))
            }
            for layer in 0 ..< 3 {
                context.fill(ribbon(from: 0.015, to: 0.99, centre: Double(layer - 1) * 0.22,
                    width: 1.25, seed: layer + 31, steps: steps, size: size), with: .color(.white.opacity(0.80)))
            }
            for index in 0 ..< fibres {
                let seed = Double(index + 1)
                let centre = -0.98 + 1.96 * (seed - 0.5) / Double(fibres)
                let start = 0.14 * noise(seed * 3.1) + max(0, centre) * 0.05
                let end = 1 - 0.17 * noise(seed * 7.3) - max(0, -centre) * 0.03
                let width = 0.07 + 0.16 * noise(seed * 2.9)
                context.fill(ribbon(from: start, to: end, centre: centre, width: width,
                    seed: index + 71, steps: steps, size: size), with: .color(.white.opacity(0.36 + 0.52 * noise(seed * 6.7))))
            }
            var dry = context
            dry.blendMode = .destinationOut
            let cracks = min(20, max(7, Int(thickness * 0.45)))
            for index in 0 ..< cracks {
                let seed = Double(index + 1)
                let centre = -0.90 + 1.80 * noise(seed * 4.13)
                let start = 0.02 + 0.83 * noise(seed * 8.31)
                let end = min(0.995, start + 0.025 + 0.19 * noise(seed * 6.23))
                let width = (index.isMultiple(of: 5) ? 0.15 : 0.025) + 0.08 * noise(seed * 5.17)
                dry.fill(ribbon(from: start, to: end, centre: centre, width: width,
                    seed: index + 149, steps: steps, size: size), with: .color(.white.opacity(0.68 + 0.30 * noise(seed * 3.37))))
            }
            for index in 0 ..< min(360, max(45, Int(length * thickness / 32))) {
                let seed = Double(index + 1)
                let point = stroke.point(along: noise(seed * 2.73), across: -0.97 + 1.94 * noise(seed * 7.17), in: size)
                let radius = 0.15 + 0.8 * noise(seed * 5.31)
                dry.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                    width: radius * 2.3, height: radius)), with: .color(.white.opacity(0.4 + noise(seed * 3.17) * 0.6)))
            }
            for index in 0 ..< 34 {
                let seed = Double(index + 1)
                let progress = noise(seed * 5.91)
                let across = (index.isMultiple(of: 2) ? -1.0 : 1.0) * (0.90 + 0.09 * noise(seed * 4.23))
                let point = stroke.point(along: progress, across: across, in: size)
                let radius = 0.22 + 0.65 * noise(seed * 9.37)
                context.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                    width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.18 + 0.30 * noise(seed * 7.11))))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func ribbon(from start: Double, to end: Double, centre: Double, width: Double,
                        seed: Int, steps: Int, size: CGSize) -> Path {
        let count = max(3, Int(Double(steps) * (end - start)))
        func edge(_ index: Int, side: Double) -> CGPoint {
            let local = Double(index) / Double(count)
            let progress = start + (end - start) * local
            let phase = Double(seed)
            let pressure = pow(max(0, sin(local * .pi)), 0.45)
            let drift = sin(progress * 9 + phase) * 0.05 + sin(progress * 37 + phase * 0.7) * 0.025
            let strand = width * (0.18 + 0.82 * pressure) * (0.65 + 0.35 * sin(progress * 13 + phase))
            return stroke.point(along: progress, across: max(-1, min(1, centre + drift + strand * side / 2)), in: size)
        }
        var path = Path()
        path.move(to: edge(0, side: -1))
        for index in 1 ... count { path.addLine(to: edge(index, side: -1)) }
        for index in (0 ... count).reversed() { path.addLine(to: edge(index, side: 1)) }
        path.closeSubpath()
        return path
    }

    private func noise(_ seed: Double) -> Double {
        let value = sin(seed * 12.9898 + 78.233) * 43758.5453
        return value - floor(value)
    }
}

struct WorkStatusRingSlice: Shape {
    var start: Double
    var end: Double
    var treatment: WorkStatusChartTreatment

    func path(in rect: CGRect) -> Path {
        guard end > start else { return Path() }
        let radius = max(0, min(rect.width, rect.height) / 2 - 5)
        let gap = min(0.007, (end - start) * 0.12)
        let first = (start + gap) * 2 * .pi - .pi / 2
        let last = (end - gap) * 2 * .pi - .pi / 2
        let resolution: Double
        switch treatment {
        case .neon: resolution = 8
        case .geometric: resolution = 3
        case .collage: resolution = 3.6
        case .stainedGlass: resolution = 6
        default: resolution = 32
        }
        let count = max(2, Int(ceil((last - first) * resolution)))
        func point(_ angle: Double, inner: Bool) -> CGPoint {
            let texture: Double
            switch treatment {
            case .ink: texture = (sin(angle * 19) * 0.7 + sin(angle * 41 + 0.8) * 0.3) * 1.8
            case .impasto: texture = sin(angle * 29) * 0.65 + sin(angle * 53) * 0.4
            case .woodblock: texture = sin(angle * 47) * 0.55
            case .cel: texture = sin(angle * 13) * 0.45
            default: texture = 0
            }
            let length = inner ? radius * 0.62 + texture * 0.5 : radius - abs(texture)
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
    var treatment: WorkStatusChartTreatment

    func path(in rect: CGRect) -> Path {
        guard rect.width >= 4, rect.height >= 4 else { return Path(rect) }
        switch treatment {
        case .neon: return BrewContour(style: .cyberpunk).path(in: rect)
        case .deco: return BrewContour(style: .artDeco).path(in: rect)
        case .geometric: return Path(rect)
        case .porcelain: return Capsule().path(in: rect)
        case .leather: return BrewWesternControlShape(radius: 4).path(in: rect)
        case .collage: return BrewContour(style: .cubism).path(in: rect)
        case .ornamental: return BrewContour(style: .persian).path(in: rect)
        case .cel: return RoundedRectangle(cornerRadius: 3).path(in: rect)
        case .woodblock: return RoundedRectangle(cornerRadius: 1).path(in: rect)
        case .plain, .stainedGlass: return RoundedRectangle(cornerRadius: 2).path(in: rect)
        case .ink, .impasto: break
        }
        let steps = max(2, Int(rect.width / 5))
        var path = Path()
        for step in 0 ... steps {
            let x = rect.minX + rect.width * Double(step) / Double(steps)
            let y = rect.minY + 0.8 + sin(x * 0.7) * 0.6
            if step == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        for step in (0 ... steps).reversed() {
            let x = rect.minX + rect.width * Double(step) / Double(steps)
            path.addLine(to: CGPoint(x: x, y: rect.maxY - 0.8 - sin(x * 0.9 + 1) * 0.6))
        }
        path.closeSubpath()
        return path
    }
}
