import SwiftUI

struct DashboardToolbar: View {
    var privacyHidden: Bool
    var showcaseEnabled: Bool
    var clockOutTitle: String
    var canClockOut = true
    var isAuthenticating = false
    var status: AnyView? = nil
    var correctTime: () -> Void = {}
    var openSettings: () -> Void
    var lock: () -> Void
    var togglePrivacy: () -> Void
    var clockOut: () -> Void
    var toggleShowcase: () -> Void
    var quit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            icon("slider.horizontal.3", title: L10n.text("ui.settings.df3d58c7"), action: openSettings)
                .accessibilityIdentifier("dashboard-settings")
            icon("lock.fill", title: L10n.text("ui.lock_all.32e12e99"), action: lock)
            icon(privacyHidden ? "eye" : "eye.slash",
                title: L10n.text(privacyHidden ? "ui.show_sensitive.43068b4c" : "ui.hide_sensitive.f436386c"), action: togglePrivacy)
            icon("clock.arrow.circlepath", title: L10n.text("correction.quick"), action: correctTime)
                .accessibilityIdentifier("dashboard-correct-time")
            if let status { status }
            Spacer(minLength: 0)
            Button(clockOutTitle, action: clockOut).buttonStyle(BrewButtonStyle(prominent: true))
                .fixedSize(horizontal: true, vertical: false).disabled(!canClockOut)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["clock-out"] = $1 }
            icon("camera", title: L10n.text("report.showcase"), prominent: showcaseEnabled, action: toggleShowcase)
                .disabled(isAuthenticating).help(L10n.text("dashboard.showcase_help"))
                .accessibilityIdentifier("showcase-mode")
                .accessibilityValue(L10n.text(showcaseEnabled ? "report.showcase_on" : "report.showcase_off"))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["showcase"] = $1 }
            icon("power", title: L10n.text("ui.quit.498e1d59"), role: .destructive, action: quit)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["quit"] = $1 }
        }.controlSize(.small).lineLimit(1)
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["footer"] = $1 }
    }

    private func icon(_ symbol: String, title: String, prominent: Bool = false, role: ButtonRole? = nil,
                      action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: symbol).labelStyle(.iconOnly).frame(width: 16, height: 16)
        }.buttonStyle(BrewButtonStyle(prominent: prominent)).help(title).accessibilityLabel(title)
    }
}

struct CorrectionSteps: DynamicProperty {
    @AppStorage("quick.minusOuter") var minusOuter = 30
    @AppStorage("quick.minusInner") var minusInner = 1
    @AppStorage("quick.plusInner") var plusInner = 1
    @AppStorage("quick.plusOuter") var plusOuter = 30

    static func minutes(_ value: Int) -> Int { min(1440, max(1, value)) }

    var values: [Int] {
        [-Self.minutes(minusOuter), -Self.minutes(minusInner), Self.minutes(plusInner), Self.minutes(plusOuter)]
    }
    static func validated(_ fields: [String]) -> [Int]? {
        let values = fields.compactMap { text -> Int? in
            guard text.utf8.allSatisfy({ (48...57).contains($0) }),
                  let value = Int(text), (1...1440).contains(value) else { return nil }
            return value
        }
        return fields.count == 4 && values.count == 4 ? values : nil
    }
}

struct CorrectionStepsEditor: View {
    var steps = CorrectionSteps()
    @State private var draft: [String]?
    @State private var invalid = false

    private var fields: [String] { draft ?? steps.values.map { String(abs($0)) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.text("steps.title"))
                InfoHelp(text: L10n.text("steps.help")).frame(width: 18, height: 18)
                Spacer()
                if draft != nil {
                    Button(L10n.text("ui.cancel.2cd0f3be")) { draft = nil; invalid = false }
                    Button(L10n.text("ui.save_settings.6e584e3d"), action: save)
                }
            }
            HStack(spacing: 8) {
                Text(L10n.text("steps.less"))
                field(0)
                field(1)
                Spacer().frame(width: 12)
                Text(L10n.text("steps.more"))
                field(2)
                field(3)
            }
            if invalid { Text(L10n.text("steps.invalid")).font(.caption).foregroundStyle(.red) }
        }
    }

    private func field(_ index: Int) -> some View {
        HStack(spacing: 3) {
            Text(verbatim: index < 2 ? "−" : "+")
            TextField("", text: Binding(get: { fields[index] }, set: { value in
                var next = fields
                next[index] = value
                draft = next
                invalid = false
            }))
            .labelsHidden().multilineTextAlignment(.trailing)
            .monospacedDigit().textFieldStyle(BrewTextFieldStyle()).frame(width: 44)
            .accessibilityLabel(Text(verbatim: "\(L10n.text(index < 2 ? "steps.less" : "steps.more")) \(index % 2 + 1) · min"))
            .onSubmit(save)
            Text(L10n.text("minute")).font(.caption).foregroundStyle(.secondary).fixedSize()
        }
    }

    private func save() {
        guard let values = CorrectionSteps.validated(fields) else { invalid = true; return }
        steps.minusOuter = values[0]
        steps.minusInner = values[1]
        steps.plusInner = values[2]
        steps.plusOuter = values[3]
        draft = nil
        invalid = false
    }
}

struct QuickTimeCorrection: View {
    var steps = CorrectionSteps()
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var appearance = AppearanceSettings.shared
    let day: String
    let dismiss: () -> Void
    @State private var draft = QuickTimeDraft()
    @State private var error: String?
    @State private var target: Double?

    private var recorded: Double { model.tracking.state.days.first { $0.id == day }?.seconds ?? 0 }
    private var seconds: Double? { draft.seconds(recorded: recorded) }

    private var adjustments: some View {
        HStack(spacing: 6) {
            ForEach(0..<4) { index in
                let minutes = steps.values[index]
                let duration = abs(minutes) == 60 ? "1 h" : "\(abs(minutes)) min"
                let label = minutes < 0 ? "−" + duration : "+" + duration
                Button { draft.adjust(minutes, recorded: recorded) } label: {
                    Text(verbatim: minutes < 0 ? "<<" + label : label + ">>")
                        .font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                }.buttonStyle(BrewButtonStyle()).disabled(seconds == nil)
                    .accessibilityLabel(Text(verbatim: label))
                    .onHover { inside in
                        draft.hover(minutes, inside: inside)
                    }
            }
        }
    }

    private func save() {
        guard let seconds, day == model.businessTodayKey, !model.access.isDataLocked else { return }
        do {
            try model.correctWorkTime(day, seconds: seconds)
            dismiss()
            ActionToastCenter.shared.show(L10n.text("correction.actual_saved"))
        } catch { self.error = L10n.message(error) }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).onTapGesture(perform: dismiss)
            VStack(spacing: 14) {
                HStack {
                    Text(L10n.text("correction.quick")).font(.headline)
                    Spacer()
                    Button { draft = QuickTimeDraft(); error = nil } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }.buttonStyle(BrewButtonStyle()).help(L10n.text("correction.reload_actual")).accessibilityLabel(L10n.text("correction.reload_actual"))
                }
                TextField("00:00:00", text: Binding(get: { draft.displayTime(recorded: recorded) },
                    set: { draft.typed = $0; error = nil }))
                    .textFieldStyle(BrewTextFieldStyle()).multilineTextAlignment(.center)
                    .font(.system(size: 24, weight: .medium, design: .monospaced))
                    .accessibilityLabel(L10n.text("ui.tracked_time_hh_mm_ss.9fa0699c"))
                adjustments.controlSize(.small)
                if let preview = draft.preview(recorded: recorded) {
                    let plan = model.tracking.plan
                    let value = WorkDayTotal(id: day, seconds: preview, timeValueSeconds: plan.weightedTimeValueSeconds(preview, for: day))
                    let earned = plan.amount(for: value)
                    let balance = (target ?? 0) - earned
                    let hidden = model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled
                    VStack(spacing: 8) {
                        HStack {
                            Text(L10n.text("ui.recalculated_time_value.8cd7163d"))
                            Spacer()
                            Text(hidden ? "•••" : model.currency.formatAmount(earned, currencyCode: plan.currencyCode))
                        }
                        HStack {
                            Text(L10n.text("report.money_difference"))
                            Spacer()
                            let shown = MoneyDisplaySettings.normalizedForDisplay(balance, decimalPlaces: model.currency.displayDecimalPlaces)
                            Text(hidden ? "•••" : (shown > 0 ? "+" : "") + model.currency.formatAmount(shown, currencyCode: plan.currencyCode))
                                .foregroundStyle(hidden ? Color.secondary : shown == 0 ? Color.primary :
                                    WorkBalancePresentation.color(for: shown, visible: true, decimalPlaces: model.currency.displayDecimalPlaces))
                        }
                    }
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .padding(12).background(BrewDashboardSurface(appearance: appearance))
                } else {
                    Text(L10n.text("ui.enter_hours_minutes_seconds_for_exa.62260422")).foregroundStyle(.red)
                }
                if let error { Text(error).foregroundStyle(.red) }
                HStack {
                    Button(L10n.text("ui.cancel.2cd0f3be"), action: dismiss).buttonStyle(BrewButtonStyle()).keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(L10n.text("correction.save_actual"), action: save)
                        .buttonStyle(BrewButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                        .disabled(seconds == nil || (draft.typed == nil && draft.adjustment == 0))
                }
            }
            .padding(22).frame(width: 386)
            .background(BrewBackground(appearance: appearance, panel: true))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.26), radius: 14, y: 6)
        }
        .onAppear {
            let today = model.today
            target = model.balance(for: today) + today.earned
        }
        .onChange(of: model.businessTodayKey) { _, _ in dismiss() }
    }
}

struct QuickTimeDraft {
    var typed: String?
    private(set) var adjustment = 0.0
    private var hoveredMinutes: Int?

    private func bounded(_ seconds: Double) -> Double {
        min(Double(WorkDurationInput.maximumSeconds), max(0, seconds))
    }

    func seconds(recorded: Double) -> Double? {
        if let typed { return try? WorkDurationInput.parse(typed) }
        return bounded(recorded + adjustment)
    }

    func preview(recorded: Double) -> Double? {
        seconds(recorded: recorded).map { bounded($0 + Double((hoveredMinutes ?? 0) * 60)) }
    }

    func displayTime(recorded: Double) -> String {
        if hoveredMinutes == nil, let typed { return typed }
        guard let preview = preview(recorded: recorded) else { return typed ?? "" }
        return WorkDurationInput.format(preview)
    }

    mutating func hover(_ minutes: Int, inside: Bool) {
        if inside { hoveredMinutes = minutes }
        else if hoveredMinutes == minutes { hoveredMinutes = nil }
    }

    mutating func adjust(_ minutes: Int, recorded: Double) {
        guard let seconds = seconds(recorded: recorded) else { return }
        hoveredMinutes = nil
        let next = bounded(seconds + Double(minutes * 60))
        if typed != nil { typed = WorkDurationInput.format(next) }
        else { adjustment = next - recorded }
    }
}
