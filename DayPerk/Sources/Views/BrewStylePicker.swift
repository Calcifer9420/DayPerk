import SwiftUI

enum BrewAppearanceMode: Hashable {
    case custom, preset
}

struct BrewStylePicker<Customization: View>: View {
    @ObservedObject var appearance: AppearanceSettings
    var artworkPrepared = true
    var customization: Customization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var preferredPreset: BrewVisualStyle
    @FocusState private var focusedStyle: BrewVisualStyle?
    @State private var hoveredStyle: BrewVisualStyle?
    @State private var requestedStyle: BrewVisualStyle?
    @State private var selectionTask: Task<Void, Never>?

    init(appearance: AppearanceSettings, artworkPrepared: Bool = true, @ViewBuilder customization: () -> Customization) {
        self.appearance = appearance
        self.artworkPrepared = artworkPrepared
        self.customization = customization()
        _preferredPreset = State(initialValue: appearance.style.skin.isCustomizable ? BrewVisualStyle.presets[0] : appearance.style)
    }

    private var mode: Binding<BrewAppearanceMode> {
        Binding(get: { (requestedStyle ?? appearance.style).skin.isCustomizable ? .custom : .preset }, set: {
            requestStyle($0 == .custom ? .custom : preferredPreset)
        })
    }

    var body: some View {
        let custom = (requestedStyle ?? appearance.style).skin.isCustomizable
        VStack(alignment: .leading, spacing: 14) {
            BrewSegmentedControl(title: L10n.text("style.title"), selection: mode, options: [
                .init(value: BrewAppearanceMode.custom, title: L10n.text("style.custom.title")),
                .init(value: BrewAppearanceMode.preset, title: L10n.text("style.preset.title")),
            ], showsLabel: false)
                .frame(maxWidth: .infinity)
                .transaction { $0.animation = nil }
                .accessibilityIdentifier("visual-style-mode")
            BrewStyleOptionsLayout(progress: custom ? 0 : 1) {
                VStack(alignment: .leading, spacing: 14) { customization }
                    .transaction { $0.animation = nil }
                    .opacity(custom ? 1 : 0).disabled(!custom).allowsHitTesting(custom).accessibilityHidden(!custom)
                presetGrid.transaction { $0.animation = nil }
                    .opacity(custom ? 0 : 1).disabled(custom).allowsHitTesting(!custom).accessibilityHidden(custom)
            }.clipped().animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: custom)
        }.frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: appearance.style) { _, style in if !style.skin.isCustomizable { preferredPreset = style } }
    }

    private var presetGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(BrewVisualStyle.presets) { style in
                    let p = style.palette(), selected = (requestedStyle ?? appearance.style) == style
                    VStack(alignment: .leading, spacing: 6) {
                        Button { requestStyle(style) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                            Group {
                                if artworkPrepared { BrewStyleThumbnail(style: style) }
                                else { p.canvas }
                            }.frame(height: 64)
                            HStack(alignment: .top, spacing: 4) {
                                Text(style.title).font(.system(size: 12, weight: .semibold, design: style.skin.fontDesign))
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    .frame(minHeight: 28, alignment: .topLeading)
                                Spacer(minLength: 0)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 13))
                                    .foregroundStyle(selected ? p.color : p.border).frame(width: 14, height: 14)
                            }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).focused($focusedStyle, equals: style).accessibilityLabel(style.title + "，" + style.detail)
                            .accessibilityValue(selected ? L10n.text("style.selected") : "")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("visual-style-" + style.rawValue)
                        HStack(alignment: .bottom, spacing: 6) {
                            Text(style.detail).font(.system(size: 11)).foregroundStyle(.secondary)
                                .lineLimit(2).frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
                            BrewStylePreviewButton(style: style)
                                .environment(\.brewVisualStyleOverride, style)
                                .environment(\.brewPaletteOverride, p)
                        }
                    }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(.primary).background(p.surface, in: BrewContour(style: style, radius: 10))
                        .overlay(BrewContour(style: style, radius: 10).stroke(selected || focusedStyle == style ? p.color : p.border, lineWidth: selected || focusedStyle == style ? 2 : 0.7).allowsHitTesting(false))
                        .overlay(BrewInteractionAccent(treatment: style.skin.chartTreatment, palette: p,
                            active: hoveredStyle == style || focusedStyle == style)
                            .clipShape(BrewContour(style: style, radius: 10)))
                        .onHover { hoveredStyle = $0 ? style : hoveredStyle == style ? nil : hoveredStyle }
                        .environment(\.colorScheme, p.scheme)
                }
        }
    }

    private func requestStyle(_ style: BrewVisualStyle) {
        guard requestedStyle != style, requestedStyle != nil || appearance.style != style else { return }
        selectionTask?.cancel()
        requestedStyle = style
        let request = appearance.beginStyleSelection()
        let appearance = appearance, animated = !reduceMotion
        selectionTask = Task {
            guard await BrewArtworkQueue.run({ BrewStyleArtworkPreparation.prepare(style) }) != nil, !Task.isCancelled else { return }
            withAnimation(animated ? .easeInOut(duration: 0.2) : nil) {
                appearance.selectStyle(style, request: request)
                requestedStyle = nil
            }
        }
    }
}

struct BrewStylePreviewButton: View {
    let style: BrewVisualStyle
    @State private var previewingStyle: BrewVisualStyle?

    var body: some View {
        Button { previewingStyle = style } label: {
            Image(systemName: "eye").frame(width: 16, height: 16)
        }.buttonStyle(BrewButtonStyle()).controlSize(.small)
            .help(L10n.text("style.preview"))
            .accessibilityLabel(L10n.format("style.preview.title", style.title))
            .accessibilityIdentifier("visual-style-preview-" + style.rawValue)
            .sheet(item: $previewingStyle) { BrewStylePreviewView(style: $0) }
    }
}

extension BrewStylePicker where Customization == EmptyView {
    init(appearance: AppearanceSettings, artworkPrepared: Bool = true) {
        self.init(appearance: appearance, artworkPrepared: artworkPrepared) { EmptyView() }
    }
}

struct BrewStyleOptionsLayout: Layout {
    var progress: Double
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        let phase = min(1, max(0, progress))
        return CGSize(width: proposal.width ?? max(sizes[0].width, sizes[1].width),
            height: sizes[0].height + (sizes[1].height - sizes[0].height) * phase)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            view.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

struct BrewStyleThumbnail: View {
    var style: BrewVisualStyle
    var body: some View {
        let p = style.palette()
        ZStack {
            p.canvas
            BrewStyleBackdrop(style: style, palette: p).environment(\.brewArtworkPixelSize, 512)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Capsule().fill(p.color).frame(width: 36, height: 4)
                    Capsule().fill(p.color.opacity(0.3)).frame(width: 52, height: 3)
                }
                Spacer(minLength: 0)
                BrewContour(style: style).fill(p.color).frame(width: 30, height: 16)
                    .overlay(BrewContour(style: style).stroke(p.secondary.opacity(0.7), lineWidth: style.skin.borderWidth))
                BrewContour(style: style, radius: 8).fill(p.color.opacity(0.25)).frame(width: 22, height: 12)
                    .overlay(alignment: .trailing) { BrewContour(style: style).fill(p.color).frame(width: 8, height: 8).padding(2) }
            }.padding(.horizontal, 10)
        }.clipShape(BrewContour(style: style)).accessibilityHidden(true)
    }
}
