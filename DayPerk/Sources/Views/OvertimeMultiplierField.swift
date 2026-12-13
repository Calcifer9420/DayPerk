import SwiftUI

struct OvertimeMultiplierField: View {
    @Binding var text: String
    var locale: Locale
    @ScaledMetric(relativeTo: .body) private var inputWidth = 60.0

    var body: some View {
        HStack(spacing: 6) {
            TextField("", text: Binding(get: { text }, set: {
                text = OvertimeRateInput.editedText($0, replacing: text, locale: locale)
            }))
                .labelsHidden().accessibilityLabel(L10n.text("ui.multiplier.205f1483"))
                .multilineTextAlignment(.trailing).monospacedDigit().textFieldStyle(BrewTextFieldStyle())
                .frame(width: inputWidth)
            Text(L10n.text("ui.message.16729fb4")).font(.caption).foregroundStyle(.secondary)
        }
    }
}
