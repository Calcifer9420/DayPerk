import SwiftUI

struct BrewStylePicker: View {
    @ObservedObject var appearance: AppearanceSettings
    var artworkPrepared = true
    @FocusState private var focusedStyle: BrewVisualStyle?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.text(appearance.style == .custom ? "style.custom.title" : "style.active"))
                        .font(.headline)
                    Text(L10n.text("style.scope")).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                if appearance.style != .custom {
                    Button(L10n.text("style.custom.title"), systemImage: "slider.horizontal.3") { appearance.selectStyle(.custom) }
                        .accessibilityIdentifier("visual-style-custom")
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(BrewVisualStyle.presets) { style in
                    let p = style.palette(), selected = appearance.style == style
                    Button { appearance.selectStyle(style) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Group {
                                if artworkPrepared { BrewStyleThumbnail(style: style) }
                                else { p.canvas }
                            }.frame(height: 64)
                            HStack(alignment: .top, spacing: 4) {
                                Text(style.title).font(.system(size: 12, weight: .semibold, design: style.fontDesign))
                                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                    .frame(minHeight: 28, alignment: .topLeading)
                                Spacer(minLength: 0)
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected ? p.color : p.border).font(.system(size: 13))
                            }
                            Text(style.detail).font(.system(size: 11)).foregroundStyle(.secondary)
                                .lineLimit(2).frame(maxWidth: .infinity, minHeight: 26, alignment: .topLeading)
                        }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                            .foregroundStyle(.primary).background(p.surface, in: BrewContour(style: style, radius: 10))
                            .overlay(BrewContour(style: style, radius: 10).stroke(selected || focusedStyle == style ? p.color : p.border, lineWidth: selected || focusedStyle == style ? 2 : 0.7))
                            .environment(\.colorScheme, p.scheme).contentShape(Rectangle())
                    }.buttonStyle(.plain).focused($focusedStyle, equals: style).accessibilityLabel(style.title + "，" + style.detail)
                        .accessibilityValue(selected ? L10n.text("style.selected") : "")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("visual-style-" + style.rawValue)
                }
            }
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
                    .overlay(BrewContour(style: style).stroke(p.secondary.opacity(0.7), lineWidth: style.borderWidth))
                BrewContour(style: style, radius: 8).fill(p.color.opacity(0.25)).frame(width: 22, height: 12)
                    .overlay(alignment: .trailing) { BrewContour(style: style).fill(p.color).frame(width: 8, height: 8).padding(2) }
            }.padding(.horizontal, 10)
        }.clipShape(BrewContour(style: style)).accessibilityHidden(true)
    }
}
