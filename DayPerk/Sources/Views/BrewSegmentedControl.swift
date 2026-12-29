import AppKit
import SwiftUI

private struct SegmentRow: Layout {
    private let spacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let count = CGFloat(subviews.count)
        let gaps = spacing * (count - 1)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            ?? (subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0) * count + gaps
        let cell = ProposedViewSize(width: max(0, width - gaps) / count, height: nil)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(cell).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let step = (bounds.width + spacing) / CGFloat(subviews.count)
        let cell = ProposedViewSize(width: max(0, step - spacing), height: bounds.height)
        for (index, view) in subviews.enumerated() {
            view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * step, y: bounds.minY), anchor: .topLeading, proposal: cell)
        }
    }
}

struct BrewSegmentedControl<Value: Hashable>: View {
    struct Option: Identifiable {
        var value: Value
        var title: String
        var accent: Color? = nil
        var id: Value { value }
    }

    var title: String
    @Binding var selection: Value
    var options: [Option]
    var showsLabel = true
    var accent: Color? = nil
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.layoutDirection) private var layoutDirection
    @FocusState private var focused: Value?
    @State private var hovered: Value?

    var body: some View {
        HStack(spacing: 12) {
            if showsLabel { Text(title); Spacer(minLength: 12) }
            segments
        }.accessibilityElement(children: .contain).accessibilityLabel(title)
    }

    private var segments: some View {
        let style = styleOverride ?? appearance.style, palette = paletteOverride ?? appearance.palette
        let compact = controlSize == .small || controlSize == .mini
        let inset: CGFloat = options.count >= 4 ? 5 : (compact ? 8 : 10)
        return SegmentRow {
            ForEach(options) { option in
                let selected = option.value == selection
                let tint = option.accent ?? accent ?? palette.color
                let shape = BrewContour(style: style, radius: 6)
                Button {
                    selectOption(option.value)
                } label: {
                    Text(option.title).font(.system(size: compact ? 12 : 13, weight: selected ? .semibold : .medium, design: style.skin.fontDesign))
                        .lineLimit(2).multilineTextAlignment(.center)
                        .allowsTightening(true).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, minHeight: compact ? 14 : 16, maxHeight: .infinity)
                        .padding(.horizontal, inset).padding(.vertical, compact ? 4 : 5)
                        .foregroundStyle(selected ? Self.readableForeground(for: tint) : option.accent == nil ? .primary : tint)
                        .background {
                            shape.fill(selected ? tint : palette.surface)
                            if !selected { shape.fill(tint.opacity(hovered == option.value ? 0.16 : 0.05)) }
                        }
                        .overlay(shape.stroke(tint.opacity(selected || focused == option.value ? 0.8 : 0.22), lineWidth: focused == option.value ? 2 : style.skin.borderWidth))
                        .overlay(BrewInteractionAccent(treatment: style.skin.chartTreatment, palette: palette,
                            active: enabled && (selected || hovered == option.value || focused == option.value)).clipShape(shape))
                        .contentShape(shape)
                }.buttonStyle(.plain).focused($focused, equals: option.value)
                    .onHover { hovered = $0 ? option.value : nil }
                    .accessibilityLabel(option.title).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(2)
            .background(palette.color.opacity(0.07), in: BrewContour(style: style, radius: 8))
            .opacity(enabled ? 1 : 0.4)
            .onMoveCommand { direction in
                guard enabled, direction == .left || direction == .right else { return }
                let forward = (direction == .right) == (layoutDirection == .leftToRight)
                if let next = Self.destination(current: focused ?? selection, values: options.map(\.value), offset: forward ? 1 : -1) {
                    selectOption(next); focused = next
                }
            }
            .onChange(of: selection) { _, value in if focused != nil { focused = value } }
            .animation(nil, value: selection)
    }

    func selectOption(_ value: Value) {
        guard value != selection else { return }
        selection = value
    }

    static func destination(current: Value, values: [Value], offset: Int) -> Value? {
        guard !values.isEmpty else { return nil }
        guard let index = values.firstIndex(of: current) else { return values.first }
        return values[min(values.count - 1, max(0, index + offset))]
    }

    static func readableForeground(for color: Color) -> Color {
        guard let value = NSColor(color).usingColorSpace(.sRGB) else { return .white }
        func linear(_ component: CGFloat) -> Double {
            let v = Double(component)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(value.redComponent) + 0.7152 * linear(value.greenComponent) + 0.0722 * linear(value.blueComponent)
        return luminance > 0.179 ? .black : .white
    }
}
