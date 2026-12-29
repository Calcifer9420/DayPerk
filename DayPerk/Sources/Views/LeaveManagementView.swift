import SwiftUI

struct LeaveEditorSections: View {
    @ObservedObject var model: DayPerkModel
    @Binding var draft: LeaveRequestDraft
    @State private var message = ""
    @State private var isError = false
    @State private var askHistory = false

    private func changeGain(recalculate: Bool) {
        do { try model.setLeaveGain(!model.leaveGain.enabled, recalculate: recalculate) }
        catch { isError = true; message = L10n.message(error) }
    }

    private var requests: [LeaveRequest] { model.leaveRequests }

    var body: some View {
        let requests = model.leaveRequests
        Group {
            if !draft.isSelecting {
                Section {
                    Toggle(L10n.text("leave.gain"), isOn: Binding(get: { model.leaveGain.enabled }, set: { _ in
                        if model.leaveDays.keys.contains(where: { $0 < model.businessTodayKey || ($0 == model.businessTodayKey && model.isTodaySettled) }) {
                            askHistory = true
                        } else { changeGain(recalculate: false) }
                    }))
                    .alert(L10n.text("leave.history"), isPresented: $askHistory) {
                        Button(L10n.text("leave.recalculate")) { changeGain(recalculate: true) }
                        Button(L10n.text("leave.keep")) { changeGain(recalculate: false) }
                        Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) {}
                    }
                }
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        rangeEditor($draft.selection, bounds: draft.selectionBounds ?? Date.distantPast ... Date.distantFuture)
                            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["leave-inputs"] = anchor }
                        dayCount(draft.request)
                        if !draft.request.segments.isEmpty {
                            LeaveRequestTimeline(request: draft.request, selectedSegmentID: draft.selectedSegmentID, calendar: model.workCalendar)
                        }
                        if draft.confirmedBase != nil {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(L10n.text("leave.continuous")).font(.subheadline.weight(.medium))
                                    summary(draft.base)
                                }
                                Spacer()
                                Button(L10n.text("ui.edit.05183656"), systemImage: "square.and.pencil") { selectSegment(nil) }
                                    .labelStyle(.iconOnly).buttonStyle(.plain).help(L10n.text("ui.edit.05183656"))
                                    .disabled(draft.selectedSegmentID == nil)
                                ConfirmDeleteButton(L10n.text("leave.remove_period"), message: LeaveRequestTimeline.label(draft.base, calendar: model.workCalendar)) { removeRequest(draft.id) } label: { Image(systemName: "trash") }
                                    .accessibilityLabel(L10n.text("leave.remove_period")).help(L10n.text("leave.remove_period"))
                            }
                        }
                        ForEach(draft.changes) { range in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(L10n.format("leave.change_title", String((draft.changes.firstIndex { $0.id == range.id } ?? 0) + 1)))
                                        .font(.subheadline.weight(.medium))
                                    summary(range, showsYear: false)
                                }
                                Spacer()
                                Button(L10n.text("ui.edit.05183656"), systemImage: "square.and.pencil") { selectSegment(range.id) }
                                    .labelStyle(.iconOnly).buttonStyle(.plain).help(L10n.text("ui.edit.05183656"))
                                    .disabled(draft.selectedSegmentID == range.id)
                                ConfirmDeleteButton(L10n.text("leave.remove_range"), message: LeaveRequestTimeline.label(range, calendar: model.workCalendar, showsYear: false)) { removeDraftSegment(range.id) } label: { Image(systemName: "trash") }
                                    .accessibilityLabel(L10n.text("leave.remove_range")).help(L10n.text("leave.remove_range"))
                            }.padding(14)
                                .background(model.appearance.palette.surface.opacity(draft.selectedSegmentID == range.id ? 0.90 : 0.76),
                                    in: RoundedRectangle(cornerRadius: 10))
                                .padding(.leading, 16)
                        }
                        HStack {
                            Button(L10n.text("leave.add_segment"), systemImage: "plus", action: addSegment)
                                .buttonStyle(BrewButtonStyle())
                            Spacer()
                            Button(L10n.text(draft.selectedSegmentID == nil ? "leave.save" : "leave.save_segment"), systemImage: "checkmark") { save(finish: draft.selectedSegmentID == nil) }
                                .buttonStyle(BrewButtonStyle(prominent: true))
                        }
                    }.fixedSize(horizontal: false, vertical: true)
                        .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["leave-range"] = anchor }
                } header: {
                    HStack {
                        Text(draft.selectedSegmentID.flatMap { id in draft.changes.firstIndex { $0.id == id } }
                            .map { L10n.format("leave.change_title", String($0 + 1)) } ?? L10n.text("leave.continuous"))
                        InfoHelp(text: L10n.text("leave.range_help")).frame(width: 18, height: 18)
                        Spacer()
                    }
                }
            }
            if requests.contains(where: { !draft.isSelecting || $0.id != draft.id }) {
                BrewSection(L10n.text("leave.saved")) {
                    ForEach(requests.filter { !draft.isSelecting || $0.id != draft.id }) { request in
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                requestSummary(request)
                                Spacer()
                                Button(L10n.text("ui.edit.05183656"), systemImage: "square.and.pencil") { draft.edit(request) }
                                    .labelStyle(.iconOnly).buttonStyle(.plain).help(L10n.text("ui.edit.05183656"))
                                ConfirmDeleteButton(L10n.text("leave.remove_period"), message: LeaveRequestTimeline.label(request.base, calendar: model.workCalendar)) { removeRequest(request.id) } label: { Image(systemName: "trash") }
                                    .accessibilityLabel(L10n.text("leave.remove_period")).help(L10n.text("leave.remove_period"))
                            }
                            if !request.segments.isEmpty {
                                LeaveRequestTimeline(request: request, calendar: model.workCalendar)
                            }
                            ForEach(Array(request.segments.enumerated()), id: \.element.id) { index, segment in
                                HStack(spacing: 10) {
                                    Text(L10n.format("leave.change_title", String(index + 1))).foregroundStyle(.secondary)
                                    summary(segment, showsYear: false)
                                    Spacer()
                                    Button(L10n.text("ui.edit.05183656"), systemImage: "square.and.pencil") { draft.edit(request, segmentID: segment.id) }
                                        .labelStyle(.iconOnly).buttonStyle(.plain).help(L10n.text("ui.edit.05183656"))
                                    ConfirmDeleteButton(L10n.text("leave.remove_range"), message: LeaveRequestTimeline.label(segment, calendar: model.workCalendar, showsYear: false)) { removeSavedSegment(segment.id, from: request) } label: { Image(systemName: "trash") }
                                        .accessibilityLabel(L10n.text("leave.remove_range")).help(L10n.text("leave.remove_range"))
                                }.padding(14)
                                    .background(model.appearance.palette.surface.opacity(0.76), in: RoundedRectangle(cornerRadius: 10))
                                    .padding(.leading, 16)
                            }
                        }.padding(.vertical, 8)
                    }
                }
            }
        }.actionFeedback($message, isError: isError)
    }

    private func summary(_ range: LeaveRange, showsYear: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LeaveRequestTimeline.label(range, calendar: model.workCalendar, showsYear: showsYear)).monospacedDigit()
            Text(range.summary + (range.pay == .paid ? range.gain.map { " · " + L10n.text($0 ? "leave.include" : "leave.exclude") } ?? "" : "")).foregroundStyle(.secondary)
        }
    }
    private func dayCount(_ request: LeaveRequest) -> some View {
        let result = Result { try LeaveRequests.summary(request, plan: model.businessPlan, calendar: model.workCalendar) }
        return Group {
            switch result {
            case .success(let total) where total.paidDays + total.unpaidDays > 0:
                Text(dayCountText(total)).foregroundStyle(.secondary)
            case .success:
                Text(L10n.text("leave.no_workdays")).foregroundStyle(model.appearance.palette.danger)
            case .failure(let error):
                Text(L10n.message(error)).foregroundStyle(model.appearance.palette.danger)
            }
        }.font(.callout.weight(.medium))
    }
    @ViewBuilder private func requestSummary(_ request: LeaveRequest) -> some View {
        if let total = try? LeaveRequests.summary(request, plan: model.businessPlan, calendar: model.workCalendar) {
            Text(L10n.format("leave.period_overview", LeaveRequestTimeline.label(request.base, calendar: model.workCalendar),
                request.base.summary, dayCountText(total)))
                .font(.callout).monospacedDigit().fixedSize(horizontal: false, vertical: true)
        } else {
            summary(request.base)
        }
    }
    private func dayCountText(_ total: LeaveSummary) -> String {
        let format = FloatingPointFormatStyle<Double>.number.locale(LocalizationManager.shared.currentLocale).precision(.fractionLength(0 ... 1))
        return L10n.format("leave.actual_days", (total.paidDays + total.unpaidDays).formatted(format),
            total.paidDays.formatted(format), total.unpaidDays.formatted(format))
    }
    private func addSegment() {
        do {
            try model.saveLeaveRequest(&draft, addSegment: true)
            message = L10n.text("leave.saved_next_segment"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }
    private func selectSegment(_ id: UUID?) {
        do {
            try model.saveLeaveRequest(&draft)
            draft.selectedSegmentID = id
        } catch { message = L10n.message(error); isError = true }
    }
    private func removeDraftSegment(_ id: UUID) {
        var next = draft; next.changes.removeAll { $0.id == id }
        if next.selectedSegmentID == id { next.selectedSegmentID = nil }
        do {
            try model.saveLeaveRequest(&next); draft = next
            message = L10n.text("leave.removed_segment"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }
    private func removeSavedSegment(_ id: UUID, from request: LeaveRequest) {
        var next = request; next.segments.removeAll { $0.id == id }
        do {
            try model.saveLeaveRequests(requests.map { $0.id == next.id ? next : $0 })
            message = L10n.text("leave.removed_segment"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }
    private func removeRequest(_ id: UUID) {
        do {
            try model.saveLeaveRequests(requests.filter { $0.id != id })
            if draft.id == id { draft.isSelecting = false }
            message = L10n.text("leave.removed_feedback"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }

    private func rangeEditor(_ range: Binding<LeaveRange>, bounds: ClosedRange<Date> = Date.distantPast ... Date.distantFuture) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 24) {
                HStack(spacing: 8) {
                    Text(L10n.text("leave.from"))
                    BrewDatePicker(title: L10n.text("leave.from"), selection: range.start, calendar: model.workCalendar, bounds: bounds, showsLabel: false, showsYear: draft.selectedSegmentID == nil).fixedSize()
                }
                HStack(spacing: 8) {
                    Text(L10n.text("leave.through"))
                    BrewDatePicker(title: L10n.text("leave.through"), selection: range.end, calendar: model.workCalendar, bounds: bounds, showsLabel: false, showsYear: draft.selectedSegmentID == nil).fixedSize()
                }
                Spacer(minLength: 0)
            }.datePickerStyle(.field)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { portionPicker(range); payPicker(range); kindPicker(range); Spacer(minLength: 0) }
                VStack(alignment: .leading, spacing: 12) {
                    portionPicker(range)
                    HStack(spacing: 16) { payPicker(range); kindPicker(range); Spacer(minLength: 0) }
                }
            }
            if range.wrappedValue.pay == .paid {
                BrewMenuPicker(L10n.text("leave.gain"), selection: range.gain) {
                    Text(L10n.text("leave.follow") + " · " + L10n.text(model.leaveGain.enabled ? "leave.include" : "leave.exclude")).tag(Bool?.none)
                    Text(L10n.text("leave.include")).tag(Bool?.some(true))
                    Text(L10n.text("leave.exclude")).tag(Bool?.some(false))
                }
            }
            if range.wrappedValue.portion != .full {
                HStack(spacing: 8) {
                    Text(L10n.text("leave.boundary"))
                    DatePicker(L10n.text("leave.boundary"), selection: boundary(range.boundaryMinute), displayedComponents: .hourAndMinute)
                        .labelsHidden().datePickerStyle(.field).fixedSize()
                    Spacer()
                }
            }
        }.padding(.vertical, 4)
    }

    private func portionPicker(_ range: Binding<LeaveRange>) -> some View {
        BrewSegmentedControl(title: L10n.text("leave.portion"), selection: range.portion,
            options: LeavePortion.allCases.map { .init(value: $0, title: $0.title) }, showsLabel: false).fixedSize()
    }
    private func payPicker(_ range: Binding<LeaveRange>) -> some View {
        BrewSegmentedControl(title: L10n.text("leave.pay"), selection: range.pay,
            options: LeavePay.allCases.map { .init(value: $0, title: $0.title) }, showsLabel: false).fixedSize()
    }
    private func kindPicker(_ range: Binding<LeaveRange>) -> some View {
        let palette = model.appearance.palette
        return BrewSegmentedControl(title: L10n.text("leave.kind.title"), selection: Binding(get: { range.wrappedValue.kind ?? .general }, set: { kind in

            var value = range.wrappedValue
            value.kind = kind == .general ? nil : kind
            if kind == .compensatory { value.pay = .paid }
            range.wrappedValue = value
        }), options: LeaveKind.allCases.map { .init(value: $0, title: $0.title,
            accent: $0 == .general ? palette.leave : palette.compensatory) }, showsLabel: false).fixedSize()
    }

    private func boundary(_ minute: Binding<Int>) -> Binding<Date> {
        Binding(get: { model.workCalendar.date(bySettingHour: minute.wrappedValue / 60, minute: minute.wrappedValue % 60, second: 0, of: draft.base.start) ?? draft.base.start },
            set: { minute.wrappedValue = model.workCalendar.component(.hour, from: $0) * 60 + model.workCalendar.component(.minute, from: $0) })
    }

    private func save(finish: Bool) {
        do {
            try model.saveLeaveRequest(&draft, finish: finish)
            message = L10n.text("leave.saved_feedback"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }

}

struct LeaveRequestTimeline: View {
    var request: LeaveRequest
    var selectedSegmentID: UUID? = nil
    var calendar: Calendar
    static func label(_ range: LeaveRange, calendar: Calendar, showsYear: Bool = true) -> String {
        let first = WorkPlan.dayKey(range.start, calendar: calendar), last = WorkPlan.dayKey(range.end, calendar: calendar)
        if showsYear { return first == last ? first : first + " – " + last }
        let formatter = DateFormatter()
        formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        formatter.locale = LocalizationManager.shared.currentLocale
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        let start = formatter.string(from: range.start), end = formatter.string(from: range.end)
        return first == last ? start : start + " – " + end
    }
    private var accessibilityText: String {
        ([LeaveRequestTimeline.label(request.base, calendar: calendar)] + request.segments.map {
            LeaveRequestTimeline.label($0, calendar: calendar) + " " + L10n.text($0.pay == .paid ? "leave.paid" : "leave.unpaid")
        }).joined(separator: ", ")
    }
    var body: some View {
        GeometryReader { geometry in
            let start = calendar.startOfDay(for: request.base.start)
            let count = max(1, (calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: request.base.end)).day ?? 0) + 1)
            ZStack(alignment: .leading) {
                Capsule().fill(AppearanceSettings.shared.palette.muted).frame(height: 8)
                ForEach(request.segments) { segment in
                    let offset = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: segment.start)).day ?? 0
                    let length = max(1, (calendar.dateComponents([.day], from: calendar.startOfDay(for: segment.start), to: calendar.startOfDay(for: segment.end)).day ?? 0) + 1)
                    Capsule().fill(segment.pay == .paid ? AppearanceSettings.shared.palette.success : AppearanceSettings.shared.palette.makeup)
                        .frame(width: max(4, geometry.size.width * CGFloat(length) / CGFloat(count)), height: selectedSegmentID == segment.id ? 12 : 8)
                        .offset(x: geometry.size.width * CGFloat(offset) / CGFloat(count))
                }
            }.frame(height: 16)
        }.frame(height: 16).accessibilityElement(children: .ignore).accessibilityLabel(accessibilityText)
    }
}
