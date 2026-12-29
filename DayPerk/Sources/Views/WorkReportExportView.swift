import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct WorkReportExportView: View {
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var access: SalaryAccessController
    @ObservedObject private var privacy: PrivacySettings
    @State private var options: ReportExportOptions
    @State private var source: WorkReport?
    @State private var segments: [WorkStatusSegment] = []
    @State private var recordedDays: [WorkDayTotal] = []
    @State private var definitions: [WorkStatusDefinition] = []
    @State private var cells: [[ReportExcelExport.Cell]] = []
    @State private var section = 1
    @State private var zoom: CGFloat = 1
    @State private var zoomStart: CGFloat?
    @State private var widths: [CGFloat] = []
    @State private var headerHeight: CGFloat = 44
    @State private var error = ""
    @State private var optionsError = ""
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(model: DayPerkModel, interval: DateInterval) {
        self.model = model; access = model.access; privacy = model.privacy
        _options = State(initialValue: ReportExportOptions(start: interval.start, end: interval.end.addingTimeInterval(-1)))
    }
    private var allowed: Bool { access.settingsUnlocked && !access.isDataLocked && !privacy.isPrivacyModeEnabled && !privacy.isStatisticsShowcaseEnabled }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.text("export.options")).font(.title2.weight(.semibold))
                Spacer()
                Text(verbatim: "Excel · .xlsx").foregroundStyle(.secondary)
            }.padding(24)
            HStack(alignment: .top, spacing: 0) {
                configuration.frame(width: 340)
                Divider()
                preview.padding(24)
            }
            Divider()
            HStack {
                Spacer()
                Button(L10n.text("ui.cancel.2cd0f3be")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("export.action"), systemImage: "square.and.arrow.down", action: export)
                    .buttonStyle(BrewButtonStyle(prominent: true)).disabled(!allowed || cells.isEmpty)
            }.padding(24)
        }.frame(width: 1000, height: 720)
            .background(BrewBackground(appearance: model.appearance))
            .preferredColorScheme(model.appearance.palette.scheme).foregroundStyle(.primary)
            .buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())
            .background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: { dismiss() }, closesOnOtherWindows: true))
            .onAppear { updatePreview(reload: true) }
            .onChange(of: options) { old, new in updatePreview(reload: old.start != new.start || old.end != new.end) }
            .onChange(of: allowed) { _, value in if !value { cells = []; dismiss() } }
            .actionFeedback($error, isError: true).actionToastHost()
    }

    private var configuration: some View {
        VStack(spacing: 0) {
            BrewSegmentedControl(title: L10n.text("export.options"), selection: $section, options: [
                .init(value: 0, title: L10n.text("export.tab.range")),
                .init(value: 1, title: L10n.text("export.tab.fields")),
                .init(value: 2, title: L10n.text("export.tab.style"))
            ], showsLabel: false).padding(16)
            Form {
                if section == 0 {
                    BrewSection(L10n.text("export.range")) {
                        BrewDatePicker(title: L10n.text("export.start_date"), selection: $options.start, calendar: model.workCalendar)
                        BrewDatePicker(title: L10n.text("export.end_date"), selection: $options.end, calendar: model.workCalendar)
                        BrewMenuPicker(L10n.text("export.grouping"), selection: $options.grouping) {
                            ForEach(ReportExportGrouping.allCases) { Text($0.title).tag($0) }
                        }
                    }
                } else if section == 1 {
                    BrewSection(L10n.text("export.fields")) {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(ReportExportField.allCases) { field in
                                Toggle(field.title, isOn: Binding(get: { options.fields.contains(field) }, set: {
                                    if $0 { options.fields.insert(field) } else { options.fields.remove(field) }
                                })).toggleStyle(BrewToggleStyle(checkbox: true)).accessibilityIdentifier("export-field-" + field.rawValue)
                                    .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["export-field-" + field.rawValue: $0] }
                            }
                            Toggle(L10n.text("export.include_status"), isOn: $options.includeWorkStatus)
                                .toggleStyle(BrewToggleStyle(checkbox: true)).accessibilityIdentifier("export-include-status")
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    BrewSection(L10n.text("export.tab.style")) {
                        Toggle(L10n.text("export.style.colors"), isOn: $options.style.balanceColors).toggleStyle(BrewToggleStyle(checkbox: true))
                        BrewMenuPicker(L10n.text("export.style.font"), selection: $options.style.fontSize) {
                            ForEach([10, 11, 12, 14], id: \.self) { Text(String($0) + " pt").tag(CGFloat($0)) }
                        }
                        BrewMenuPicker(L10n.text("export.style.spacing"), selection: $options.style.rowSpacing) {
                            Text(L10n.text("export.style.compact")).tag(CGFloat(4))
                            Text(L10n.text("export.style.standard")).tag(CGFloat(8))
                            Text(L10n.text("export.style.roomy")).tag(CGFloat(14))
                        }
                    }
                }
            }.formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.text("export.preview")).font(.headline)
                InfoHelp(text: L10n.text("export.preview_gestures")).frame(width: 18, height: 18)
                Spacer()
                if let header = cells.first {
                    Text(L10n.format("export.preview_size", String(max(0, cells.count - 2)), String(header.count)))
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button { zoom = max(0.5, zoom - 0.1) } label: { Image(systemName: "minus.magnifyingglass") }
                        .help(L10n.text("export.zoom_out")).accessibilityLabel(L10n.text("export.zoom_out"))
                        .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["export-zoom-out": $0] }
                    Button { zoom = 1 } label: { Text(String(Int((zoom * 100).rounded())) + "%").monospacedDigit().frame(width: 42) }
                        .help(L10n.text("export.zoom_reset"))
                    Button { zoom = min(2, zoom + 0.1) } label: { Image(systemName: "plus.magnifyingglass") }
                        .help(L10n.text("export.zoom_in")).accessibilityLabel(L10n.text("export.zoom_in"))
                        .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["export-zoom-in": $0] }
                }.controlSize(.small)
            }
            if let header = cells.first {
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        Section {
                            ForEach(Array(cells.dropFirst().dropLast().prefix(100).enumerated()), id: \.offset) { index, row in
                                previewRow(row, number: index + 2)
                            }
                            if let total = cells.last { previewRow(total, number: cells.count) }
                        } header: {
                            HStack(spacing: 0) {
                                Text("#").frame(width: 28, height: headerHeight)
                                ForEach(Array(header.enumerated()), id: \.offset) { index, cell in
                                    VStack(spacing: 5) {
                                        Text(ReportExcelExport.columnName(index)).font(.caption2).foregroundStyle(.white.opacity(0.75))
                                        Text(ReportExcelExport.display(cell, locale: locale)).font(.system(size: options.style.fontSize, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                                    }.frame(width: max(1, columnWidth(index) - 16), height: headerHeight).padding(.horizontal, 8).multilineTextAlignment(.center)
                                }
                            }.foregroundStyle(.white).background(Color(red: 8.0 / 255, green: 123.0 / 255, blue: 145.0 / 255))
                            Divider()
                        }
                    }.frame(width: tableWidth, height: tableHeight, alignment: .topLeading)
                        .scaleEffect(zoom, anchor: .topLeading)
                        .frame(width: tableWidth * zoom, height: tableHeight * zoom, alignment: .topLeading)
                }.scrollIndicators(.visible).simultaneousGesture(MagnifyGesture().onChanged { value in
                    if zoomStart == nil { zoomStart = zoom }
                    zoom = min(2, max(0.5, (zoomStart ?? zoom) * value.magnification))
                }.onEnded { _ in zoomStart = nil }).defaultScrollAnchor(.topLeading).background(.white)
                    .accessibilityIdentifier("export-live-preview")
                    .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["export-live-preview": $0] }
                if cells.count > 102 { Text(L10n.text("export.preview_limit")).font(.caption).foregroundStyle(.secondary) }
            } else {
                Spacer()
                Text(optionsError.isEmpty ? L10n.text("export.invalid_options") : optionsError)
                    .font(.callout).foregroundStyle(appearance.palette.danger).frame(maxWidth: .infinity)
                Spacer()
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var tableWidth: CGFloat { widths.reduce(28, +) }
    private var tableHeight: CGFloat { headerHeight + 1 + CGFloat(min(100, max(0, cells.count - 2)) + 1) * (options.style.rowHeight + 1) }
    private func columnWidth(_ index: Int) -> CGFloat { widths.indices.contains(index) ? widths[index] : 80 }
    private func previewRow(_ row: [ReportExcelExport.Cell], number: Int) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(String(number)).font(.caption2).foregroundStyle(.gray).frame(width: 28, height: options.style.rowHeight)
                ForEach(Array(row.enumerated()), id: \.offset) { index, cell in
                    Text(ReportExcelExport.display(cell, locale: locale)).font(.system(size: options.style.fontSize).monospacedDigit())
                        .foregroundStyle(cellColor(cell))
                        .frame(width: columnWidth(index), height: options.style.rowHeight).multilineTextAlignment(.center).textSelection(.enabled)
                }
            }.background(.white)
            Divider()
        }
    }
    private func cellColor(_ cell: ReportExcelExport.Cell) -> Color {
        guard options.style.balanceColors else { return .black }
        switch cell {
        case .text: return .black
        case .number(_, let style), .formula(_, _, let style):
            return [4, 7].contains(style) ? Color(red: 22.0 / 255, green: 132.0 / 255, blue: 59.0 / 255) : [5, 6].contains(style) ? Color(red: 205.0 / 255, green: 48.0 / 255, blue: 48.0 / 255) : .black
        }
    }
    private func updatePreview(reload: Bool) {
        guard allowed else { cells = []; return }
        do {
            let interval = try options.interval(calendar: model.workCalendar)
            if reload || source == nil || source?.interval != interval {
                recordedDays = model.reportRecords
                source = WorkReport.make(days: recordedDays, interval: interval, calendar: model.workCalendar, asOf: model.businessDate,
                    expectedIncome: { model.expectedIncome(for: $0) }, expectedWorkSeconds: { model.expectedWorkSeconds(for: $0) }, leave: { model.leaveSummary(for: $0) })
                definitions = model.workStatus.data.definitions; segments = model.workStatus.recordedSegments()
            }
            guard let source else { return }
            cells = try ConfiguredReportExport.cells(report: source, options: options, currency: model.activeCurrencyCode, calendar: model.workCalendar,
                statuses: definitions + [.unassigned]) { interval in
                    let start = model.workCalendar.date(bySettingHour: model.dayStartMinute / 60, minute: model.dayStartMinute % 60, second: 0, of: interval.start) ?? interval.start
                    let end = model.workCalendar.date(bySettingHour: model.dayStartMinute / 60, minute: model.dayStartMinute % 60, second: 0, of: interval.end) ?? interval.end
                    let range = DateInterval(start: start, end: end)
                    let ledger = WorkAllocationLedger(segments: segments, definitions: definitions, interval: range, plan: model.businessPlan, calendar: model.workCalendar)
                    let totals = ledger.totals(days: recordedDays, at: Date())
                    return Dictionary(uniqueKeysWithValues: totals.map { ($0.id, $0.seconds) })
                }
            widths = ReportExcelExport.columnWidths(rows: cells, locale: locale, fontSize: options.style.fontSize)
            headerHeight = ReportExcelExport.headerHeight(rows: cells, widths: widths, locale: locale, fontSize: options.style.fontSize) + 18
            optionsError = ""
        } catch { cells = []; optionsError = L10n.message(error) }
    }
    private func export() {
        guard allowed, !cells.isEmpty, let source else { return }
        let start = WorkPlan.dayKey(source.interval.start, calendar: model.workCalendar)
        let end = WorkPlan.dayKey(source.interval.end.addingTimeInterval(-1), calendar: model.workCalendar)
        let data = ReportExcelExport.workbook(rows: cells, title: L10n.text("export.report_title"), range: start + " – " + end, style: options.style)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "xlsx") ?? .data]
        panel.nameFieldStringValue = "DayPerk-" + start + "_" + end + ".xlsx"
        guard let window = NSApp.keyWindow else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url, allowed else { return }
            do { try data.write(to: url, options: .atomic); dismiss(); ActionToastCenter.shared.show(L10n.text("action.exported")) }
            catch { self.error = L10n.message(error) }
        }
    }
}
