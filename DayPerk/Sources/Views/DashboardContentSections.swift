import AppKit
import SwiftUI

enum DashboardContentPresentation {
    static let outerInset: CGFloat = 22
    static let contentInset: CGFloat = 16

    static func labelColor(style: BrewVisualStyle) -> Color {
        style.skin.controlsOnArtwork ? .primary.opacity(0.86) : .secondary
    }
}

struct DashboardContent<Goals: View>: View {
    @ObservedObject var appearance: AppearanceSettings
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    let today: WorkDayTotal
    let status: DashboardWorkStatus
    let registeredOvertime: Bool
    let caffeine: Binding<Bool>
    let linkCaffeine: Bool
    let working: Binding<Bool>
    let automation: WorkAutomationRules
    let allowsDirectWork: Bool
    let rate: String
    let rateHelp: InfoHelp
    let month: String
    let income: Double
    let balance: Double
    let balanceColor: Color
    let amount: (Double, Bool) -> String
    let pay: DashboardPaySummarySection
    let toolbar: DashboardToolbar
    @ViewBuilder let goals: () -> Goals

    var body: some View {
        let summary = today.trackingSummary(registeredOvertime: registeredOvertime)
        VStack(alignment: .leading, spacing: 20) {
            DashboardHeaderSection(appearance: appearance, earned: amount(today.earned, false), status: status)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["header"] = $1 }
            DashboardTrackingSection(appearance: appearance, summary: toolbar.showcaseEnabled ? WorkReportPresentation.maskNumbers(summary) : summary)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["tracking-summary"] = $1 }
            VStack(spacing: 16) {
                DashboardSwitchRow(appearance: appearance, title: L10n.text("ui.caffeine_keep_awake.06a5f5a3"),
                                   value: caffeine, help: InfoHelp(text: caffeineRuleExplanation))
                Divider()
                DashboardSwitchRow(appearance: appearance, title: L10n.text("ui.working_track_earnings.6c6c56ea"),
                    value: working, help: InfoHelp(text: trackingRuleExplanation), enabled: allowsDirectWork,
                    lockedReason: allowsDirectWork ? nil : L10n.text("workstatus.direct_work_toggle_locked"))
            }.padding(DashboardContentPresentation.contentInset).background(BrewDashboardSurface(appearance: appearance))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) {
                    $0["dashboard-controls-card"] = $1
                    $0["work-controls"] = $1
                }
            DashboardSummarySection(appearance: appearance, settled: today.settledAt != nil, settledTitle: settledTitle,
                settledValue: amount(abs(balance), true), settledColor: balanceColor,
                rate: { metric("ui.time_value_rate.7f5be965", value: rate, help: rateHelp, large: $0) },
                month: { metric("ui.monthly_time_value.f7582b0b", value: month, large: $0) },
                expected: { metric("ui.today_s_expected_income.2bf2322e", value: amount(income, false), large: $0) },
                balance: metric("dashboard.today_balance", value: amount(balance, true), color: balanceColor,
                    help: InfoHelp(text: L10n.text("ui.a_positive_balance_is_time_value_ga.546054ae"), maskValues: toolbar.showcaseEnabled), large: true))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["daily-summary"] = $1 }
            pay.transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["pay-summary"] = $1 }
            goals()
            toolbar
        }.padding(DashboardContentPresentation.outerInset).frame(width: 430)
    }

    private func metric(_ title: String, value: String, color: Color = .primary, help: InfoHelp? = nil, large: Bool) -> DashboardMetricView {
        DashboardMetricView(appearance: appearance, title: L10n.text(title), value: value,
            labelColor: DashboardContentPresentation.labelColor(style: styleOverride ?? appearance.style),
            valueColor: color, large: large, help: help)
    }

    private func ruleStatus(_ key: String, _ enabled: Bool) -> String {
        L10n.text(key) + ": " + L10n.text(enabled ? "ui.on.8da97ddd" : "ui.off.3fd47edc")
    }

    private var caffeineRuleExplanation: String {
        return [ruleStatus("ui.start_tracking_when_caffeine_turns.e1db1756", linkCaffeine && automation.caffeineStartsWork),
                ruleStatus("ui.extend_the_linking_window_by_thirty.b4c8c769", automation.caffeineBuffer),
                ruleStatus("ui.pause_when_caffeine_turns_off_outsi.fd0e9bc5", linkCaffeine && automation.caffeineStopsWork),
                L10n.text("ui.link_only_on_workdays_or_registered.b8e2acbb"),
                L10n.text("ui.disable_each_rule_in_work_linking_m.2cf23190")].joined(separator: "\n")
    }

    private var trackingRuleExplanation: String {
        return [ruleStatus("ui.discard_sessions_stopped_within_ten.2cfa4ab1", automation.discardShortSessions),
                ruleStatus("ui.count_pauses_resumed_within_ten_sec.e8e13e4d", automation.bridgeShortPauses),
                L10n.format("automation.seconds_summary", String(Int(automation.protectionInterval))),
                ruleStatus("ui.pause_on_screen_lock_display_sleep.f3dedfeb", automation.pauseOnSystemLock),
                L10n.text("ui.an_interruption_longer_than_five_se.1e22a9c9"),
                L10n.text("ui.set_each_rule_in_work_linking_data.35bfcb06")].joined(separator: "\n")
    }

    private var settledTitle: String {
        if balance > 0.005 { return L10n.text("ui.today_you_gained.8a4293b8") }
        if balance < -0.005 { return L10n.text("ui.unpaid_overtime_cost_you.7f80cfcd") }
        return L10n.text("ui.all_square_today.0635f05c")
    }
}

struct DashboardHeaderSection: View {
    @ObservedObject var appearance: AppearanceSettings
    var earned: String
    var status: DashboardWorkStatus
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride

    var body: some View {
        let palette = paletteOverride ?? appearance.palette
        let style = styleOverride ?? appearance.style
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
                .foregroundStyle(status == .unpaidOvertime ? palette.danger : status == .clockedOut ? palette.success : status == .paused ? DashboardContentPresentation.labelColor(style: style) : palette.color)
                .shadow(color: style.skin.statusHalo ? .white.opacity(0.95) : .clear, radius: 0.7)
                .lineLimit(1).minimumScaleFactor(0.6).allowsTightening(true)
                .background(BrewDashboardSurface(appearance: appearance, placement: .heading))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["dashboard-status"] = $1 }
                .frame(maxWidth: 150, alignment: .trailing)
        }.padding(.horizontal, DashboardContentPresentation.contentInset)
    }
}

struct DashboardTrackingSection: View {
    @ObservedObject var appearance: AppearanceSettings
    var summary: String
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let skin = (styleOverride ?? appearance.style).skin, palette = paletteOverride ?? appearance.palette
        HStack {
            Text(summary).font(.system(size: 14, weight: .medium))
                .foregroundStyle(skin.isPlain ? Color.secondary : Color.primary).monospacedDigit()
                .shadow(color: skin.trackingBacking == .blur ? palette.canvas.opacity(0.95) : .clear, radius: 0.8)
                .background {
                    if skin.trackingBacking == .blur {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(LinearGradient(colors: [palette.canvas.opacity(reduceTransparency ? 1 : 0.68),
                                palette.canvas.opacity(reduceTransparency ? 1 : 0.50)], startPoint: .leading, endPoint: .trailing))
                            .blur(radius: reduceTransparency ? 0 : 3)
                            .padding(.horizontal, -6).padding(.vertical, -3)
                    } else if skin.trackingBacking == .material {
                        BrewDashboardSurface(appearance: appearance, placement: .heading)
                    }
                }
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
    @Environment(\.brewVisualStyleOverride) private var styleOverride

    var body: some View {
        let color = DashboardContentPresentation.labelColor(style: styleOverride ?? appearance.style)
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
