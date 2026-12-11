import Foundation

enum ReportExportGrouping: String, CaseIterable, Identifiable {
    case day, week, month, year
    var id: Self { self }
    var title: String { L10n.text("export.group." + rawValue) }
    var component: Calendar.Component {
        switch self { case .day: .day; case .week: .weekOfYear; case .month: .month; case .year: .year }
    }
}

enum ReportExportField: String, CaseIterable, Identifiable {
    case currency, expectedHours, workedHours, timeDifference, expectedIncome, timeValue, balance, overtime, unpaidOvertime, paidLeaveHours, unpaidLeaveHours, paidLeaveDays, unpaidLeaveDays
    var id: Self { self }
    var title: String {
        let keys: [Self: String] = [.currency: "export.currency", .expectedHours: "report.expected_work_time", .workedHours: "ui.work_time.1a0937e5",
            .timeDifference: "report.time_difference", .expectedIncome: "ui.expected_income.7b122310", .timeValue: "ui.time_value.a472b6c3", .balance: "report.money_difference",
            .overtime: "export.overtime", .unpaidOvertime: "export.unpaid_overtime", .paidLeaveHours: "leave.paid_hours", .unpaidLeaveHours: "leave.unpaid_hours",
            .paidLeaveDays: "leave.paid_days", .unpaidLeaveDays: "leave.unpaid_days"]
        return L10n.text(keys[self]!)
    }
    static let defaults = Set(allCases.filter { ![.overtime, .unpaidOvertime].contains($0) })
    var isDuration: Bool { [.expectedHours, .workedHours, .timeDifference, .overtime, .unpaidOvertime, .paidLeaveHours, .unpaidLeaveHours].contains(self) }
    func value(_ report: WorkReport) -> Double {
        switch self {
        case .currency: 0
        case .expectedHours: Double(report.expectedWorkSeconds) / 86400
        case .workedHours: Double(report.workSeconds) / 86400
        case .timeDifference: Double(report.timeDifferenceSeconds) / 86400
        case .expectedIncome: report.expectedIncome
        case .timeValue: report.earned
        case .balance: report.balance
        case .overtime: report.overtimeSeconds / 86400
        case .unpaidOvertime: report.unpaidOvertimeSeconds / 86400
        case .paidLeaveHours: report.paidLeaveSeconds / 86400
        case .unpaidLeaveHours: report.unpaidLeaveSeconds / 86400
        case .paidLeaveDays: report.paidLeaveDays
        case .unpaidLeaveDays: report.unpaidLeaveDays
        }
    }
    func style(_ value: Double) -> Int {
        if self == .timeDifference { return value > 0 ? 6 : value < 0 ? 7 : 2 }
        if self == .balance { return abs(value) < 0.005 ? 3 : value > 0 ? 4 : 5 }
        return isDuration ? 2 : 3
    }
}

struct ReportExportStyle: Equatable {
    var balanceColors = true
    var fontSize: CGFloat = 11
    var rowSpacing: CGFloat = 8
    var rowHeight: CGFloat { fontSize + rowSpacing + 3 }
}

struct ReportExportOptions: Equatable {
    var start: Date
    var end: Date
    var grouping: ReportExportGrouping = .day
    var fields = ReportExportField.defaults
    var includeWorkStatus = false
    var style = ReportExportStyle()

    func interval(calendar: Calendar) throws -> DateInterval {
        let start = calendar.startOfDay(for: start), last = calendar.startOfDay(for: end)
        guard start <= last, let end = calendar.date(byAdding: .day, value: 1, to: last),
              let days = calendar.dateComponents([.day], from: start, to: end).day, days <= 36_600,
              !fields.isEmpty || includeWorkStatus else { throw DayPerkInputError(message: L10n.text("export.invalid_options")) }
        return DateInterval(start: start, end: end)
    }

    func groups(_ report: WorkReport, calendar source: Calendar) -> [WorkReport] {
        var calendar = source; calendar.firstWeekday = 2
        var groups: [[WorkReportDay]] = []
        var previous: Date?
        for day in report.days {
            let key = calendar.dateInterval(of: grouping.component, for: day.date)?.start ?? day.date
            if key != previous { groups.append([]); previous = key }
            groups[groups.count - 1].append(day)
        }
        return groups.compactMap { days in
            guard let first = days.first, let last = days.last, let end = calendar.date(byAdding: .day, value: 1, to: last.date) else { return nil }
            return WorkReport(interval: DateInterval(start: first.date, end: end), days: days)
        }
    }
}

enum ConfiguredReportExport {
    static func cells(report: WorkReport, options: ReportExportOptions, currency: String, calendar: Calendar,
                     statuses: [WorkStatusDefinition] = [], statusTotals: (DateInterval) -> [String: Double] = { _ in [:] }) throws -> [[ReportExcelExport.Cell]] {
        let interval = try options.interval(calendar: calendar)
        guard report.interval == interval else { throw DayPerkInputError(message: L10n.text("export.invalid_options")) }
        let selected = ReportExportField.allCases.filter { options.fields.contains($0) }
        let definitions = options.includeWorkStatus ? statuses : []
        var rows: [[ReportExcelExport.Cell]] = [[.text(L10n.text("ui.date.70d0c1b3"))] + selected.map { .text($0.title) } + definitions.map { .text($0.title) }]
        let groups = options.groups(report, calendar: calendar)
        var totals = Array(repeating: 0.0, count: selected.count + definitions.count)
        for group in groups {
            let first = WorkPlan.dayKey(group.interval.start, calendar: calendar)
            let last = WorkPlan.dayKey(group.interval.end.addingTimeInterval(-1), calendar: calendar)
            var row: [ReportExcelExport.Cell] = [.text(first == last ? first : first + " – " + last)]
            for (index, field) in selected.enumerated() {
                let value = field.value(group); totals[index] += value
                row.append(field == .currency ? .text(currency) : .number(value, field.style(value)))
            }
            let status = options.includeWorkStatus ? statusTotals(group.interval) : [:]
            for (index, definition) in definitions.enumerated() {
                let value = max(0, status[definition.id] ?? 0) / 86400
                totals[selected.count + index] += value; row.append(.number(value, 2))
            }
            rows.append(row)
        }
        let last = rows.count
        var total: [ReportExcelExport.Cell] = [.text(L10n.text("export.total"))]
        for (index, value) in totals.enumerated() {
            if index < selected.count, selected[index] == .currency { total.append(.text(currency)); continue }
            let style = index < selected.count ? selected[index].style(value) : 2
            let column = ReportExcelExport.columnName(index + 1)
            total.append(.formula("SUM(\(column)2:\(column)\(last))", value, style))
        }
        rows.append(total)
        return rows
    }

    static func data(report: WorkReport, options: ReportExportOptions, currency: String, calendar: Calendar,
                     statuses: [WorkStatusDefinition] = [], statusTotals: (DateInterval) -> [String: Double] = { _ in [:] }) throws -> Data {
        let rows = try cells(report: report, options: options, currency: currency, calendar: calendar, statuses: statuses, statusTotals: statusTotals)
        let interval = report.interval
        let range = WorkPlan.dayKey(interval.start, calendar: calendar) + " – " + WorkPlan.dayKey(interval.end.addingTimeInterval(-1), calendar: calendar)
        return ReportExcelExport.workbook(rows: rows, title: L10n.text("export.report_title"), range: range, style: options.style)
    }

}
