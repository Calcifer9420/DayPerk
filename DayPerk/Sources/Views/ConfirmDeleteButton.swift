import SwiftUI

struct ConfirmDeleteButton<Label: View>: View {
    var title: String
    var message: String?
    var action: () -> Void
    var label: Label
    @State private var showingConfirmation = false
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride

    init(_ title: String = L10n.text("ui.remove.c3812fc4"), message: String? = nil, action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.title = title
        self.message = message
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(role: .destructive) { showingConfirmation = true } label: {
            label.frame(minWidth: 28, minHeight: 28).contentShape(Rectangle()).foregroundStyle((paletteOverride ?? appearance.palette).danger)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .alert(title, isPresented: $showingConfirmation) {
            Button(title, role: .destructive, action: action)
            Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) {}
        } message: {
            if let message { Text(verbatim: message) }
        }
    }
}
