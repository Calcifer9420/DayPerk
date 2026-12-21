import SwiftUI

struct BrewSection<Content: View>: View {
    let title: String
    let help: String?
    let content: Content

    init(_ title: String, help: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.help = help
        self.content = content()
    }

    var body: some View {
        Section {
            content
        } header: {
            BrewSectionHeading(title: title, help: help)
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

struct BrewSectionContentSurface: ViewModifier {
    var id: UUID? = nil
    func body(content: Content) -> some View { content }
}

struct BrewFormSurface: ViewModifier {
    func body(content: Content) -> some View { content }
}
