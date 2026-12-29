import SwiftUI

struct WorkAllocationButton: View {
    let initial: WorkAllocationDraft?
    @Binding var draft: WorkAllocationDraft

    var body: some View {
        if draft.moving || initial != nil {
            Button(L10n.text(draft.moving ? "allocation.cancel" : "allocation.move")) {
                draft = draft.moving ? .init() : initial ?? .init()
            }
            .buttonStyle(BrewButtonStyle())
            .accessibilityIdentifier("work-allocation-toggle")
        }
    }
}

struct WorkAllocationChoices: View {
    let options: [WorkStatusDefinition]
    let totals: [String: Double]
    let selectedID: String
    let select: (String) -> Void

    var body: some View {
        ForEach(options) { item in
            Button { select(item.id) } label: {
                Label {
                    Text(verbatim: WorkDurationInput.format(totals[item.id] ?? 0) + "\t" + item.title)
                } icon: {
                    Image(nsImage: item.menuSwatch(selected: item.id == selectedID)).renderingMode(.original)
                }
            }
        }
    }
}

struct WorkAllocationEditor: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    private var style: BrewVisualStyle { styleOverride ?? appearance.style }
    private var palette: BrewPalette { paletteOverride ?? appearance.palette }
    private var treatment: WorkStatusChartTreatment { style.skin.chartTreatment }
    let context: WorkAllocationContext
    @Binding var draft: WorkAllocationDraft
    @FocusState private var sliderFocused: Bool
    @State private var grabOffset: CGFloat?

    var body: some View {
        let totals = context.adjusted.totals
        let sources = context.categories.filter { (totals[$0.id] ?? 0) >= 0.5 }
        if let left = context.categories.first(where: { $0.id == draft.from }),
           let right = context.destinations.first(where: { $0.id == draft.to }) {
            splitEditor(left, right, sources: sources, totals: totals)
                .controlSize(.small).frame(maxWidth: .infinity).lineLimit(1)
        }
    }

    private func splitEditor(_ left: WorkStatusDefinition, _ right: WorkStatusDefinition,
                             sources: [WorkStatusDefinition], totals: [String: Double]) -> some View {
        let split = WorkAllocationSplit(left: totals[left.id] ?? 0, right: totals[right.id] ?? 0,
                                        canMoveBack: !left.id.isEmpty && left.isWorking && !left.archived)
        let parsed = try? WorkDurationInput.parse(draft.amount)
        let seconds = parsed ?? 0
        let invalid = parsed == nil ||
            (draft.reverse ? !split.canMoveBack || seconds > split.right.rounded() : seconds > split.left.rounded())
        let amount = invalid ? 0 : (draft.reverse ? -min(seconds, split.right) : min(seconds, split.left))
        let leftTime = split.left - amount
        let rightTime = split.right + amount
        let durationLabel = L10n.text("allocation.duration") + (amount == 0 ? "" :
            " · " + (amount < 0 ? right.title + " → " + left.title : left.title + " → " + right.title))
        let rightTint = left.color == right.color ? right.color.opacity(0.42) : right.color
        return VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 6) {
                activity(left, tint: left.color, value: leftTime, change: -amount, options: sources, totals: totals, leading: true)
                activity(right, tint: rightTint, value: rightTime, change: amount, options: context.destinations.filter { $0.id != left.id }, totals: totals, leading: false)
            }
            slider(split: split, left: left, right: right, rightTint: rightTint, value: leftTime)
            HStack(spacing: 6) {
                Button(L10n.text("allocation.half")) { draft.setChange(split.change(at: 0.5, snap: false)) }
                    .disabled(!split.canMoveBack && split.left < split.right)
                HStack(spacing: 4) {
                    flow(atLeft: true, visible: amount < 0)
                    TextField("", text: $draft.amount, prompt: Text(verbatim: "00:00:00"))
                        .labelsHidden().multilineTextAlignment(.center).monospacedDigit()
                        .textFieldStyle(BrewTextFieldStyle()).frame(width: 94)
                        .accessibilityLabel(Text(verbatim: durationLabel))
                        .accessibilityIdentifier("work-allocation-duration")
                        .help(Text(verbatim: durationLabel))
                    flow(atLeft: false, visible: amount > 0)
                }.layoutPriority(-1)
                Button(L10n.text("allocation.all")) { draft.setChange(split.all(reverse: draft.reverse)) }
                    .disabled(abs(split.all(reverse: draft.reverse)) < 0.5)
            }.buttonStyle(BrewButtonStyle()).minimumScaleFactor(0.78)
            if invalid {
                Text(L10n.text(parsed == nil ?
                               "ui.enter_hours_minutes_seconds_for_exa.62260422" : "allocation.insufficient"))
                    .foregroundStyle(.red).font(.callout).lineLimit(2)
            }
        }.frame(maxWidth: 510)
    }

    private func flow(atLeft: Bool, visible: Bool) -> some View {
        Color.clear.frame(minWidth: 31, maxWidth: .infinity, minHeight: 25, maxHeight: 25)
            .overlay(alignment: atLeft ? .trailing : .leading) {
                if visible {
                    WorkAllocationFlow(reverse: atLeft, tint: palette.color, treatment: treatment)
                }
            }
            .allowsHitTesting(false)
    }

    private func activity(_ status: WorkStatusDefinition, tint: Color, value: Double, change: Double, options: [WorkStatusDefinition],
                          totals: [String: Double], leading: Bool) -> some View {
        VStack(alignment: leading ? .leading : .trailing, spacing: 4) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 9, height: 9)
                Menu {
                    WorkAllocationChoices(options: options, totals: totals, selectedID: status.id) { id in
                        if leading {
                            let next = id == draft.to ? context.destinations.first { $0.id != id }?.id : draft.to
                            draft = WorkAllocationDraft(from: id, to: next)
                        } else {
                            draft = WorkAllocationDraft(from: draft.from, to: id)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(verbatim: status.title).lineLimit(1).truncationMode(.middle)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).brewMenuTheme()
                .accessibilityLabel(Text(verbatim: status.title)).help(Text(verbatim: status.title))
            }
            HStack(spacing: 5) {
                if !leading { changeMark(change) }
                Text(verbatim: WorkDurationInput.format(value)).font(.system(size: 20, weight: .semibold, design: style.skin.fontDesign))
                    .monospacedDigit().minimumScaleFactor(0.75)
                if leading { changeMark(change) }
            }
        }.frame(maxWidth: .infinity, alignment: leading ? .leading : .trailing)
    }

    @ViewBuilder
    private func changeMark(_ change: Double) -> some View {
        if change != 0 {
            Image(systemName: change > 0 ? "plus" : "minus")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(change > 0 ? palette.color : palette.secondary)
                .accessibilityHidden(true)
        }
    }

    private func slider(split: WorkAllocationSplit, left: WorkStatusDefinition, right: WorkStatusDefinition, rightTint: Color, value: Double) -> some View {
        let fraction = split.total > 0 ? value / split.total : 0
        let size: CGFloat = 28
        let neon = treatment == .neon
        let active = sliderFocused || grabOffset != nil
        let rail = BrewContour(style: style, radius: 7)
        let thumb = BrewContour(style: style, radius: 8)
        return GeometryReader { geo in
            let width = max(1, geo.size.width - size)
            let position = width * fraction
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    WorkStatusChartMaterial(shape: Rectangle(), color: left.color, treatment: treatment)
                        .frame(width: position + size / 2)
                    WorkStatusChartMaterial(shape: Rectangle(), color: rightTint, treatment: treatment)
                }
                .overlay {
                    if neon {
                        Canvas { context, size in
                            var gaps = Path()
                            for x in stride(from: 10.0, to: size.width, by: 11) {
                                gaps.move(to: CGPoint(x: x, y: 0))
                                gaps.addLine(to: CGPoint(x: x - 3, y: size.height))
                            }
                            context.stroke(gaps, with: .color(palette.canvas), lineWidth: 2)
                        }
                    }
                }
                .frame(height: neon ? 12 : 11).clipShape(rail)
                .overlay(rail.stroke(palette.color.opacity(neon ? 0.7 : 0.32), lineWidth: 1))
                .shadow(color: neon ? palette.color.opacity(active ? 0.48 : 0.18) : .clear, radius: 4)
                Capsule().fill(Color.primary.opacity(0.9)).frame(width: 2, height: 19)
                    .shadow(color: palette.canvas, radius: 1)
                    .offset(x: width * split.originalFraction + size / 2 - 1)
                thumb.fill(palette.canvas)
                    .overlay(thumb.fill(palette.color.opacity(active ? 0.22 : 0.08)))
                    .overlay {
                        HStack(spacing: 2) {
                            ForEach(0..<3) { _ in Capsule().fill(palette.color).frame(width: 2, height: 11) }
                        }
                    }
                    .overlay(thumb.stroke(palette.color, lineWidth: active ? 2 : 1.2))
                    .shadow(color: neon ? palette.color.opacity(0.55) : .black.opacity(0.22), radius: neon ? 5 : 2, y: 1)
                    .frame(width: size, height: size).offset(x: position)
            }.frame(maxHeight: .infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                sliderFocused = true
                let offset = gesture.startLocation.x - position - size / 2
                if grabOffset == nil { grabOffset = abs(offset) <= size / 2 ? offset : 0 }
                draft.setChange(split.change(at: (gesture.location.x - size / 2 - (grabOffset ?? 0)) / width))
            }.onEnded { _ in grabOffset = nil })
        }
        .frame(height: 32)
        .focusable().focused($sliderFocused).focusEffectDisabled()
        .onKeyPress(.leftArrow) { nudge(split, value: value, by: -60); return .handled }
        .onKeyPress(.rightArrow) { nudge(split, value: value, by: 60); return .handled }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("allocation.move"))
        .accessibilityIdentifier("work-allocation-slider")
        .accessibilityValue(Text(verbatim: left.title + " " + WorkDurationInput.format(value) + ", " + right.title + " " + WorkDurationInput.format(split.total - value)))
        .accessibilityAdjustableAction { direction in
            nudge(split, value: value, by: direction == .increment ? 60 : -60)
        }
        .help(L10n.text("allocation.drag"))
    }

    private func nudge(_ split: WorkAllocationSplit, value: Double, by seconds: Double) {
        guard split.total > 0 else { return }
        draft.setChange(split.change(at: (value + seconds) / split.total, snap: false))
    }
}

private struct WorkAllocationFlow: View {
    let reverse: Bool
    let tint: Color
    let treatment: WorkStatusChartTreatment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 24)) { frame in
                    chevrons(phase: frame.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2)
                }
            } else {
                chevrons(phase: nil)
            }
        }
        .frame(maxWidth: 54, maxHeight: 25)
        .scaleEffect(x: reverse ? -1 : 1, y: 1)
        .accessibilityHidden(true).allowsHitTesting(false)
    }

    private func chevrons(phase: Double?) -> some View {
        Canvas { context, size in
            let neon = treatment == .neon
            let count = neon && size.width > 41 ? 4 : 3
            let gap = min(11, size.width / CGFloat(count))
            let center = CGFloat(phase ?? -1) * CGFloat(count + 2) - 1
            let start = (size.width - CGFloat(count - 1) * gap) / 2
            for i in 0..<count {
                let peak: CGFloat = max(0, 1 - abs(center - CGFloat(i)) / 1.6)
                let x = start + CGFloat(i) * gap + peak
                let h = 6 + peak * 2.5
                var mark = Path()
                mark.move(to: CGPoint(x: x - 3, y: size.height / 2 - h))
                mark.addLine(to: CGPoint(x: x + 3, y: size.height / 2))
                mark.addLine(to: CGPoint(x: x - 3, y: size.height / 2 + h))
                let light = 0.34 + (phase == nil ? 0.65 : 0.26) * Double(i) / Double(count - 1)
                var layer = context
                if neon {
                    layer.addFilter(.shadow(color: tint.opacity(0.36 + Double(peak) * 0.64), radius: 2 + peak * 2))
                }
                let crisp = [.neon, .deco, .geometric, .stainedGlass, .collage].contains(treatment)
                layer.stroke(mark, with: .color(tint.opacity(min(1, light + Double(peak) * 0.86))),
                             style: StrokeStyle(lineWidth: 2.6 + peak * 1.2, lineCap: crisp ? .butt : .round, lineJoin: crisp ? .miter : .round))
            }
        }
    }
}
