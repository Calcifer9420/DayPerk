import SwiftUI

struct PrivacyPolicyView: View {
    static let sections = ["local", "auth", "network", "transfer", "retention", "changes"]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @ObservedObject private var appearance = AppearanceSettings.shared

    var body: some View {
        let style = styleOverride ?? appearance.style
        let palette = paletteOverride ?? style.palette(custom: appearance.theme)
        VStack(spacing: 0) {
            HStack {
                Text(L10n.text("privacy.policy.title")).font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
            }.padding(24)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(L10n.text("privacy.policy.intro"))
                    ForEach(Self.sections, id: \.self) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L10n.text("privacy.policy.\(section).title")).font(.headline)
                                .accessibilityAddTraits(.isHeader)
                            Text(L10n.text("privacy.policy.\(section).body"))
                        }
                    }
                }.font(.body).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled).padding(24)
            }.accessibilityIdentifier("privacy-policy-content")
            Divider()
            HStack {
                Spacer()
                Button(L10n.text("privacy.policy.done")) { dismiss() }
                    .keyboardShortcut(.cancelAction).buttonStyle(BrewButtonStyle(prominent: true))
                    .accessibilityIdentifier("privacy-policy-done")
            }.padding(16)
        }.frame(width: 620, height: 640)
            .background(palette.canvas).preferredColorScheme(palette.scheme).tint(palette.color)
            .fontDesign(style.skin.fontDesign)
    }
}
