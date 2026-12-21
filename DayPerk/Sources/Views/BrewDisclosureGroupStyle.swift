import SwiftUI

struct BrewDisclosureGroupStyle: DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Button {
                    configuration.isExpanded.toggle()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                }.buttonStyle(.plain).accessibilityHidden(true)
                configuration.label
                    .contentShape(Rectangle())
                    .onTapGesture { configuration.isExpanded.toggle() }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { configuration.isExpanded.toggle() }
            .focusable(interactions: .activate)
            .onKeyPress(.space) { configuration.isExpanded.toggle(); return .handled }
            .onKeyPress(.return) { configuration.isExpanded.toggle(); return .handled }
            BrewDisclosureContent(fraction: configuration.isExpanded ? 1 : 0) {
                VStack(alignment: .leading, spacing: 12) {
                    configuration.content
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10).padding(.leading, 16)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: configuration.isExpanded)
    }
}

struct BrewDisclosureContent<Content: View>: View {
    var fraction: CGFloat
    @ViewBuilder var content: Content
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        content.fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            .frame(height: contentHeight * fraction, alignment: .top)
            .clipped()
            .allowsHitTesting(fraction == 1)
            .accessibilityHidden(fraction == 0)
    }
}
