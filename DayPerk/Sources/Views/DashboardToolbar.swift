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
    var statuses = WorkStatusData()
    var steps = CorrectionSteps()
    @State private var draft: [String]?
    @State private var invalid = false

    private var fields: [String] { draft ?? steps.values.map { String(abs($0)) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.text("steps.title"))
                InfoHelp(text: RuleHelpText.bulleted(L10n.text("steps.help")) + "\n\n" + statuses.allocationHelp).frame(width: 18, height: 18)
                Spacer()
                if draft != nil {
                    Button(L10n.text("ui.cancel.2cd0f3be")) { draft = nil; invalid = false }
                    Button(L10n.text("ui.save_settings.6e584e3d"), action: save)
                }
            }
            HStack(spacing: 6) {
                ForEach(0..<4) { index in
                    field(index)
                }
            }
            .controlSize(.small)
            .frame(maxWidth: 416)
            .frame(maxWidth: .infinity, alignment: .center)
            if invalid { Text(L10n.text("steps.invalid")).font(.caption).foregroundStyle(.red) }
        }
    }

    @FocusState private var focused: Int?

    private func field(_ index: Int) -> some View {
        let less = index < 2
        let label = Text(verbatim: "\(L10n.text(less ? "steps.less" : "steps.more")) \(index % 2 + 1) · min")
        return BrewButtonBody(label: HStack(spacing: 2) {
            Text(verbatim: less ? "<<−" : "+").fixedSize()
            TextField("", text: Binding(get: { fields[index] }, set: { value in
                var next = fields
                next[index] = value
                draft = next
                invalid = false
            }))
            .labelsHidden().multilineTextAlignment(.trailing)
            .monospacedDigit().textFieldStyle(.plain)
            .frame(width: CGFloat(min(4, max(1, fields[index].count))) * 8 + 2)
            .focused($focused, equals: index)
            .accessibilityLabel(label)
            .accessibilityIdentifier("correction-step-\(index)")
            .onSubmit(save)
            Text(verbatim: less ? "min" : "min>>").fixedSize()
        }.frame(maxWidth: .infinity), isPressed: false, role: nil, prominent: false)
        .contentShape(Rectangle())
        .onTapGesture { focused = index }
        .environment(\.brewButtonInteractionOverride, focused == index ? .hovered : nil)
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
    @ObservedObject var model: DayPerkModel
    let day: String
    let dismiss: () -> Void
    @State private var target: Double?

    var body: some View {
        QuickTimeEditor(recorded: model.tracking.state.days.first { $0.id == day }?.seconds ?? 0,
            help: model.workStatus.data.allocationHelp,
            contextFor: { model.allocationContext(for: day, seconds: $0) },
            amounts: amounts, dismiss: dismiss) { seconds, allocation in
            guard day == model.businessTodayKey, !model.access.isDataLocked else { return }
            try model.correctWorkTime(day, seconds: seconds, allocation: allocation)
            dismiss()
            ActionToastCenter.shared.show(L10n.text("correction.actual_saved"))
        }
        .onAppear {
            let today = model.today
            target = model.balance(for: today) + today.earned
        }
        .onChange(of: model.businessTodayKey) { _, _ in dismiss() }
    }

    private func amounts(_ seconds: Double) -> QuickTimeEditor.Amounts {
        guard !model.privacy.isPrivacyModeEnabled, !model.privacy.isStatisticsShowcaseEnabled else {
            return ("•••", "•••", .secondary)
        }
        let plan = model.tracking.plan
        let value = WorkDayTotal(id: day, seconds: seconds, timeValueSeconds: plan.weightedTimeValueSeconds(seconds, for: day))
        let earned = plan.amount(for: value)
        let places = model.currency.displayDecimalPlaces
        let shown = MoneyDisplaySettings.normalizedForDisplay((target ?? 0) - earned, decimalPlaces: places)
        return (model.currency.formatAmount(earned, currencyCode: plan.currencyCode),
                (shown > 0 ? "+" : "") + model.currency.formatAmount(shown, currencyCode: plan.currencyCode),
                shown == 0 ? .primary : WorkBalancePresentation.color(for: shown, visible: true, decimalPlaces: places))
    }
}

struct QuickTimeEditor: View {
    typealias Amounts = (earned: String, balance: String, color: Color)
    var steps = CorrectionSteps()
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    let recorded: Double
    let help: String
    let contextFor: (Double) -> WorkAllocationContext?
    let amounts: (Double) -> Amounts
    let dismiss: () -> Void
    let onSave: (Double, WorkAllocationDraft) throws -> Void
    @State private var draft = QuickTimeDraft()
    @State private var allocation = WorkAllocationDraft()
    @State private var error: String?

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
        guard let seconds else { return }
        do { try onSave(seconds, allocation) }
        catch { self.error = L10n.message(error) }
    }

    var body: some View {
        let context = seconds.flatMap(contextFor)
        let initial = context?.initialTransfer
        return ZStack {
            Color.black.opacity(0.35).onTapGesture(perform: dismiss)
            VStack(spacing: 14) {
                HStack {
                    Text(L10n.text("correction.quick")).font(.headline)
                    InfoHelp(text: help).frame(width: 18, height: 18)
                    Spacer()
                    Button { draft = QuickTimeDraft(); allocation = .init(); error = nil } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }.buttonStyle(BrewButtonStyle()).help(L10n.text("correction.reload_actual")).accessibilityLabel(L10n.text("correction.reload_actual"))
                }
                TextField("00:00:00", text: Binding(get: { draft.displayTime(recorded: recorded) },
                    set: { draft.typed = $0; error = nil }))
                    .textFieldStyle(BrewTextFieldStyle()).multilineTextAlignment(.center)
                    .font(.system(size: 24, weight: .medium, design: .monospaced))
                    .accessibilityLabel(L10n.text("ui.tracked_time_hh_mm_ss.9fa0699c"))
                adjustments.controlSize(.small)
                if allocation.moving, let context {
                    WorkAllocationEditor(context: context, draft: $allocation)
                } else if let preview = draft.preview(recorded: recorded) {
                    let values = amounts(preview)
                    VStack(spacing: 8) {
                        HStack {
                            Text(L10n.text("ui.recalculated_time_value.8cd7163d"))
                            Spacer()
                            Text(verbatim: values.earned)
                        }
                        HStack {
                            Text(L10n.text("report.money_difference"))
                            Spacer()
                            Text(verbatim: values.balance).foregroundStyle(values.color)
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
                    Spacer(minLength: 0)
                    WorkAllocationButton(initial: initial, draft: $allocation)
                    Button(L10n.text("correction.save_actual"), action: save)
                        .buttonStyle(BrewButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
                        .disabled(seconds == nil || (draft.typed == nil && draft.adjustment == 0 && !allocation.hasChange))
                }.lineLimit(1).minimumScaleFactor(0.78)
                    .controlSize(initial != nil || allocation.moving ? .small : .regular)
            }
            .onChange(of: allocation) { _, _ in error = nil }
            .padding(22).frame(width: 386)
            .background(BrewBackground(appearance: appearance, panel: true))
            .overlay(BrewPanelTrim(appearance: appearance, panel: true))
            .clipShape(BrewPanelOutline(style: styleOverride ?? appearance.style))
            .shadow(color: .black.opacity(0.26), radius: 14, y: 6)
        }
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
