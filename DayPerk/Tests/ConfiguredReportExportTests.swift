import Foundation
import Testing
@testable import DayPerk

struct ConfiguredReportExportTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian); value.timeZone = TimeZone(identifier: "Asia/Shanghai")!; return value
    }
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
    private func report(_ options: ReportExportOptions) throws -> WorkReport {
        let interval = try options.interval(calendar: calendar)
        let records = [WorkDayTotal(id: "2025-12-31", seconds: 3600, earned: 100), WorkDayTotal(id: "2026-01-01", seconds: 7200, earned: 200)]
        return WorkReport.make(days: records, interval: interval, calendar: calendar, asOf: date(2026, 12, 1), expectedIncome: { _ in 300 })
    }
    @Test func partialMonthsAndYearsKeepOnlyTheSelectedRangeAndPreserveTotals() throws {
        var options = ReportExportOptions(start: date(2025, 12, 20), end: date(2026, 2, 10))
        let value = try report(options)
        options.grouping = .month
        let months = options.groups(value, calendar: calendar)
        #expect(months.map { $0.days.count } == [12, 31, 10])
        #expect(months.reduce(0) { $0 + $1.workSeconds } == value.workSeconds)
        #expect(months.reduce(0) { $0 + $1.earned } == value.earned)
        options.grouping = .year
        #expect(options.groups(value, calendar: calendar).map { $0.days.count } == [12, 41])
        options.grouping = .week
        #expect(options.groups(value, calendar: calendar).allSatisfy { $0.days.count <= 7 })
        options.end = options.start.addingTimeInterval(-86400)
        #expect(throws: (any Error).self) { try options.interval(calendar: calendar) }
    }
    @Test func selectedFieldsAndStatusColumnsProduceCenteredExcelBeyondColumnZ() throws {
        var options = ReportExportOptions(start: date(2025, 12, 31), end: date(2026, 1, 1))
        options.fields = [.workedHours, .balance]; options.includeWorkStatus = true
        let statuses = (0..<30).map { WorkStatusDefinition(id: "custom\($0)", name: "状态\($0)", colorHex: "#5599BB") }
        let data = try ConfiguredReportExport.data(report: report(options), options: options, currency: "CNY", calendar: calendar,
            statuses: statuses, statusTotals: { _ in ["custom0": 1800] })
        let text = String(decoding: data, as: UTF8.self)
        #expect(data.starts(with: [0x50, 0x4b, 0x03, 0x04]))
        #expect(text.contains("A1:AG3") && text.contains("SUM(AG2:AG3)"))
        #expect(text.components(separatedBy: "horizontal=\"center\" vertical=\"center\"").count - 1 == 9)
        #expect(!text.contains("currency</t>") && !text.contains("<f>SUM(A2:"))
        #expect(text.contains("状态0") && text.contains("状态29"))
        #expect(ReportExcelExport.columnName(25) == "Z" && ReportExcelExport.columnName(26) == "AA")
    }
    @Test func appearanceOptionsChangeCellColorsFontAndSpacingWithoutChangingNumbers() {
        let rows: [[ReportExcelExport.Cell]] = [[.text("时间差额"), .text("金额差额")], [.number(0.125, 6), .number(-100, 5)]]
        let colored = String(decoding: ReportExcelExport.workbook(rows: rows, title: "报表", range: ""), as: UTF8.self)
        let plain = String(decoding: ReportExcelExport.workbook(rows: rows, title: "报表", range: "", style: ReportExportStyle(balanceColors: false, fontSize: 14, rowSpacing: 14)), as: UTF8.self)
        #expect(colored.contains("r=\"A2\" s=\"6\"") && colored.contains("r=\"B2\" s=\"5\""))
        #expect(plain.contains("r=\"A2\" s=\"8\"") && plain.contains("r=\"B2\" s=\"3\""))
        #expect(plain.contains("<sz val=\"14\"/>") && plain.contains("r=\"2\" ht=\"31\""))
        #expect(plain.contains("<v>-100.0</v>") && plain.contains("<v>0.125</v>") && !plain.contains("[Red]"))
    }

    @Test func columnWidthsFitLongHeadersAndKeepShortValuesCompact() {
        let rows: [[ReportExcelExport.Cell]] = [
            [.text("Date"), .text("Currency"), .text("Expected working time"), .text(String(repeating: "长标题", count: 25))],
            [.text("2026-12-11"), .text("CNY"), .number(0.5, 2), .number(10, 3)]
        ]
        let widths = ReportExcelExport.columnWidths(rows: rows, locale: Locale(identifier: "en_US"))
        #expect(widths[1] < widths[0] && widths[0] < widths[2])
        #expect(widths[1] < 90 && widths[0] < 120 && widths[2] > 120)
        #expect(widths[3] == 320 && ReportExcelExport.headerHeight(rows: rows, widths: widths) > 26)
        let data = ReportExcelExport.workbook(rows: rows, title: "报表", range: "2026-12-11")
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.components(separatedBy: "<col min=").count - 1 == 4)
    }

    @Test func previewAndWorkbookShareTheSameCellsWhileFieldAndStatusSelectionsChange() throws {
        var options = ReportExportOptions(start: date(2025, 12, 31), end: date(2026, 1, 1))
        options.fields = [.workedHours]
        let value = try report(options)
        let first = try ConfiguredReportExport.cells(report: value, options: options, currency: "CNY", calendar: calendar)
        #expect(first.first?.count == 2 && first.count == 4)
        #expect(ReportExcelExport.display(first[1][1], locale: Locale(identifier: "en_US")) == "01:00:00")
        options.fields.insert(.timeValue); options.includeWorkStatus = true; options.grouping = .year
        let statuses = [WorkStatusDefinition(id: "busy", name: "状态", colorHex: "#5599BB")]
        let cells = try ConfiguredReportExport.cells(report: value, options: options, currency: "CNY", calendar: calendar, statuses: statuses)
        #expect(cells.first?.count == 4 && cells.count == 4)
        let expected = ReportExcelExport.workbook(rows: cells, title: L10n.text("export.report_title"), range: "2025-12-31 – 2026-01-01")
        #expect(try ConfiguredReportExport.data(report: value, options: options, currency: "CNY", calendar: calendar, statuses: statuses) == expected)
        options.fields.removeAll(); options.includeWorkStatus = false
        #expect(throws: (any Error).self) { try ConfiguredReportExport.cells(report: value, options: options, currency: "CNY", calendar: calendar) }
    }

}

@MainActor struct PayrollStructureExportTests {
    @Test func structureKeepsRatesAndTaxBandsButNeverExportsPersonalValuesOrLedger() throws {
        let store = PayrollTemplateStore(defaults: UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        var template = try #require(PayrollTemplateCatalog.templates.first { $0.region == .china })
        template.id = UUID().uuidString
        template.program.parameters = [PayrollRuleParameter(id: "allowance", name: "个人补贴", value: 12345), PayrollRuleParameter(id: "rate", name: "缴费比例", value: Decimal(string: "0.08")!, isRuleConstant: true)]
        template.program.rules = [PayrollAtomicRule(id: "benefit", name: "补贴", expression: "allowance * rate", role: .income)]
        template.overtime.basis = .daily; template.overtime.dailyAmount = 2468
        var library = PayrollTemplateLibrary(); library.templates = [template]
        library.ledger = [PayrollLedgerEntry(date: "2026-01-01", tag: "private", amount: 98765, currency: "CNY")]
        try store.save(library)
        let saved = try #require(store.library.templates.first)
        #expect(saved.program.parameters[0].requiresInput && saved.program.parameters[0].value == 0)
        #expect(store.library.personalInputValues[saved.id]?["allowance"] == 12345)
        let data = try store.export(saved), text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("12345") && !text.contains("2468") && !text.contains("98765") && !text.contains("personalInputValues"))
        let decoded = try store.read(data)
        #expect(decoded.schemaVersion == "1.0" && decoded.template.policy.taxes.first?.bands.count == 7)
        #expect(decoded.template.program.parameters[1].value == Decimal(string: "0.08"))
        #expect(throws: (any Error).self) { try decoded.template.program.evaluate(inputs: [:]) }
        let result = try saved.program.evaluate(inputs: ["allowance": store.library.personalInputValues[saved.id]!["allowance"]!])
        #expect(result.first?.1 == Decimal(string: "987.6"))
        let reloaded = PayrollTemplateStore(defaults: UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)))
        try reloaded.importing(decoded, replace: false)
        #expect(reloaded.library.personalInputValues.isEmpty || reloaded.library.personalInputValues.values.allSatisfy(\.isEmpty))
    }
    @Test func taxableAndExemptIncomeDeductionsAndCreditsHaveDifferentEffects() throws {
        let program = PayrollRuleProgram(parameters: [
            PayrollRuleParameter(id: "taxableExtra", name: "应税津贴", value: 1000),
            PayrollRuleParameter(id: "exemptExtra", name: "免税津贴", value: 200),
            PayrollRuleParameter(id: "deduction", name: "税前扣除", value: 300),
            PayrollRuleParameter(id: "credit", name: "税额抵免", value: 20),
            PayrollRuleParameter(id: "rate", name: "示例税率", value: Decimal(string: "0.10")!, isRuleConstant: true)
        ], rules: [
            PayrollAtomicRule(id: "taxableBase", name: "税基", expression: "max(0, basicSalary + taxableExtra - deduction)", role: .value),
            PayrollAtomicRule(id: "finalTax", name: "税额", expression: "max(0, tax(taxableBase, 0, rate) - credit)", role: .tax),
            PayrollAtomicRule(id: "gross", name: "收入", expression: "basicSalary + taxableExtra + exemptExtra", role: .grossTotal),
            PayrollAtomicRule(id: "cash", name: "到手", expression: "gross - finalTax", role: .cashTotal)
        ])
        let result = try program.evaluate(inputs: ["basicSalary": 10000])
        let amounts = Dictionary(uniqueKeysWithValues: result.map { ($0.0.id, $0.1) })
        #expect(amounts["taxableBase"] == 10700 && amounts["finalTax"] == 1050)
        #expect(amounts["gross"] == 11200 && amounts["cash"] == 10150)
        let exhausted = try program.evaluate(inputs: ["basicSalary": 10000, "credit": 2000])
        #expect(exhausted.first { $0.0.id == "finalTax" }?.1 == 0)
    }

    @Test func oldParameterValuesMigrateWithoutChangingTheirCalculationAndMissingFieldsStillDecode() throws {
        let old = Data("{\"id\":\"legacy\",\"value\":2500}".utf8)
        let parameter = try JSONDecoder().decode(PayrollRuleParameter.self, from: old)
        #expect(parameter.name == "legacy" && parameter.value == 2500 && !parameter.requiresInput)
        let missing = try JSONDecoder().decode(PayrollRuleParameter.self, from: Data("{\"id\":\"old\"}".utf8))
        #expect(missing.value == 0 && !missing.requiresInput)
        var template = try #require(PayrollTemplateCatalog.templates.first)
        template.id = UUID().uuidString; template.program.parameters = [parameter]
        template.program.rules = [PayrollAtomicRule(id: "extra", name: "补贴", expression: "legacy", role: .income)]
        var library = PayrollTemplateLibrary(); library.templates = [template]
        let restored = try JSONDecoder().decode(PayrollTemplateLibrary.self, from: JSONEncoder().encode(library))
        #expect(restored.personalInputValues[template.id]?["legacy"] == 2500)
        #expect(try restored.templates[0].program.evaluate(inputs: restored.personalInputValues[template.id]!).first?.1 == 2500)
    }
}
