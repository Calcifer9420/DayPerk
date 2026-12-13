import SwiftUI

enum BrewStylePreviewHighlightArea: String, CaseIterable {
    case material, controls, charts
}

extension BrewVisualStyle {
    func previewHighlightKey(_ area: BrewStylePreviewHighlightArea) -> String {
        "style.preview.highlight.\(rawValue).\(area.rawValue)"
    }

    var previewHighlights: String {
        BrewStylePreviewHighlightArea.allCases.map { L10n.text(previewHighlightKey($0)) }.joined(separator: " · ")
    }
}

struct BrewStylePreviewKeyword: View {
    let style: BrewVisualStyle

    var body: some View {
        Text(style.previewHighlights).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            .accessibilityIdentifier("visual-style-highlights")
            .allowsHitTesting(false)
    }
}
