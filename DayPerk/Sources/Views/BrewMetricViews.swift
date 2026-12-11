import SwiftUI

struct DashboardMetricView: View {
    @ObservedObject var appearance: AppearanceSettings
    var title: String
    var value: String
    var alignment: HorizontalAlignment = .center
    var labelColor: Color = .secondary
    var valueColor: Color = .primary
    var large = false
    var help: InfoHelp? = nil

    var body: some View {
        VStack(alignment: alignment, spacing: large ? 8 : 7) {
            HStack(spacing: 5) {
                Text(LocalizedStringKey(title)).font(.system(size: large ? 14 : 12, weight: large ? .medium : .regular)).foregroundStyle(labelColor).lineLimit(2).multilineTextAlignment(.center)
                if let help { help.frame(width: 18, height: 18) }
            }.frame(minHeight: 20)
            OverflowAmount(text: value, size: large ? 21 : 15, weight: large ? .semibold : .medium, alignment: .center).foregroundStyle(valueColor)
        }.frame(maxWidth: .infinity)
            .background(BrewDashboardSurface(appearance: appearance, placement: .readout))
    }
}

struct WorkReportMetricCard: View {
    @ObservedObject var appearance: AppearanceSettings
    var title: String
    var value: String
    var valueColor: Color = .primary
    var help: String? = nil

    var body: some View {
        VStack(alignment: .center, spacing: 10) {
            BrewSectionHeading(title: title, help: help).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text(value).font(.system(.title3, design: .monospaced).weight(.semibold)).foregroundStyle(valueColor).lineLimit(1).minimumScaleFactor(0.6)
        }.frame(maxWidth: .infinity, alignment: .center).padding(16)
            .background(BrewSurface(appearance: appearance))
    }
}
