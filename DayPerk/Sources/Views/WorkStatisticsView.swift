import SwiftUI
import UniformTypeIdentifiers

enum WorkReportPeriod: String, CaseIterable, Identifiable {
    case day, week, month
    var id: Self {
        self
    }

    var previousTitle: String { L10n.text("report.previous." + rawValue) }
    var nextTitle: String { L10n.text("report.next." + rawValue) }
    var currentTitle: String { L10n.text("report.current." + rawValue) }

    func shiftedDate(_ date: Date, by value: Int, calendar: Calendar) -> Date {
        let component: Calendar.Component = self == .day ? .day : self == .week ? .weekOfYear : .month
        let base = self == .month ? calendar.dateInterval(of: .month, for: date)?.start ?? date : date
        return calendar.date(byAdding: component, value: value, to: base) ?? date
    }
}

struct WorkReportDay: Identifiable {
    var date: Date
    var total: WorkDayTotal
    var expectedIncome: Double = 0
    var expectedWorkSeconds: Double = 0
    var isFuture = false
    var paidLeaveSeconds: Double = 0
    var unpaidLeaveSeconds: Double = 0
    var paidLeaveDays: Double = 0
    var unpaidLeaveDays: Double = 0
    var leaveGain: Double = 0
    var excludesWholeDay = false
    var id: String {
        total.id
    }

    var balance: Double {
        isFuture ? 0 : (excludesWholeDay ? 0 : expectedIncome) - total.earned
    }
}

struct WorkReport {
    var interval: DateInterval
    var days: [WorkReportDay]

    private var accountedDays: [WorkReportDay] { days.filter { !$0.isFuture } }
    var isFuture: Bool { !days.isEmpty && days.allSatisfy(\.isFuture) }

    var workSeconds: Int { accountedDays.reduce(0) { $0 + WorkDurationInput.wholeSeconds($1.total.seconds) } }
    var expectedWorkSeconds: Int { accountedDays.reduce(0) { $0 + WorkDurationInput.wholeSeconds($1.expectedWorkSeconds) } }
    var timeDifferenceSeconds: Int { workSeconds - expectedWorkSeconds }
    var seconds: Double {
        accountedDays.reduce(0) { $0 + $1.total.seconds }
    }

    var overtimeSeconds: Double {
        accountedDays.reduce(0) { $0 + $1.total.overtimeSeconds }
    }

    var unpaidOvertimeSeconds: Double {
        accountedDays.reduce(0) { $0 + $1.total.unpaidOvertimeSeconds }
    }

    var paidLeaveDays: Double { days.reduce(0) { $0 + $1.paidLeaveDays } }
    var unpaidLeaveDays: Double { days.reduce(0) { $0 + $1.unpaidLeaveDays } }
    var paidLeaveSeconds: Double { days.reduce(0) { $0 + $1.paidLeaveSeconds } }
    var unpaidLeaveSeconds: Double { days.reduce(0) { $0 + $1.unpaidLeaveSeconds } }

    var earned: Double {
        accountedDays.reduce(0) { $0 + $1.total.earned }
    }

    var expectedIncome: Double {
        accountedDays.reduce(0) { $0 + $1.expectedIncome }
    }

    var balance: Double {
        days.reduce(0) { $0 + $1.balance }
    }

    var workedDays: Int {
        accountedDays.filter { $0.total.seconds > 0 }.count
    }

    func rows(byWeek: Bool, calendar: Calendar = .current) -> [WorkReport] {
        var groups: [[WorkReportDay]] = []
        for day in days {
            if groups.isEmpty || !byWeek || calendar.component(.weekday, from: day.date) == 2 {
                groups.append([day])
            } else {
                groups[groups.count - 1].append(day)
            }
        }
        return groups.compactMap { group in
            guard let first = group.first, let last = group.last,
                  let end = calendar.date(byAdding: .day, value: 1, to: last.date) else { return nil }
            return WorkReport(interval: DateInterval(start: first.date, end: end), days: group)
        }
    }

    static func make(days records: [WorkDayTotal], containing date: Date, period: WorkReportPeriod,
                     calendar sourceCalendar: Calendar = .current, asOf: Date = Date(),
                     expectedIncome: (WorkDayTotal) -> Double = { _ in 0 },
                     expectedWorkSeconds: (WorkDayTotal) -> Double = { $0.referenceSeconds ?? 0 },
                     leave: (String) -> LeaveSummary = { _ in LeaveSummary() }) -> WorkReport
    {
        var calendar = sourceCalendar
        calendar.firstWeekday = 2
        let dayStart = calendar.startOfDay(for: date)
        let start: Date
        let end: Date
        switch period {
        case .day:
            start = dayStart
            end = calendar.date(byAdding: .day, value: 1, to: start)!
        case .week:
            let daysSinceMonday = (calendar.component(.weekday, from: dayStart) + 5) % 7
            start = calendar.date(byAdding: .day, value: -daysSinceMonday, to: dayStart)!
            end = calendar.date(byAdding: .day, value: 7, to: start)!
        case .month:
            let interval = calendar.dateInterval(of: .month, for: date)!
            start = interval.start
            end = interval.end
        }
        return make(days: records, interval: DateInterval(start: start, end: end), calendar: calendar, asOf: asOf,
            expectedIncome: expectedIncome, expectedWorkSeconds: expectedWorkSeconds, leave: leave)
    }

    static func make(days records: [WorkDayTotal], interval: DateInterval, calendar: Calendar, asOf: Date = Date(),
                     expectedIncome: (WorkDayTotal) -> Double = { _ in 0 },
                     expectedWorkSeconds: (WorkDayTotal) -> Double = { $0.referenceSeconds ?? 0 },
                     leave: (String) -> LeaveSummary = { _ in LeaveSummary() }) -> WorkReport {
        let start = interval.start, end = interval.end
        let indexed = Dictionary(records.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        var rows: [WorkReportDay] = []
        let today = calendar.startOfDay(for: asOf)
        var cursor = start
        while cursor < end {
            let key = WorkPlan.dayKey(cursor, calendar: calendar)
            let total = indexed[key] ?? WorkDayTotal(id: key)
            let timeOff = leave(key)
            let income = expectedIncome(total)
            rows.append(WorkReportDay(date: cursor, total: total, expectedIncome: income,
                                      expectedWorkSeconds: expectedWorkSeconds(total),
                                      isFuture: cursor > today, paidLeaveSeconds: timeOff.paidSeconds, unpaidLeaveSeconds: timeOff.unpaidSeconds, paidLeaveDays: timeOff.paidDays, unpaidLeaveDays: timeOff.unpaidDays,
                                      leaveGain: timeOff.gain(for: total, income: income), excludesWholeDay: timeOff.excludesWholeDay))
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor), next > cursor else { break }
            cursor = next
        }
        return WorkReport(interval: DateInterval(start: start, end: end), days: rows)
    }
}

enum WorkBalancePresentation {
    static func dashboardColor(for balance: Double, visible: Bool, hasStartedWork: Bool, decimalPlaces: Int = 2, palette: AppearancePalette) -> Color {
        guard visible && hasStartedWork else { return .primary }
        let value = MoneyDisplaySettings.normalizedForDisplay(balance, decimalPlaces: decimalPlaces)
        return value > 0 ? palette.success : value < 0 ? palette.danger : .primary
    }

    static func timeColor(for seconds: Int, palette: AppearancePalette? = nil) -> Color {
        let palette = palette ?? AppearanceSettings.shared.palette
        return seconds > 0 ? palette.danger : seconds < 0 ? palette.success : .secondary
    }

    static func color(for balance: Double, visible: Bool, decimalPlaces: Int = 2, palette: AppearancePalette? = nil) -> Color {
        guard visible else { return .secondary }
        let value = MoneyDisplaySettings.normalizedForDisplay(balance, decimalPlaces: decimalPlaces)
        let palette = palette ?? AppearanceSettings.shared.palette
        return value > 0 ? palette.success : value < 0 ? palette.danger : .secondary
    }
}

enum WorkReportPresentation {
    static func scheduleLabels(_ row: WorkReport, plan: WorkPlan, calendar: Calendar,
                               officialDays: [String: Bool]) -> [String] {
        var regularPlan = plan
        regularPlan.dateOverrides = [:]
        var labels: [String] = []
        func add(_ label: String) {
            if !labels.contains(label) { labels.append(label) }
        }
        for day in row.days {
            let key = day.id
            let holiday = officialDays[key] == true
            if holiday { add(L10n.text("report.public_holiday")) }
            let scheduled = plan.isScheduledWorkday(day.date, calendar: calendar)
            if scheduled && (plan.dateOverrides[key] == true || officialDays[key] == false) {
                add(CalendarDayKind.makeup.title)
            } else if !holiday, plan.dateOverrides[key] == false,
                      regularPlan.isScheduledWorkday(day.date, calendar: calendar) {
                add(DayArrangement.rest.title)
            }
            if plan.overtimeDates[key] != nil || day.total.overtimeSeconds > 0 {
                add(CalendarDayKind.overtime.title)
            }
            if day.paidLeaveDays + day.unpaidLeaveDays > 0, let leave = plan.leaveDays[key],
               leave.morningKind == .compensatory || leave.afternoonKind == .compensatory {
                add(CalendarDayKind.compensatoryLeave.title)
            }
        }
        return labels
    }

    static func displayedExpectedWorkSeconds(in report: WorkReport) -> Int {
        report.isFuture
            ? report.days.reduce(0) { $0 + WorkDurationInput.wholeSeconds($1.expectedWorkSeconds) }
            : report.expectedWorkSeconds
    }

    static func columnColor(_ color: Color, index: Int, isFuture: Bool) -> Color {
        isFuture && index > 0 ? .secondary : color
    }

    static func maskNumbers(_ formatted: String) -> String {
        String(formatted.map { $0.isNumber ? Character("X") : $0 })
    }

    static func gainLabel(_ row: WorkReport, currency: MoneyDisplaySettings, showcase: Bool, amountsVisible: Bool) -> String? {
        guard showcase || amountsVisible else { return nil }
        let gain = row.days.reduce(0.0) { $0 + ($1.isFuture ? 0 : $1.leaveGain) }
        guard MoneyDisplaySettings.normalizedForDisplay(gain, decimalPlaces: currency.displayDecimalPlaces) > 0 else { return nil }
        let amount = "+" + currency.formatAmount(gain)
        return L10n.format("leave.included", showcase ? maskNumbers(amount) : amount)
    }

    static func canShareBalance(expectedIncome: Double, timeValue: Double, hasLeave: Bool = false) -> Bool {
        guard !hasLeave else { return false }
        return expectedIncome > 0 ? timeValue > expectedIncome * 0.1 : expectedIncome == 0 && timeValue == 0
    }

    static func canShareBalance(_ report: WorkReport) -> Bool {
        report.days.allSatisfy { day in
            day.isFuture || canShareBalance(expectedIncome: day.expectedIncome, timeValue: day.total.earned,
                hasLeave: day.paidLeaveDays > 0 || day.unpaidLeaveDays > 0 || day.paidLeaveSeconds > 0 ||
                    day.unpaidLeaveSeconds > 0 || day.leaveGain > 0 || day.excludesWholeDay)
        }
    }

    static func money(_ formatted: String, showcase: Bool, unlocked: Bool, privacyEnabled: Bool, isBalance: Bool = false, balanceIsIncome: Bool = false,
                      row: WorkReport? = nil, expected: Bool = false) -> String {
        if showcase {
            if !isBalance, let day = restDay(in: row), (expected ? day.expectedIncome : day.total.earned) == 0 { return formatted }
            return isBalance && unlocked && !balanceIsIncome ? formatted : maskNumbers(formatted)
        }
        return unlocked && !privacyEnabled ? formatted : "•••"
    }

    static func duration(_ seconds: Int, showcase: Bool, expected: Bool = false, signed: Bool = false, row: WorkReport? = nil) -> String {
        let text = WorkDurationInput.formatSeconds(seconds, signed: signed)
        let restZero = seconds == 0 && restDay(in: row).map { $0.total.seconds == 0 && $0.total.overtimeSeconds == 0 } == true
        return showcase && !expected && !restZero ? maskNumbers(text) : text
    }

    private static func restDay(in row: WorkReport?) -> WorkReportDay? {
        guard let row, row.days.count == 1, let day = row.days.first,
              day.expectedWorkSeconds == 0, day.expectedIncome == 0 else { return nil }
        return day
    }
}

struct WorkStatisticsView: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @ObservedObject var model: DayPerkModel
    @State private var exportError = ""
    @Environment(\.locale) private var locale
    @State private var period: WorkReportPeriod = .week
    @State private var selectedDate: Date
    @State private var activityDate: Date?
    @State private var showingExport = false
    @State private var chartPreview: ReportChartPreviewImage?

    init(model: DayPerkModel, period: WorkReportPeriod = .week) {
        self.model = model
        _period = State(initialValue: period)
        _selectedDate = State(initialValue: Self.currentBusinessDate(model: model))
    }

    static func currentBusinessDate(model: DayPerkModel) -> Date {
        model.businessDate
    }

    private var report: WorkReport {
        WorkReport.make(days: model.reportRecords, containing: selectedDate, period: period, calendar: model.workCalendar,
                        asOf: Self.currentBusinessDate(model: model),
                        expectedIncome: { model.expectedIncome(for: $0) }, expectedWorkSeconds: { model.expectedWorkSeconds(for: $0) },
                        leave: { model.leaveSummary(for: $0) })
    }

    private var showcaseMode: Bool { model.privacy.isStatisticsShowcaseEnabled }
    private var amountsVisible: Bool { !showcaseMode && !model.privacy.isPrivacyModeEnabled && model.access.settingsUnlocked }
    private var balancesVisible: Bool { model.access.settingsUnlocked && (showcaseMode || !model.privacy.isPrivacyModeEnabled) }

    private var activityDay: Date? { period == .day ? selectedDate : activityDate }
    private var activityInterval: DateInterval {
        WorkStatusReport.interval(containing: activityDay ?? selectedDate, period: activityDay == nil ? period : .day,
            calendar: model.workCalendar, dayStartMinute: model.dayStartMinute)
    }

    private func money(_ value: Double, row: WorkReport? = nil, expected: Bool = false) -> String {
        WorkReportPresentation.money(model.currency.formatAmount(value), showcase: showcaseMode,
            unlocked: model.access.settingsUnlocked, privacyEnabled: model.privacy.isPrivacyModeEnabled, row: row, expected: expected)
    }

    private func duration(_ seconds: Int, expected: Bool = false, signed: Bool = false, row: WorkReport? = nil) -> String {
        WorkReportPresentation.duration(seconds, showcase: showcaseMode, expected: expected, signed: signed, row: row)
    }

    var body: some View {
        let report = report
        let rows = report.rows(byWeek: period == .month, calendar: model.workCalendar)
        let plan = model.businessPlan
        let officialDays = reportOfficialDays
        let details = rows.map { rowDetail($0, plan: plan, officialDays: officialDays) }
        let widest = details.compactMap { $0 }.map {
            ($0 as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 9, weight: .medium)]).width
        }.max() ?? 0
        let rowDate = DateFormatter()
        rowDate.locale = locale
        rowDate.timeZone = model.workCalendar.timeZone
        rowDate.setLocalizedDateFormatFromTemplate(period == .month ? "MMdd" : "EEEMMdd")
        let summaryZeroContext = period == .day ? report : nil
        return GeometryReader { geometry in
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 8) {
                    periodControls
                    Spacer()
                    dateControls(report)
                    reportActions(report)
                }
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { areas, anchor in areas["statistics-toolbar"] = anchor }
                Text(dateRange(report) + " · " + L10n.text("ui.days_worked.f3fc9fe6") + " \(report.workedDays)")
                    .font(.headline).foregroundStyle(.secondary)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background {
                        if appearance.usesBackgroundImage {
                            RoundedRectangle(cornerRadius: 6).fill(appearance.palette.surface.opacity(0.96))
                        }
                    }.frame(maxWidth: .infinity).accessibilityIdentifier("report-date-range")
                    .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["report-date-range": $0] }
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        metric(L10n.text("ui.expected_income.7b122310"), value: money(report.expectedIncome, row: summaryZeroContext, expected: true))
                        metric(L10n.text("ui.time_value.a472b6c3"), value: money(report.earned, row: summaryZeroContext))
                        metric(L10n.text("ui.balance_income_value.7c914572"), value: signedMoney(report),
                               valueColor: WorkBalancePresentation.color(for: report.balance, visible: balancesVisible, decimalPlaces: model.currency.displayDecimalPlaces))
                    }
                    HStack(spacing: 12) {
                        metric(L10n.text("report.expected_work_time"), value: duration(report.expectedWorkSeconds, expected: true))
                        metric(L10n.text("ui.work_time.1a0937e5"), value: duration(report.workSeconds, row: summaryZeroContext))
                        metric(L10n.text("report.time_difference"), value: duration(report.timeDifferenceSeconds, signed: true, row: summaryZeroContext),
                               valueColor: WorkBalancePresentation.timeColor(for: report.timeDifferenceSeconds))
                    }
                }
                if report.paidLeaveDays + report.unpaidLeaveDays > 0 {
                HStack(spacing: 12) {
                    metric(L10n.text("leave.paid_time"), value: leaveAmount(days: report.paidLeaveDays), help: L10n.text("leave.report_help"))
                    metric(L10n.text("leave.unpaid_time"), value: leaveAmount(days: report.unpaidLeaveDays))
                }
                }
                let available = max(0, geometry.size.width - 48)
                let gutters: CGFloat = 2 * 14 + 6 * 12
                let dateWidth = max((available - gutters) / 7, ceil(widest) + 8)
                ScrollView(.horizontal) {
                    VStack(spacing: 0) {
                        columns([period == .month ? L10n.text("ui.week.5c553ec3") : L10n.text("ui.date.70d0c1b3"), L10n.text("report.expected_work_time"), L10n.text("ui.work_time.1a0937e5"), L10n.text("report.time_difference"),
                                 L10n.text("ui.expected_income.7b122310"), L10n.text("ui.time_value.a472b6c3"), L10n.text("report.money_difference")], dateWidth: dateWidth, header: true)
                        Divider()
                        ForEach(Array(rows.enumerated()), id: \.element.interval.start) { index, row in
                            let selected = activityDate.map { model.workCalendar.isDate($0, inSameDayAs: row.interval.start) } == true
                            let zeroContext = period == .month ? nil : row
                            let content = columns([period == .month ? weekLabel(row.interval, formatter: rowDate) : rowDate.string(from: row.interval.start),
                                     duration(WorkReportPresentation.displayedExpectedWorkSeconds(in: row), expected: true), duration(row.workSeconds, row: zeroContext), duration(row.timeDifferenceSeconds, signed: true, row: zeroContext),
                                     money(row.expectedIncome, row: zeroContext, expected: true), money(row.earned, row: zeroContext), signedMoney(row)], dateWidth: dateWidth, balance: row.balance, timeDifference: row.timeDifferenceSeconds, detail: details[index], gain: WorkReportPresentation.gainLabel(row,
                                        currency: model.currency, showcase: showcaseMode, amountsVisible: amountsVisible), isFuture: row.isFuture)
                                .background(selected && period == .week ? appearance.palette.color.opacity(0.14) : .clear)
                            if period == .week, model.workStatus.data.enabled {
                                Button { activityDate = selected ? nil : row.interval.start } label: { content }
                                    .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                            } else { content }
                            if row.interval.start != rows.last?.interval.start {
                                Divider().padding(.horizontal, 14)
                            }
                        }
                    }
                    .frame(width: max(available, dateWidth + gutters + 6 * 78))
                }
                .background(appearance.palette.surface, in: RoundedRectangle(cornerRadius: 12))
                    .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["statistics-table": $0] }
                if model.workStatus.data.enabled {
                    WorkStatusStatisticsView(controller: model.workStatus, interval: activityInterval, plan: model.businessPlan,
                        days: model.reportRecords, calendar: model.workCalendar, day: activityDay,
                        daySelection: period == .day ? nil : $activityDate,
                        selectionBounds: report.interval.start ... report.interval.end.addingTimeInterval(-1), maskDurations: showcaseMode)
                }
            }.frame(width: max(0, geometry.size.width - 48)).padding(24)
        }
        }.sheet(isPresented: $showingExport) { WorkReportExportView(model: model, interval: report.interval) }
            .sheet(item: $chartPreview) { ReportChartPreviewView(model: model, preview: $0) }
            .actionFeedback($exportError, isError: true)
            .onChange(of: period) { _, _ in activityDate = nil }
            .onChange(of: selectedDate) { _, _ in activityDate = nil }
    }

    private var periodControls: some View {
        HStack(spacing: 8) {
            Text(model.activeCurrencyCode).font(.caption).foregroundStyle(.secondary)
            BrewSegmentedControl(title: L10n.text("ui.report_period.f4f09df9"), selection: $period, options: [
                .init(value: WorkReportPeriod.day, title: L10n.text("ui.daily.21087896")),
                .init(value: WorkReportPeriod.week, title: L10n.text("ui.weekly.949ded34")),
                .init(value: WorkReportPeriod.month, title: L10n.text("ui.monthly.797f6f9c")),
            ], showsLabel: false).controlSize(.small)
            InfoHelp(text: L10n.text("report.balance_help")).frame(width: 18, height: 18)
        }.fixedSize()
    }

    private func dateControls(_ report: WorkReport) -> some View {
        HStack(spacing: 8) {
            Button { selectedDate = period.shiftedDate(selectedDate, by: -1, calendar: model.workCalendar) } label: {
                Image(systemName: "chevron.left").frame(width: 14, height: 16)
            }.help(period.previousTitle).accessibilityLabel(period.previousTitle).accessibilityIdentifier("report-previous")
                .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["report-previous": $0] }
            BrewDatePicker(title: L10n.text("ui.date_to_view.9aa34e3a"), selection: $selectedDate, calendar: model.workCalendar,
                showsLabel: false, monthsOnly: period == .month).controlSize(.small)
            Button { selectedDate = period.shiftedDate(selectedDate, by: 1, calendar: model.workCalendar) } label: {
                Image(systemName: "chevron.right").frame(width: 14, height: 16)
            }.help(period.nextTitle).accessibilityLabel(period.nextTitle).accessibilityIdentifier("report-next")
                .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["report-next": $0] }
            Button { selectedDate = Self.currentBusinessDate(model: model) } label: {
                Image(systemName: "scope").frame(width: 14, height: 16)
            }.help(period.currentTitle).accessibilityLabel(period.currentTitle).accessibilityIdentifier("report-current")
                .disabled(report.interval.start <= Self.currentBusinessDate(model: model) && Self.currentBusinessDate(model: model) < report.interval.end)
                .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["report-current": $0] }
        }.fixedSize()
    }

    private func reportActions(_ report: WorkReport) -> some View {
        HStack(spacing: 8) {
            Button {
                model.refreshHistoricalData()
                ActionToastCenter.shared.show(model.actionError ?? L10n.text("action.refreshed"), isError: model.actionError != nil)
            } label: {
                Label(L10n.text("ui.recalculate_history.3cc565bf"), systemImage: "arrow.clockwise")
            }.disabled(!model.access.settingsUnlocked).help(L10n.text("ui.recalculate_completed_dates_with_cu.3c6ee144"))
                .accessibilityIdentifier("report-recalculate")
            Button { showingExport = true } label: {
                Label(L10n.text("export.excel"), systemImage: "square.and.arrow.down")
            }.help(L10n.text("export.excel")).disabled(!amountsVisible).accessibilityIdentifier("report-export-excel")
            if model.workStatus.data.enabled {
                Button { exportChart() } label: {
                    Label(L10n.text("export.chart"), systemImage: "chart.pie")
                }.help(L10n.text("export.chart")).disabled(!amountsVisible).accessibilityIdentifier("report-export-chart")
            }
        }.labelStyle(.iconOnly).fixedSize()
    }

    private func leaveAmount(days: Double) -> String {
        let value = days.formatted(.number.locale(locale).precision(.fractionLength(0 ... 1)))
        return L10n.format("leave.day_count", showcaseMode ? WorkReportPresentation.maskNumbers(value) : value)
    }

    private var reportOfficialDays: [String: Bool] {
        if model.usesChinaPayroll {
            let days = ChinaHolidayCalendar.shared.cache.plans.values.flatMap(\.days)
            return Dictionary(days.map { ($0.date, $0.isOffDay) }, uniquingKeysWith: { _, last in last })
        }
        let days = RegionalHolidayCalendar.shared.days(country: model.regional.region.rawValue,
            subdivision: model.regional.selectedPolicy.subdivision)
        return Dictionary(days.map { ($0.date, true) }, uniquingKeysWith: { _, last in last })
    }

    private func rowDetail(_ row: WorkReport, plan: WorkPlan, officialDays: [String: Bool]) -> String? {
        let labels = WorkReportPresentation.scheduleLabels(row, plan: plan, calendar: model.workCalendar, officialDays: officialDays) +
             [("leave.paid_label", row.paidLeaveDays), ("leave.unpaid_label", row.unpaidLeaveDays)]
            .filter { $0.1 > 0 }.map { L10n.format($0.0, leaveAmount(days: $0.1)) }
        return labels.isEmpty ? nil : labels.joined(separator: " · ")
    }

    private func exportChart() {
        guard amountsVisible else { return }
        do {
            let data = try ReportChartExport.data(controller: model.workStatus, interval: activityInterval, plan: model.businessPlan,
                days: model.reportRecords, locale: locale, calendar: model.workCalendar, day: activityDay)
            chartPreview = try ReportChartPreviewImage(data: data,
                filename: "DayPerk-" + (activityDay.map { WorkPlan.dayKey($0, calendar: model.workCalendar) } ?? period.rawValue) + ".png")
        } catch { exportError = L10n.message(error) }
    }

    private func signedMoney(_ report: WorkReport) -> String {
        let value = MoneyDisplaySettings.normalizedForDisplay(report.balance, decimalPlaces: model.currency.displayDecimalPlaces)
        let formatted = (value > 0 ? "+" : "") + model.currency.formatAmount(value)
        return WorkReportPresentation.money(formatted, showcase: showcaseMode, unlocked: model.access.settingsUnlocked,
            privacyEnabled: model.privacy.isPrivacyModeEnabled, isBalance: true,
            balanceIsIncome: !WorkReportPresentation.canShareBalance(report))
    }

    private func weekLabel(_ interval: DateInterval, formatter: DateFormatter) -> String {
        let end = model.workCalendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.start
        return "\(formatter.string(from: interval.start)) – \(formatter.string(from: end))"
    }

    private func columns(_ values: [String], dateWidth: CGFloat, header: Bool = false, balance: Double? = nil, timeDifference: Int = 0, detail: String? = nil, gain: String? = nil, isFuture: Bool = false) -> some View {
        HStack(spacing: 12) {
            ForEach(values.indices, id: \.self) { index in
                WorkReportCell(value: values[index], numeric: !header && index != 0, detail: index == 0 ? detail : nil, gain: index == values.count - 1 ? gain : nil)
                    .frame(width: index == 0 ? dateWidth : nil)
                    .foregroundStyle(WorkReportPresentation.columnColor(header ? Color.secondary : index == 3 ? WorkBalancePresentation.timeColor(for: timeDifference) : index == values.count - 1 && balance != nil
                        ? WorkBalancePresentation.color(for: balance ?? 0, visible: balancesVisible, decimalPlaces: model.currency.displayDecimalPlaces) : Color.primary, index: index, isFuture: isFuture))
            }
        }.font(header ? .subheadline : .body).monospacedDigit()
            .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private func dateRange(_ report: WorkReport) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = model.workCalendar.timeZone
        formatter.dateStyle = .medium
        if period == .day {
            return formatter.string(from: report.interval.start)
        }
        let end = model.workCalendar.date(byAdding: .day, value: -1, to: report.interval.end)!
        return "\(formatter.string(from: report.interval.start)) – \(formatter.string(from: end))"
    }

    private func metric(_ title: String, value: String, valueColor: Color = .primary, help: String? = nil) -> some View {
        WorkReportMetricCard(appearance: appearance, title: title, value: value, valueColor: valueColor, help: help)
    }
}

struct WorkReportCell: View {
    let value: String
    let numeric: Bool
    let detail: String?
    var gain: String? = nil

    var body: some View {
        Text(value)
            .font(numeric ? .system(.body, design: .monospaced) : nil)
            .frame(minWidth: 0, maxWidth: .infinity)
            .lineLimit(1).minimumScaleFactor(0.65)
            .overlay(alignment: .bottomTrailing) {
                if let gain {
                    Text(gain)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(AppearanceSettings.shared.palette.success)
                        .lineLimit(1).fixedSize()
                        .frame(height: 12).offset(y: 12)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if let detail {
                    Text(detail)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(height: 12)
                        .offset(y: 12)
                        .allowsHitTesting(false)
                }
            }
    }
}
