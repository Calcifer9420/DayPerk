import SwiftUI

struct PrivacyPolicyView: View {
    static let sections = ["scope", "local", "auth", "network", "transfer", "changes"]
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
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(Self.sections.enumerated()), id: \.element) { index, section in
                        if index > 0 { Divider() }
                        let prefix = "privacy.policy.\(section)"
                        VStack(alignment: .leading, spacing: 10) {
                            Text(verbatim: "\(Self.numeral(index + 1)).  \(L10n.text(prefix + ".title"))")
                                .font(.title3.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                            Text(L10n.text(prefix + ".body"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .font(.body.weight(.regular))
                .lineSpacing(4)
                .textSelection(.enabled)
                .padding(24)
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

    static func numeral(_ number: Int) -> String {
        let units = ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
        return String(repeating: "X", count: number / 10) + units[number % 10]
    }
}
