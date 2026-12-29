import SwiftUI

struct WorkDataCorrectionView: View {
    @ObservedObject var model: DayPerkModel
    @State private var selectedDate: Date
    @State private var endDate: Date
    @State private var range = false
    @State private var timeDraft: String?
    @State private var allocation = WorkAllocationDraft()
    @State private var shift = DayWorkSchedule()
    @State private var useRule = false
    @State private var ruleID: UUID?
    @State private var hasLoaded = false
    @State private var confirmingSchedule = false

    init(model: DayPerkModel) {
        self.model = model
        let day = model.workCalendar.startOfDay(for: model.businessDate)
        _selectedDate = State(initialValue: day); _endDate = State(initialValue: day)
    }
    private var key: String { WorkPlan.dayKey(selectedDate, calendar: model.workCalendar) }
    private var today: Date { model.tracking.plan.businessDayStart(for: Date(), calendar: model.workCalendar) }
    private var record: WorkDayTotal { model.tracking.state.days.first { $0.id == key } ?? WorkDayTotal(id: key) }
    private var time: String { timeDraft ?? WorkDurationInput.format(record.seconds) }
    private var selectedDays: String {
        let first = HolidayCalendarView.dateLabel(selectedDate, calendar: model.workCalendar, locale: LocalizationManager.shared.currentLocale)
        guard range, !model.workCalendar.isDate(selectedDate, inSameDayAs: endDate) else { return first }
        return first + " – " + HolidayCalendarView.dateLabel(endDate, calendar: model.workCalendar, locale: LocalizationManager.shared.currentLocale)
    }

    var body: some View {
        Form {
            BrewSection {
                HStack {
                    Text(L10n.text("correction.choose_date"))
                    Spacer()
                    Toggle(L10n.text("correction.date_range"), isOn: $range).fixedSize()
                }
                HolidayCalendarView(overrides: .constant(model.effectiveOverrides), selectedDate: $selectedDate,
                    overtimeDates: model.overtimeDates, region: model.regional.region, subdivision: model.regional.selectedPolicy.subdivision,
                    rhythm: model.rhythm, weekdays: model.businessPlan.weekdays, workCalendar: model.workCalendar, leaveDays: model.leaveDays,
                    selectionEnd: range ? $endDate : nil,
                    selectionBounds: (model.workCalendar.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? .distantPast) ... today,
                    showsRefreshButton: false)
            }
            if !range { actualSection }
            scheduleSection
        }.formStyle(.grouped).modifier(BrewFormSurface()).onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            load()
        }
            .onChange(of: selectedDate) { _, _ in if !range { endDate = selectedDate }; load() }
            .onChange(of: range) { _, _ in endDate = selectedDate }
    }

    private var actualSection: some View {
        let seconds = timeDraft == nil ? record.seconds : try? WorkDurationInput.parse(time)
        let context = seconds.flatMap { model.allocationContext(for: key, seconds: $0) }
        let expectedSeconds = model.expectedWorkSeconds(for: record)
        let difference = seconds.map { Int(($0 - expectedSeconds).rounded()) }
        let showAmount = model.access.settingsUnlocked && !model.privacy.isPrivacyModeEnabled && !model.privacy.isStatisticsShowcaseEnabled
        let preview = showAmount ? seconds.map { model.previewWorkCorrection(key, seconds: $0) } : nil
        return BrewSection {
            HStack {
                Text(L10n.text("ui.tracked_time_hh_mm_ss.9fa0699c"))
                InfoHelp(text: model.workStatus.data.allocationHelp).frame(width: 18, height: 18)
                Spacer()
                TextField("00:00:00", text: Binding(get: { time }, set: { timeDraft = $0 })).labelsHidden().multilineTextAlignment(.trailing)
                    .monospacedDigit().textFieldStyle(BrewTextFieldStyle()).frame(width: 150)
                    .accessibilityLabel(L10n.text("ui.tracked_time_hh_mm_ss.9fa0699c"))
            }
            if allocation.moving, let context {
                WorkAllocationEditor(context: context, draft: $allocation)
            }
            if seconds == nil {
                Text(L10n.text("ui.enter_hours_minutes_seconds_for_exa.62260422"))
                    .font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            LabeledContent(L10n.text("report.expected_work_time"), value: WorkDurationInput.format(expectedSeconds)).monospacedDigit()
            LabeledContent(L10n.text("report.time_difference")) {
                if let difference {
                    Text(WorkDurationInput.formatSeconds(difference, signed: true)).monospacedDigit()
                        .foregroundStyle(WorkBalancePresentation.timeColor(for: difference))
                } else { Text("—") }
            }
            LabeledContent(L10n.text("ui.recalculated_time_value.8cd7163d")) {
                if let preview { Text(model.currency.formatAmount(preview.earned, currencyCode: preview.currencyCode)).monospacedDigit() }
                else { Text(showAmount ? "—" : "•••") }
            }
            HStack {
                Button(L10n.text("ui.clear_inputs.3d661180")) {
                    allocation = .init()
                    timeDraft = "00:00:00"
                    ActionToastCenter.shared.show(L10n.text("correction.input_cleared"))
                }.buttonStyle(BrewButtonStyle()).disabled(seconds == 0)
                Spacer()
                WorkAllocationButton(initial: context?.initialTransfer, draft: $allocation)
                Button(L10n.text("correction.reload_actual"), systemImage: "arrow.counterclockwise") {
                    allocation = .init()
                    timeDraft = nil
                    ActionToastCenter.shared.show(L10n.text("correction.actual_reloaded"))
                }.labelStyle(.iconOnly).help(L10n.text("correction.reload_actual")).buttonStyle(BrewButtonStyle())
                    .disabled(timeDraft == nil && !allocation.hasChange)
                Button(L10n.text("correction.save_actual"), systemImage: "checkmark", action: saveActual)
                    .labelStyle(.iconOnly).help(L10n.text("correction.save_actual")).buttonStyle(BrewButtonStyle(prominent: true))
                    .disabled(seconds == nil || (!allocation.hasChange && (timeDraft == nil || time == WorkDurationInput.format(record.seconds))))
            }
        } header: {
            sectionTitle("correction.actual_hours")
        }
    }

    private func sectionTitle(_ title: String, help: String? = nil) -> some View {
        HStack {
            BrewSectionHeading(title: L10n.text(title), help: help)
            Spacer()
            Text(selectedDays).foregroundStyle(.secondary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private var scheduleSection: some View {
        let rules = model.rhythm.scheduleRules ?? []
        let dates = (try? WorkDataCorrection.dates(from: selectedDate, through: range ? endDate : selectedDate,
            asOf: today, plan: model.businessPlan, calendar: model.workCalendar)) ?? []
        let available = useRule ? rules.filter { rule in (try? rule.validate()) != nil && dates.contains(where: rule.matchesRecurrence) } : []
        let selected = available.first { $0.id == ruleID } ?? available.first
        let count = useRule ? selected.map { dates.filter($0.matchesRecurrence).count } ?? 0 : dates.count
        return BrewSection {
            BrewSegmentedControl(title: L10n.text("correction.method"), selection: $useRule, options: [
                .init(value: false, title: L10n.text("correction.manual_schedule")),
                .init(value: true, title: L10n.text("correction.use_rule")),
            ])
            if count == 0 {
                Text(dates.isEmpty ? L10n.text("correction.no_workdays") : !rules.contains(where: { $0.enabled })
                    ? L10n.format("correction.rules_hint", L10n.text("schedule.title"), L10n.text("schedule.special_rules"))
                    : L10n.text("correction.no_matching_rules"))
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                if useRule, let selected {
                    BrewMenuPicker(L10n.text("correction.select_rule"), selection: Binding(get: { selected.id }, set: { ruleID = $0 })) {
                        ForEach(available) { rule in
                            let index = rules.firstIndex { $0.id == rule.id } ?? 0
                            Text(rule.name.isEmpty ? L10n.format("schedule.rule_number", String(index + 1)) : rule.name).tag(rule.id)
                        }
                    }
                    Text(selected.schedule.timeSummary).monospacedDigit().foregroundStyle(.secondary)
                } else {
                    DayWorkScheduleFields(schedule: $shift, calendar: model.workCalendar)
                }
                HStack {
                    Text(L10n.format("correction.match_count", String(count))).foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.text("correction.save_schedule"), systemImage: "checkmark") {
                        if count > 1 { confirmingSchedule = true }
                        else { saveSchedule(rule: selected) }
                    }
                    .labelStyle(.iconOnly).help(L10n.text("correction.save_schedule")).buttonStyle(BrewButtonStyle(prominent: true))
                    .alert(L10n.format("correction.confirm_schedule", selectedDays, String(count)), isPresented: $confirmingSchedule) {
                        Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) {}
                        Button(L10n.text("correction.save_schedule")) { saveSchedule(rule: selected) }
                    }
                }
            }
        } header: {
            sectionTitle("correction.expected_schedule", help: L10n.text("correction.schedule_help"))
        }
    }

    private func load() {
        allocation = .init()
        timeDraft = nil
        shift = model.rhythm.schedule(for: key, fallback: model.configuration.referenceSchedule)
        if ruleID == nil { ruleID = model.rhythm.scheduleRules?.first { $0.matches(key) }?.id }
    }
    private func saveActual() {
        guard timeDraft != nil || allocation.hasChange else { return }
        do {
            let total = try timeDraft.map(WorkDurationInput.parse) ?? record.seconds
            try model.correctWorkTime(key, seconds: total, allocation: allocation)
            allocation = .init()
            self.timeDraft = nil
            ActionToastCenter.shared.show(L10n.text("correction.actual_saved"))
        } catch { ActionToastCenter.shared.show(L10n.message(error), isError: true) }
    }
    private func saveSchedule(rule: WorkScheduleRule?) {
        do {
            let count = try model.correctWorkSchedules(from: selectedDate, through: range ? endDate : selectedDate,
                schedule: useRule ? nil : shift, ruleID: useRule ? rule?.id : nil)
            if let rule { shift = rule.schedule }
            ActionToastCenter.shared.show(L10n.format("correction.schedule_saved", String(count)))
        } catch { ActionToastCenter.shared.show(L10n.message(error), isError: true) }
    }
}
