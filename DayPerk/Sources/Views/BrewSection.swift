import SwiftUI

struct BrewTextLegibility: ViewModifier {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride

    func body(content: Content) -> some View {
        let style = styleOverride ?? appearance.style
        let palette = paletteOverride ?? appearance.palette
        if style.skin.legibility == .plate {
            content.foregroundStyle(Color.primary)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(palette.surface.opacity(0.97), in: BrewContour(style: style, radius: 5))
        } else {
            content.shadow(color: style.skin.legibility == .halo ? palette.surface.opacity(0.98) : .clear, radius: 0.8)
        }
    }
}

struct BrewSection<Content: View>: View {
    private let header: AnyView
    let content: Content
    @State private var surfaceID = UUID()

    init(_ title: String, help: String? = nil, @ViewBuilder content: () -> Content) {
        self.header = AnyView(BrewSectionHeading(title: title, help: help))
        self.content = content()
    }

    init(@ViewBuilder content: () -> Content) {
        self.header = AnyView(EmptyView())
        self.content = content()
    }

    init<Header: View>(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.header = AnyView(header())
        self.content = content()
    }

    var body: some View {
        Section {
            content.modifier(BrewSectionContentSurface(id: surfaceID))
        } header: {
            header.modifier(BrewTextLegibility())
        }
    }
}

struct BrewSectionContentSurface: ViewModifier {
    let id: UUID?
    @State private var fallbackID = UUID()

    init(id: UUID? = nil) { self.id = id }

    func body(content: Content) -> some View {
        content.anchorPreference(key: BrewSectionBounds.self, value: .bounds) { [id ?? fallbackID: [$0]] }
    }
}

private struct BrewSectionBounds: PreferenceKey {
    static var defaultValue: [UUID: [Anchor<CGRect>]] { [:] }

    static func reduce(value: inout [UUID: [Anchor<CGRect>]], nextValue: () -> [UUID: [Anchor<CGRect>]]) {
        value.merge(nextValue(), uniquingKeysWith: +)
    }
}

struct BrewFormSurface: ViewModifier {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride

    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(BrewSectionBounds.self) { sections in
            GeometryReader { geometry in
                if (styleOverride ?? appearance.style).skin.sectionSurfaces {
                    ForEach(Array(sections.keys), id: \.self) { id in
                        let contentBounds = (sections[id] ?? []).reduce(CGRect.null) { $0.union(geometry[$1]) }
                        if !contentBounds.isNull, contentBounds.width > 0, contentBounds.height > 0, contentBounds.width.isFinite, contentBounds.height.isFinite {
                            let bounds = contentBounds.insetBy(dx: -10, dy: -10)
                            BrewSurface(appearance: appearance)
                                .frame(width: bounds.width, height: bounds.height)
                                .position(x: bounds.midX, y: bounds.midY)
                        }
                    }
                }
            }.clipped().allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

struct BrewSectionHeading: View {
    let title: String
    var help: String?

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            if let help {
                InfoHelp(text: help, preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
            }
        }
    }
}

struct BrewCardBackground: ViewModifier {
    var fill: Color
    var radius: CGFloat = 10
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride

    func body(content: Content) -> some View {
        let style = styleOverride ?? appearance.style, palette = paletteOverride ?? appearance.palette
        let shape = BrewContour(style: style, radius: radius)
        content.background(fill, in: shape)
            .overlay(shape.stroke(palette.border, lineWidth: style.skin.borderWidth).allowsHitTesting(false))
    }
}

extension View {
    func brewCard(fill: Color, radius: CGFloat = 10) -> some View {
        modifier(BrewCardBackground(fill: fill, radius: radius))
    }
}
