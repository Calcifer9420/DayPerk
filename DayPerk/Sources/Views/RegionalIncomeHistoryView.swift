import SwiftUI

struct RegionalIncomeRecord: Codable, Identifiable {
    static let storageKey = "dayperkInternationalIncomeRecords"
    var id = UUID()
    var region: PayrollRegion
    var currency: String
    var month: String
    var gross: Double
    var tax: Double
    var employeeContributions: Double
    var net: Double { max(0, gross - tax - employeeContributions) }
    func matches(region: PayrollRegion, currency: String, month: String) -> Bool {
        self.region == region && self.currency == currency && self.month == month
    }

    func validate() throws {
        guard SupportedCurrency(rawValue: currency) != nil, month.count == 7,
              ChinaHolidayCalendar.date(month + "-01") != nil,
              [gross, tax, employeeContributions].allSatisfy({ $0.isFinite && $0 >= 0 && $0 < 1e12 }),
              tax + employeeContributions <= gross else { throw DayPerkInputError(message: L10n.text("ui.invalid_reported_income_or_deductio.c0cc2d05")) }
    }
}

struct RegionalIncomeDraft {
    let original: RegionalIncomeRecord?
    var gross: String
    var tax: String
    var contributions: String

    init(record: RegionalIncomeRecord? = nil, locale: Locale = .current) {
        original = record
        let format = FloatingPointFormatStyle<Double>.number.locale(locale).grouping(.never).precision(.fractionLength(0...8))
        gross = record?.gross.formatted(format) ?? ""
        tax = record?.tax.formatted(format) ?? "0"
        contributions = record?.employeeContributions.formatted(format) ?? "0"
    }

    func save(region: PayrollRegion, currency: String, month: String, locale: Locale, in defaults: any UserDataPreferences) throws -> [RegionalIncomeRecord] {
        guard let gross = LocalizedNumberInput.value(gross, locale: locale),
              let tax = LocalizedNumberInput.value(tax, locale: locale),
              let contributions = LocalizedNumberInput.value(contributions, locale: locale) else {
            throw DayPerkInputError(message: L10n.text("ui.invalid_reported_income_or_deductio.c0cc2d05"))
        }
        let key = RegionalIncomeRecord.storageKey
        let rows = defaults.storedList(RegionalIncomeRecord.self, forKey: key)
        if rows == nil && defaults.object(forKey: key) != nil { throw CocoaError(.fileReadCorruptFile) }
        var updated = rows ?? []
        let index = updated.firstIndex { $0.matches(region: region, currency: currency, month: month) }
        let previous = index.map { updated[$0] }
        guard original?.matches(region: region, currency: currency, month: month) != false,
              original?.gross == previous?.gross, original?.tax == previous?.tax,
              original?.employeeContributions == previous?.employeeContributions else { throw CocoaError(.fileWriteFileExists) }
        let row = RegionalIncomeRecord(id: original?.id ?? UUID(), region: region, currency: currency, month: month,
            gross: gross, tax: tax, employeeContributions: contributions)
        try row.validate()
        if let index { updated[index] = row } else { updated.append(row) }
        try defaults.persist([key: try JSONEncoder().encode(updated)])
        return updated
    }
}

struct RegionalIncomeHistoryView: View {
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var language = LocalizationManager.shared
    @State private var records: [RegionalIncomeRecord] = []
    @State private var date = Date()
    @State private var draft = RegionalIncomeDraft()
    @State private var error = ""
    private var month: String { String(WorkPlan.dayKey(date, calendar: model.workCalendar).prefix(7)) }
    private var hidden: Bool { !model.access.settingsUnlocked || model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled }
    private var filtered: [RegionalIncomeRecord] { records.filter { $0.region == model.regional.region && $0.currency == model.activeCurrencyCode }.sorted { $0.month > $1.month } }

    var body: some View {
        ScrollViewReader { reader in
            Form {
                Section {
                    BrewDatePicker(title: L10n.text("ui.reporting_month.04bf8d83"), selection: $date, calendar: model.workCalendar, monthsOnly: true)
                    field("ui.actual_gross_pay.5f0e8273", text: $draft.gross)
                    field("ui.actual_tax_paid.16474e07", text: $draft.tax)
                    field("ui.employee_contributions.f40a4a7f", text: $draft.contributions)
                } header: {
                    HStack {
                        BrewSectionHeading(title: L10n.text(draft.original == nil ? "ui.add_past_income.79c5d643" : "history.edit"),
                            help: L10n.text("ui.keep_actual_payslip_amounts_separat.0ce24cd9"))
                        Spacer()
                        Button(L10n.text("ui.save_record.0ad417a9"), systemImage: "checkmark") { save() }
                            .buttonStyle(BrewButtonStyle(prominent: true))
                            .disabled(hidden || draft.gross.isEmpty || draft.tax.isEmpty || draft.contributions.isEmpty)
                    }
                }.id("incomeEditor")
                Section {
                    if filtered.isEmpty {
                        Text(L10n.text("history.empty")).foregroundStyle(.secondary).padding(.vertical, 20)
                    } else {
                        ScrollView(.horizontal) { incomeTable(reader) }
                            .frame(maxWidth: .infinity)
                    }
                } header: { Text([L10n.text("ui.reported_income_records.73fd79b8"), model.regional.region.name, model.activeCurrencyCode].joined(separator: " · ")) }
            }.formStyle(.grouped).modifier(BrewFormSurface())
        }
        .actionFeedback($error, isError: true)
        .onAppear {
            records = UserDataStore.shared.storedList(RegionalIncomeRecord.self, forKey: RegionalIncomeRecord.storageKey) ?? []
            loadMonth()
        }
        .onChange(of: month) { _, _ in loadMonth() }
        .onChange(of: model.regional.region) { _, _ in loadMonth() }
        .onChange(of: model.activeCurrencyCode) { _, _ in loadMonth() }
    }

    private func incomeTable(_ reader: ScrollViewProxy) -> some View {
        Grid(horizontalSpacing: 14, verticalSpacing: 12) {
            GridRow {
                Text(L10n.text("ui.reporting_month.04bf8d83"))
                Text(L10n.text("history.gross"))
                Text(L10n.text("history.tax"))
                Text(L10n.text("ui.employee_contributions.f40a4a7f"))
                Text(L10n.text("history.net"))
            }.font(.caption).foregroundStyle(.secondary)
            ForEach(filtered) { row in
                GridRow {
                    Text(row.month).fontWeight(row.month == month ? .semibold : .regular)
                    Text(money(row.gross))
                    Text(money(row.tax))
                    Text(money(row.employeeContributions))
                    Text(money(row.net))
                    Button(L10n.text("history.edit"), systemImage: "square.and.pencil") {
                        if let target = model.workCalendar.date(from: DateComponents(year: Int(row.month.prefix(4)), month: Int(row.month.suffix(2)), day: 1)) {
                            date = target
                            reader.scrollTo("incomeEditor", anchor: .top)
                        }
                    }.disabled(hidden).labelStyle(.iconOnly).buttonStyle(.plain).help(L10n.text("history.edit"))
                        .accessibilityLabel(L10n.text("history.edit") + " " + row.month)
                }.lineLimit(1).minimumScaleFactor(0.75)
            }
        }.fixedSize(horizontal: true, vertical: false).multilineTextAlignment(.center).monospacedDigit()
    }

    private func field(_ key: String, text: Binding<String>) -> some View {
        let title = L10n.text(key)
        return LabeledContent {
            if hidden { Text("•••").help(L10n.text("ui.sensitive_information_is_hidden_sho.c47db71b")) }
            else {
                HStack(spacing: 8) {
                    TextField("0", text: text).labelsHidden().accessibilityLabel(title)
                        .multilineTextAlignment(.trailing).monospacedDigit().textFieldStyle(BrewTextFieldStyle()).frame(width: ParameterUnit.inputWidth)
                    ParameterUnit(text: model.activeCurrencyCode)
                }
            }
        } label: { Text(title) }
    }

    private func money(_ value: Double) -> String {
        hidden ? "•••" : model.currency.formatAmount(value, currencyCode: model.activeCurrencyCode)
    }

    private func loadMonth() {
        error = ""
        draft = RegionalIncomeDraft(record: filtered.first { $0.month == month }, locale: language.currentLocale)
    }

    private func save() {
        guard !hidden else { return }
        do {
            records = try draft.save(region: model.regional.region, currency: model.activeCurrencyCode, month: month,
                                     locale: language.currentLocale, in: UserDataStore.shared)
            loadMonth()
            ActionToastCenter.shared.show(L10n.text("action.saved"))
        } catch { self.error = L10n.message(error) }
    }
}

extension RegionalIncomeRecord {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(region: try values.decode(PayrollRegion.self, forKey: .region), currency: try values.decode(String.self, forKey: .currency),
                  month: try values.decode(String.self, forKey: .month), gross: try values.decodeIfPresent(Double.self, forKey: .gross) ?? 0,
                  tax: try values.decodeIfPresent(Double.self, forKey: .tax) ?? 0,
                  employeeContributions: try values.decodeIfPresent(Double.self, forKey: .employeeContributions) ?? 0)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
    }
}
