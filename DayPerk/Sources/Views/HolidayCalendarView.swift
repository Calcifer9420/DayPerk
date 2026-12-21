import SwiftUI

extension LeaveKind {
    var color: Color { self == .compensatory ? AppearanceSettings.shared.palette.compensatory : AppearanceSettings.shared.palette.leave }
}

enum CalendarDayKind {
    case work, rest, holiday, makeup, overtime, leave, compensatoryLeave
    var color: Color { color(in: AppearanceSettings.shared.palette) }
    func color(in palette: BrewPalette) -> Color {
        switch self {
        case .leave: return palette.leave
        case .compensatoryLeave: return palette.compensatory
        case .work: return palette.isDark ? .white.opacity(0.76) : .black.opacity(0.70)
        case .rest: return palette.rest
        case .holiday: return palette.holiday
        case .makeup: return palette.makeup
        case .overtime: return palette.danger
        }
    }
    var title: String {
        switch self {
        case .leave: return L10n.text("leave.short")
        case .compensatoryLeave: return LeaveKind.compensatory.title
        case .work: return L10n.text("ui.work.104ab921")
        case .rest: return L10n.text("ui.rest.05863ec2")
        case .holiday: return L10n.text("ui.holiday.992b3299")
        case .makeup: return L10n.text("ui.make_up_workday.07f65c10")
        case .overtime: return L10n.text("ui.overtime.de4d7bb8")
        }
    }
}

struct HolidayCalendarView: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Binding var overrides: [String: Bool]
    @Binding var selectedDate: Date
    var overtimeDates: [String: Double]
    var region: PayrollRegion
    var subdivision: String
    var rhythm: WorkRhythm
    var weekdays: Set<Int>
    var leaveDays: [String: LeaveDay]
    var workCalendar: Calendar
    var selectionEnd: Binding<Date>?
    var selectionBegan: (() -> Void)?
    var confirmedRange: ClosedRange<Date>?
    var selectionBounds: ClosedRange<Date>?
    var selectionID: UUID?
    var showsRefreshButton: Bool
    @State private var awaitingRangeEnd = false
    @ObservedObject private var china = ChinaHolidayCalendar.shared
    @ObservedObject private var international = RegionalHolidayCalendar.shared
    @ObservedObject private var language = LocalizationManager.shared
    @State private var month: Date

    init(overrides: Binding<[String: Bool]>, selectedDate: Binding<Date>, overtimeDates: [String: Double] = [:],
         region: PayrollRegion = .china, subdivision: String = "", rhythm: WorkRhythm = WorkRhythm(),
         weekdays: Set<Int> = [2, 3, 4, 5, 6], workCalendar: Calendar = .current, leaveDays: [String: LeaveDay] = [:],
         selectionEnd: Binding<Date>? = nil, selectionBegan: (() -> Void)? = nil,
         confirmedRange: ClosedRange<Date>? = nil, selectionBounds: ClosedRange<Date>? = nil, selectionID: UUID? = nil, showsRefreshButton: Bool = true) {
        _overrides = overrides; _selectedDate = selectedDate
        _month = State(initialValue: selectedDate.wrappedValue)
        self.overtimeDates = overtimeDates; self.region = region; self.subdivision = subdivision
        self.selectionEnd = selectionEnd; self.selectionBegan = selectionBegan
        self.confirmedRange = confirmedRange; self.selectionBounds = selectionBounds; self.selectionID = selectionID
        self.showsRefreshButton = showsRefreshButton
        self.leaveDays = leaveDays
        self.rhythm = rhythm; self.weekdays = weekdays; self.workCalendar = workCalendar
    }
    private var palette: BrewPalette { paletteOverride ?? appearance.palette }
    private var style: BrewVisualStyle { styleOverride ?? appearance.style }
    private var readingColor: Color { palette.isDark ? .white.opacity(0.94) : Color(white: 0.14) }
    private var calendar: Calendar {
        var value = workCalendar; value.locale = language.currentLocale; value.firstWeekday = 2; return value
    }
    private func key(_ date: Date) -> String { WorkPlan.dayKey(date, calendar: calendar) }
    private var foreignDays: [RegionalHoliday] { international.days(country: region.rawValue, subdivision: subdivision) }
    private func official(_ date: Date) -> (name: String, off: Bool)? {
        if region == .china, let day = china.cache.plans.values.flatMap(\.days).first(where: { $0.date == key(date) }) {
            return (day.name, day.isOffDay)
        }
        return foreignDays.first { $0.date == key(date) }.map { ($0.name, true) }
    }
    private func activeLeave(_ date: Date) -> LeaveDay? {
        let day = key(date)
        let scheduled: Bool
        if overtimeDates[day] != nil { scheduled = true }
        else if let value = overrides[day] { scheduled = value }
        else if rhythm.observesPublicHolidays != false, let value = official(date) { scheduled = !value.off }
        else { scheduled = rhythm.enabled ? rhythm.isWorkday(date, calendar: calendar) : weekdays.contains(calendar.component(.weekday, from: date)) }
        return scheduled ? leaveDays[day] : nil
    }
    private func kind(_ date: Date) -> CalendarDayKind {
        let day = key(date)
        if let leave = activeLeave(date) { return leave.isCompensatory ? .compensatoryLeave : .leave }
        if overtimeDates[day] != nil { return .overtime }
        if let override = overrides[day] {
            return override ? .makeup : official(date)?.off == true ? .holiday : .rest
        }
        if rhythm.observesPublicHolidays != false, let plan = official(date) { return plan.off ? .holiday : .makeup }
        let work = rhythm.enabled ? rhythm.isWorkday(date, calendar: calendar) : weekdays.contains(calendar.component(.weekday, from: date))
        return work ? .work : .rest
    }
    private var cells: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month), let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        var result = Array<Date?>(repeating: nil, count: (calendar.component(.weekday, from: interval.start) + 5) % 7)
        result += days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: interval.start) }.map(Optional.some)
        while result.count < 42 { result.append(nil) }
        return result
    }
    private var holidaySource: String? {
        guard region != .china, region != .custom,
              let provider = PayrollCatalog.bundled.holidayProviders.first(where: { $0.country == region.rawValue }) else { return nil }
        var lines: [String] = []
        if let url = HolidayFeed.supplementalURL(region.rawValue), region.rawValue != "SG" {
            lines.append(L10n.text("holiday.source_label") + ": OpenHolidays API · ODbL 1.0")
            lines.append(url)
            lines.append("https://opendatacommons.org/licenses/odbl/1-0/")
        }
        if let source = provider.sourceName, !source.isEmpty {
            lines.append(L10n.text("holiday.source_label") + ": " + source)
        }
        if !provider.officialURL.isEmpty { lines.append(provider.officialURL) }
        if let license = provider.licenseName, !license.isEmpty {
            lines.append(L10n.text("holiday.license_label") + ": " + license)
        }
        if let address = provider.licenseURL, !address.isEmpty { lines.append(address) }
        if let updated = provider.sourceUpdatedAt, !updated.isEmpty {
            lines.append(L10n.text("holiday.source_version_label") + ": " + updated)
        }
        lines.append(L10n.text(["official-bundled", "macau"].contains(provider.kind) && HolidayFeed.supplementalURL(region.rawValue) == nil
            ? "holiday.bundled_notice" : "holiday.online_notice"))
        lines.append(L10n.text("holiday.reference_notice"))
        return lines.joined(separator: "\n")
    }
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(month.formatted(.dateTime.year().month(.wide).locale(language.currentLocale))).font(.headline)
                Spacer()
                Button { move(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel(L10n.text("ui.previous_month.6a276950"))
                Button(L10n.text("ui.today.d5f5a7a0")) {
                    let today = selectionBounds.map { min(max(Date(), $0.lowerBound), $0.upperBound) } ?? Date()
                    month = today; if selectionEnd == nil { selectedDate = today }
                }
                Button { move(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel(L10n.text("ui.next_month.74e53211"))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(0 ..< 7) { offset in
                    Text(calendar.shortStandaloneWeekdaySymbols[(offset + 1) % 7]).font(.caption).foregroundStyle(readingColor.opacity(0.78))
                }
                ForEach(Array(cells.enumerated()), id: \.offset) { _, date in
                    if let date { cell(date) } else { Color.clear.frame(height: 48) }
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    legend([.makeup, .overtime, .rest, .holiday, .compensatoryLeave, .leave])
                    Spacer(minLength: 8)
                    if showsRefreshButton { refreshButton }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        legend([.makeup, .overtime])
                        Spacer(minLength: 8)
                        if showsRefreshButton { refreshButton }
                    }
                    legend([.rest, .holiday, .compensatoryLeave, .leave])
                }
            }.font(.caption)
            Text(official(selectedDate).map { L10n.text($0.name) } ?? " ")
                .font(.caption).foregroundStyle(kind(selectedDate).color(in: palette))
                .frame(maxWidth: .infinity, alignment: .leading)
        }.foregroundStyle(readingColor).environment(\.colorScheme, palette.scheme)
            .padding(.vertical, 8).onChange(of: selectedDate) { _, value in month = value }
            .onChange(of: selectionID) { _, _ in awaitingRangeEnd = false }
            .onChange(of: selectionEnd?.wrappedValue) { _, value in if let value { month = value } }
            .onChange(of: selectionEnd != nil) { _, _ in awaitingRangeEnd = false }
    }
    @ViewBuilder private var refreshButton: some View {
        let button = Button {
            Task {
                if region == .china {
                    overrides = await china.refresh(overrides: overrides, currentOverrides: { overrides })
                    ActionToastCenter.shared.show(china.result, isError: china.hasRefreshFailures)
                } else {
                    await international.refresh(country: region.rawValue, calendar: calendar)
                    ActionToastCenter.shared.show(international.errorMessage.isEmpty ? L10n.text("action.refreshed") : international.errorMessage, isError: !international.errorMessage.isEmpty)
                }
            }
        } label: {
            let years = HolidayFeed.years((region == .china ? ChinaHolidayCalendar.calendar : calendar).component(.year, from: Date()))
            Label(L10n.text("ui.refresh_holidays.6bead756") + " \(years.lowerBound)–\(years.upperBound)", systemImage: "arrow.clockwise")
        }.disabled(region == .custom || china.refreshing || international.refreshing)
        if let holidaySource { button.help(holidaySource) } else { button }
    }
    private func legend(_ kinds: [CalendarDayKind]) -> some View {
        HStack(spacing: 10) {
            ForEach(kinds, id: \.title) { item in
                Label(item.title, systemImage: "circle.fill").foregroundStyle(item.color(in: palette))
            }
        }.fixedSize()
    }
    private func select(_ date: Date) {
        if let bounds = selectionBounds, !contains(date, in: bounds) { return }
        guard let selectionEnd else { selectedDate = date; return }
        if awaitingRangeEnd {
            let first = selectedDate
            selectedDate = min(first, date); selectionEnd.wrappedValue = max(first, date)
            awaitingRangeEnd = false
        } else {
            selectedDate = date; selectionEnd.wrappedValue = date
            selectionBegan?(); awaitingRangeEnd = true
        }
    }

    private func move(_ offset: Int) { if let next = calendar.date(byAdding: .month, value: offset, to: month) { month = next } }
    private func contains(_ date: Date, in range: ClosedRange<Date>) -> Bool {
        calendar.startOfDay(for: date) >= calendar.startOfDay(for: range.lowerBound)
            && calendar.startOfDay(for: date) <= calendar.startOfDay(for: range.upperBound)
    }
    private func cell(_ date: Date) -> some View {
        let status = kind(date), selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let end = selectionEnd?.wrappedValue ?? selectedDate
        let last = selectionEnd != nil && calendar.isDate(date, inSameDayAs: end)
        let inRange = selectionEnd != nil && calendar.startOfDay(for: date) >= calendar.startOfDay(for: min(selectedDate, end))
            && calendar.startOfDay(for: date) <= calendar.startOfDay(for: max(selectedDate, end))
        let shift = rhythm.customSchedule(for: key(date))
        let shiftLabel = shift.map { String(format: "%02d:%02d–%02d:%02d", $0.startMinute / 60, $0.startMinute % 60, $0.endMinute / 60, $0.endMinute % 60) }
        let label = activeLeave(date).map { $0.summary } ?? overtimeDates[key(date)].map { "\(L10n.text("ui.ot.c2d4fe38")) \($0.formatted(.number.precision(.fractionLength(0 ... 2))))×" }
            ?? (status == .work ? shiftLabel ?? " " : L10n.text(status.title))
        return Button { select(date) } label: {
            HolidayCalendarDayContent(day: calendar.component(.day, from: date), label: label, kind: status,
                style: style, palette: palette, selected: selected || last, inRange: inRange,
                confirmed: confirmedRange.map { contains(date, in: $0) } == true,
                holidayDot: rhythm.observesPublicHolidays == false && official(date)?.off == true,
                isSelectable: selectionBounds.map { contains(date, in: $0) } ?? true)
                .background {
                    if let range = confirmedRange, contains(date, in: range) {
                        GeometryReader { geometry in
                            Path { path in
                                let center = geometry.size.width / 2
                                if !calendar.isDate(date, inSameDayAs: range.lowerBound) {
                                    path.move(to: CGPoint(x: -3, y: 16.5)); path.addLine(to: CGPoint(x: center - 15, y: 16.5))
                                }
                                if !calendar.isDate(date, inSameDayAs: range.upperBound) {
                                    path.move(to: CGPoint(x: center + 15, y: 16.5)); path.addLine(to: CGPoint(x: geometry.size.width + 3, y: 16.5))
                                }
                            }.stroke(palette.leave.opacity(0.65), lineWidth: 2)
                        }
                    }
                }
                .contentShape(Rectangle())
        }.buttonStyle(HolidayCalendarDayButtonStyle()).disabled(selectionBounds.map { !contains(date, in: $0) } ?? false)
            .accessibilityLabel(key(date) + " " + L10n.text(status.title) + " " + label)
            .accessibilityIdentifier("holiday-calendar-day-" + key(date))
    }
}

struct HolidayCalendarDayContent: View {
    var day: Int
    var label: String
    var kind: CalendarDayKind
    var style: BrewVisualStyle
    var palette: BrewPalette
    var selected = false
    var inRange = false
    var confirmed = false
    var holidayDot = false
    var isSelectable = true

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Text(String(day)).font(.callout).monospacedDigit()
                    .foregroundStyle(palette.isDark ? Color.white.opacity(0.94) : Color(white: 0.14))
                if holidayDot { Circle().fill(palette.holiday).frame(width: 4, height: 4).offset(x: 18) }
            }.frame(width: 26, height: 24)
                .overlay(Circle().stroke(confirmed ? palette.leave.opacity(0.8) : .clear, lineWidth: 1.5))
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(kind.color(in: palette))
                .lineLimit(1).minimumScaleFactor(0.7).frame(height: 12)
        }.shadow(color: palette.canvas.opacity(0.85), radius: 0.7)
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(selected ? palette.color.opacity(0.20) : inRange ? palette.color.opacity(0.10)
                : palette.color.opacity(isSelectable ? 0.045 : 0.018), in: BrewContour(style: style))
            .overlay(BrewContour(style: style).stroke(selected ? palette.color : .clear))
    }
}


struct HolidayCalendarDayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
    }
}
