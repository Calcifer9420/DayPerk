import SwiftUI

struct BrewDatePicker: View {
    var title: String
    @Binding var selection: Date
    var calendar: Calendar
    var bounds: ClosedRange<Date>? = nil
    var showsLabel = true
    var showsYear = true
    var monthsOnly = false
    var iconOnly = false
    var rangeEnd: Binding<Date?>? = nil
    var startEditable = true
    var formField = false
    @ObservedObject private var appearance = AppearanceSettings.shared
    @ObservedObject private var language = LocalizationManager.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride
    private var style: BrewVisualStyle { styleOverride ?? appearance.style }
    private var palette: BrewPalette { paletteOverride ?? appearance.palette }
    @State private var presented = false
    @State private var month: Date = Date()
    @State private var choosingRangeEnd = false
    @State private var hovered = false
    private var locale: Locale { language.currentLocale }

    private var localizedCalendar: Calendar {
        var value = calendar; value.locale = locale; value.firstWeekday = 2; return value
    }
    private func label(_ date: Date, template: String) -> String {
        let formatter = DateFormatter(); formatter.calendar = localizedCalendar; formatter.locale = locale
        formatter.timeZone = calendar.timeZone; formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }
    var body: some View {
        Group {
            if showsLabel { LabeledContent { trigger } label: { Text(title) } }
            else { trigger }
        }
    }
    private var trigger: some View {
        Group {
            if formField {
                triggerButton.buttonStyle(.plain).foregroundStyle(.primary)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(BrewDateFieldSurface(active: presented, hovered: hovered))
                    .onHover { hovered = $0 }
            } else { triggerButton.buttonStyle(BrewButtonStyle()) }
        }.accessibilityLabel(title)
            .accessibilityValue(label(selection, template: monthsOnly ? "yMMMM" : "yMMMd") + (rangeEnd?.wrappedValue.map { " — " + label($0, template: "yMMMd") } ?? ""))
            .popover(isPresented: $presented, arrowEdge: .bottom) { calendarPanel.presentationBackground(.clear) }
    }

    private var triggerButton: some View {
        Button { month = selection; choosingRangeEnd = !startEditable; presented.toggle() } label: {
            HStack(spacing: 7) {
                Image(systemName: "calendar").font(.system(size: 12))
                if !iconOnly {
                    Text(label(selection, template: monthsOnly ? "yMMMM" : showsYear ? "yMMMd" : "MMMd")).monospacedDigit()
                    if let end = rangeEnd?.wrappedValue {
                        Text("—").foregroundStyle(.secondary)
                        Text(label(end, template: showsYear ? "yMMMd" : "MMMd")).monospacedDigit()
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
            }.fixedSize()
        }
    }
    var calendarPanel: some View {
        VStack(spacing: 14) {
            if rangeEnd != nil {
                BrewSegmentedControl(title: title, selection: $choosingRangeEnd,
                    options: [.init(value: false, title: L10n.text("goals.start")), .init(value: true, title: L10n.text("goals.deadline"))],
                    showsLabel: false).controlSize(.small).disabled(!startEditable)
            }
            HStack(spacing: 8) {
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(palette.color)
                    .accessibilityLabel(L10n.text(monthsOnly ? "date.previous_year" : "ui.previous_month.6a276950"))
                    .disabled(!canMove(-1))
                Spacer(minLength: 0)
                Menu {
                    ForEach(1900 ... 2100, id: \.self) { year in
                        Button(String(year)) { setMonth(year: year, number: localizedCalendar.component(.month, from: month)) }
                    }
                } label: { Text(String(localizedCalendar.component(.year, from: month))).fontWeight(.semibold) }
                    .menuStyle(.borderlessButton).fixedSize().brewMenuTheme()
                if !monthsOnly {
                    Menu {
                        ForEach(1 ... 12, id: \.self) { number in
                            Button(localizedCalendar.standaloneMonthSymbols[number - 1]) {
                                setMonth(year: localizedCalendar.component(.year, from: month), number: number)
                            }
                        }
                    } label: { Text(label(month, template: "MMMM")).fontWeight(.semibold) }
                        .menuStyle(.borderlessButton).fixedSize().brewMenuTheme()
                }
                Spacer(minLength: 0)
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(palette.color)
                    .accessibilityLabel(L10n.text(monthsOnly ? "date.next_year" : "ui.next_month.74e53211"))
                    .disabled(!canMove(1))
            }
            if monthsOnly { monthGrid } else { dayGrid }
            Divider()
            HStack {
                Button(L10n.text(monthsOnly ? "date.this_month" : "ui.today.d5f5a7a0")) { choose(Date()) }
                    .disabled(!isAllowed(Date()))
                Spacer()
                BrewManagementButton(action: .cancel) { presented = false }
                    .accessibilityLabel(L10n.text("ui.cancel.2cd0f3be")).help(L10n.text("ui.cancel.2cd0f3be")).keyboardShortcut(.cancelAction)
            }
        }.padding(16).frame(width: 312)

            .foregroundStyle(.primary).background(BrewSecondarySurface(level: style.skin.datePickerSurfaceLevel))
            .preferredColorScheme(palette.scheme).tint(palette.color).buttonStyle(BrewButtonStyle())
    }
    private var dayGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(0 ..< 7) { index in
                Text(localizedCalendar.veryShortStandaloneWeekdaySymbols[(index + 1) % 7])
                    .font(.caption).foregroundStyle(style.skin.titleUsesPrimary ? Color.primary : Color.secondary).frame(height: 22)
            }
            ForEach(Array(Self.days(in: month, calendar: localizedCalendar).enumerated()), id: \.offset) { _, date in
                if let date {
                    let selected = localizedCalendar.isDate(date, inSameDayAs: selection)
                        || rangeEnd?.wrappedValue.map { localizedCalendar.isDate(date, inSameDayAs: $0) } == true
                    let inRange = rangeEnd?.wrappedValue.map { Self.contains(date, in: min(selection, $0)...max(selection, $0), calendar: localizedCalendar) } == true
                    Button { choose(date) } label: {
                        Text(String(localizedCalendar.component(.day, from: date))).monospacedDigit()
                            .frame(maxWidth: .infinity).frame(height: 32)
                            .foregroundStyle(selected ? palette.onAccent : .primary)
                            .background(selected ? palette.color : inRange ? palette.color.opacity(0.16) : .clear, in: BrewContour(style: style))
                            .overlay(BrewContour(style: style).stroke(localizedCalendar.isDateInToday(date) ? palette.color : .clear))
                    }.buttonStyle(.plain).disabled(!isAllowed(date)).opacity(isAllowed(date) ? 1 : 0.25)
                        .accessibilityLabel(label(date, template: "yMMMMdEEEE"))
                        .accessibilityIdentifier("date-picker-day-" + WorkPlan.dayKey(date, calendar: localizedCalendar))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                } else { Color.clear.frame(height: 32) }
            }
        }
    }
    private var monthGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 8) {
            ForEach(1 ... 12, id: \.self) { number in
                let date = localizedCalendar.date(from: DateComponents(year: localizedCalendar.component(.year, from: month), month: number, day: 1)) ?? month
                let selected = localizedCalendar.isDate(date, equalTo: selection, toGranularity: .month)
                Button { choose(date) } label: {
                    Text(localizedCalendar.shortStandaloneMonthSymbols[number - 1]).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .foregroundStyle(selected ? palette.onAccent : palette.color)
                        .background(palette.color.opacity(selected ? 1 : 0.1), in: BrewContour(style: style))
                }.buttonStyle(.plain).disabled(!isAllowed(date))
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
    private func isAllowed(_ date: Date) -> Bool {
        if rangeEnd != nil, !startEditable, localizedCalendar.startOfDay(for: date) < localizedCalendar.startOfDay(for: selection) { return false }
        guard let bounds else { return true }
        return Self.contains(date, in: bounds, calendar: localizedCalendar)
    }
    private func choose(_ value: Date) {
        let date = monthsOnly ? (localizedCalendar.dateInterval(of: .month, for: value)?.start ?? value) : value
        guard isAllowed(date) else { return }
        if let rangeEnd {
            let result = Self.rangeSelection(start: selection, end: rangeEnd.wrappedValue, chosen: date,
                choosingEnd: choosingRangeEnd, startEditable: startEditable, calendar: localizedCalendar)
            selection = result.start
            rangeEnd.wrappedValue = result.end
            choosingRangeEnd = true
            if result.complete { presented = false }
            return
        }
        let time = localizedCalendar.dateComponents([.hour, .minute, .second], from: selection)
        selection = localizedCalendar.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0, of: date) ?? date
        presented = false
    }
    private func setMonth(year: Int, number: Int) {
        if let value = localizedCalendar.date(from: DateComponents(year: year, month: number, day: 1)) { month = value }
    }
    private func canMove(_ value: Int) -> Bool {
        guard let bounds, let next = localizedCalendar.date(byAdding: monthsOnly ? .year : .month, value: value, to: month),
              let interval = localizedCalendar.dateInterval(of: monthsOnly ? .year : .month, for: next) else { return true }
        return interval.end > localizedCalendar.startOfDay(for: bounds.lowerBound) && interval.start <= localizedCalendar.startOfDay(for: bounds.upperBound)
    }
    private func move(_ value: Int) {
        guard canMove(value), let start = localizedCalendar.dateInterval(of: .month, for: month)?.start,
              let next = localizedCalendar.date(byAdding: monthsOnly ? .year : .month, value: value, to: start) else { return }
        month = next
    }
    static func days(in month: Date, calendar: Calendar) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month), let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let offset = (calendar.component(.weekday, from: interval.start) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset) + range.map { calendar.date(byAdding: .day, value: $0 - 1, to: interval.start) }
    }
    static func contains(_ date: Date, in bounds: ClosedRange<Date>, calendar: Calendar) -> Bool {
        calendar.startOfDay(for: date) >= calendar.startOfDay(for: bounds.lowerBound) && calendar.startOfDay(for: date) <= calendar.startOfDay(for: bounds.upperBound)
    }

    static func rangeSelection(start: Date, end: Date?, chosen: Date, choosingEnd: Bool, startEditable: Bool, calendar: Calendar) -> (start: Date, end: Date?, complete: Bool) {
        let value = calendar.startOfDay(for: chosen)
        let first = calendar.startOfDay(for: start)
        if !choosingEnd && startEditable { return (value, max(value, end ?? value), false) }
        if value < first { return startEditable ? (value, first, true) : (start, end, false) }
        return (start, value, true)
    }
}
