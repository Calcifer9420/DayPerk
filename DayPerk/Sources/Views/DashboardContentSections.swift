import AppKit
import SwiftUI

enum DashboardContentPresentation {
    static let outerInset: CGFloat = 22
    static let contentInset: CGFloat = 16

    static let labelColor: Color = .secondary
}

struct DashboardHeaderSection: View {
    @ObservedObject var appearance: AppearanceSettings
    var earned: String
    var status: DashboardWorkStatus
    @Environment(\.brewPaletteOverride) private var paletteOverride

    var body: some View {
        let palette = paletteOverride ?? appearance.palette
        HStack(alignment: .center) {
            OverflowAmount(text: earned, size: 38, weight: .medium)
                .foregroundStyle(palette.color)
                .background(alignment: .leading) {
                    GeometryReader { geometry in
                        BrewDashboardSurface(appearance: appearance, placement: .heading)
                            .frame(width: min(geometry.size.width, OverflowAmount.width(earned, size: 38, weight: .medium)))
                    }
                }
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-earned"] = $1 }
            Spacer()
            Text(L10n.text(status.titleKey)).font(.system(size: 21, weight: .medium))
                .foregroundStyle(status == .unpaidOvertime ? palette.danger : status == .clockedOut ? palette.success : status == .paused ? .gray : palette.color)
                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                .background(BrewDashboardSurface(appearance: appearance, placement: .heading))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-status"] = $1 }
        }.padding(.horizontal, DashboardContentPresentation.contentInset)
    }
}

struct DashboardTrackingSection: View {
    @ObservedObject var appearance: AppearanceSettings
    var summary: String
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack {
            Text(summary).font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.secondary).monospacedDigit()

                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-tracking-label"] = $1 }
            Spacer()
        }.padding(.horizontal, DashboardContentPresentation.contentInset)
    }
}

struct DashboardSwitchRow: View {
    @ObservedObject var appearance: AppearanceSettings
    var title: String
    @Binding var value: Bool
    var help: InfoHelp
    var enabled = true
    var lockedReason: String? = nil

    var body: some View {
        HStack {
            HStack(spacing: 8) {
                Text(LocalizedStringKey(title)).font(.headline)
                help.frame(width: 18, height: 18)
            }.background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-switch-label." + title] = $1 }
            Spacer(minLength: 12)
            if !enabled {
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel(lockedReason ?? title).help(lockedReason ?? title)
            }
            Toggle(LocalizedStringKey(title), isOn: $value).labelsHidden().toggleStyle(BrewToggleStyle(showsLabel: false))
                .accessibilityLabel(Text(LocalizedStringKey(title))).fixedSize()
                .disabled(!enabled).saturation(enabled ? 1 : 0)
                .accessibilityHint(!enabled ? lockedReason ?? "" : "")
                .help(!enabled ? lockedReason ?? "" : "")
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-switch-control." + title] = $1 }
        }
    }
}

struct DashboardSummarySection<Rate: View, Month: View, Expected: View, Balance: View>: View {
    @ObservedObject var appearance: AppearanceSettings
    var settled: Bool
    var settledTitle: String
    var settledValue: String
    var settledColor: Color
    var rate: (Bool) -> Rate
    var month: (Bool) -> Month
    var expected: (Bool) -> Expected
    var balance: Balance

    var body: some View {
        ZStack {
            VStack(spacing: 14) {
                GeometryReader { geometry in
                    let measuredValue = OverflowAmount.width(settledValue, size: 30, weight: .semibold)
                    let titleWidth = min((settledTitle as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 18, weight: .semibold)]).width + 2,
                                         geometry.size.width - min(measuredValue, geometry.size.width * 0.6) - 12)
                    let valueWidth = min(measuredValue, geometry.size.width - titleWidth - 12)
                    HStack(spacing: 12) {
                        Text(settledTitle).font(.system(size: 18, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85)
                            .multilineTextAlignment(.trailing).frame(width: titleWidth, alignment: .trailing)
                        OverflowAmount(text: settledValue, size: 30).foregroundStyle(settledColor).frame(width: valueWidth)
                    }.fixedSize(horizontal: true, vertical: false)
                        .background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                        .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in
                            if settled { value["daily-balance"] = anchor }
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .center)
                }.frame(height: 48)
                Divider()
                HStack(alignment: .top, spacing: 12) { rate(false); month(false); expected(false) }
            }.opacity(settled ? 1 : 0).allowsHitTesting(settled).accessibilityHidden(!settled)
            VStack(spacing: 14) {
                HStack(alignment: .lastTextBaseline, spacing: 16) { rate(true); month(true) }
                HStack(alignment: .lastTextBaseline, spacing: 16) {
                    expected(true)
                    balance.transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in
                        if !settled { value["daily-balance"] = anchor }
                    }
                }
            }.opacity(settled ? 0 : 1).allowsHitTesting(!settled).accessibilityHidden(settled)
        }.padding(DashboardContentPresentation.contentInset).background(BrewDashboardSurface(appearance: appearance))
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-daily-card"] = $1 }
    }
}

struct DashboardPaySummarySection: View {
    @ObservedObject var appearance: AppearanceSettings
    var estimate: String
    var estimateSize: CGFloat = 17
    var paydayLabel: String
    var help: InfoHelp
    var openPaySchedule: () -> Void

    var body: some View {
        let color = DashboardContentPresentation.labelColor
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 8) {
                    Text(L10n.text("ui.estimated_take_home_pay.c2558b90")).font(.caption).foregroundStyle(color)
                    help.frame(width: 18, height: 18)
                }.background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                    .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-pay-label"] = $1 }
                Spacer()
                Button(action: openPaySchedule) {
                    HStack(spacing: 6) {
                        Text(L10n.text("ui.payday.3ea9afa9")).font(.caption).foregroundStyle(color)
                        Text(paydayLabel).font(.caption).monospacedDigit()
                        Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).help(L10n.text("ui.pay_schedule.40744a36"))
                    .accessibilityLabel(L10n.text("ui.pay_schedule.40744a36")).accessibilityValue(paydayLabel)
                    .background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                    .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-payday"] = $1 }
            }
            OverflowAmount(text: estimate, size: estimateSize, weight: .medium)
                .background(alignment: .leading) {
                    GeometryReader { geometry in
                        BrewDashboardSurface(appearance: appearance, placement: .readout)
                            .frame(width: min(geometry.size.width, OverflowAmount.width(estimate, size: estimateSize, weight: .medium)))
                    }
                }
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-pay-value"] = $1 }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, DashboardContentPresentation.contentInset)
            .background(BrewDashboardSurface(appearance: appearance, placement: .estimate))
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-pay-card"] = $1 }
    }
}
