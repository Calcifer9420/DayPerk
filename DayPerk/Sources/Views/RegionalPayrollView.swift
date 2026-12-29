import SwiftUI

enum WorkTimeZoneOptions {
    static let system = "system"
    static func zone(_ identifier: String) -> TimeZone {
        identifier == system ? .autoupdatingCurrent : TimeZone(identifier: identifier) ?? .current
    }
    static func switchingRegion(from identifier: String, to city: String) -> String {
        identifier == system || isFixed(identifier) ? identifier : city
    }
    static func isValid(_ identifier: String) -> Bool { identifier == system || TimeZone(identifier: identifier) != nil }
    static func title(_ identifier: String) -> String {
        identifier == system ? L10n.text("time_zone.follow_system") + " · " + TimeZone.autoupdatingCurrent.identifier : identifier
    }
    static let explanationKey = "ui.regional_presets_use_the_local_time.951e9a21"
    static var explanation: String { L10n.text(explanationKey) }
    static let cities = Array(Set(PayrollCatalog.bundled.locations.map(\.timeZone) + ["Asia/Shanghai"])).sorted()

    static let offsets = (Array(stride(from: -12 * 3600, through: 14 * 3600, by: 3600)) +
        [-570, -210, -150, 210, 270, 330, 390, 570, 630, 345, 525, 765, 825].map { $0 * 60 }).sorted()
    static func label(_ seconds: Int) -> String {
        String(format: "UTC%@%02d:%02d", seconds < 0 ? "−" : "+", abs(seconds) / 3600, abs(seconds) % 3600 / 60)
    }
    static func isFixed(_ identifier: String) -> Bool { identifier == "UTC" || identifier.hasPrefix("GMT") }
    static func fixedIdentifier(_ seconds: Int) -> String? {
        guard offsets.contains(seconds) else { return nil }
        return TimeZone(secondsFromGMT: seconds)?.identifier
    }
}

struct WorkTimeZonePicker: View {
    enum Mode: Hashable { case system, city, manual }
    @Binding var identifier: String
    var preferredCity: String
    private var seconds: Int { WorkTimeZoneOptions.zone(identifier).secondsFromGMT() }
    private var currentMode: Mode {
        identifier == WorkTimeZoneOptions.system ? .system : WorkTimeZoneOptions.isFixed(identifier) ? .manual : .city
    }
    private var mode: Binding<Mode> {
        Binding(get: { currentMode }, set: { value in
            guard value != currentMode else { return }
            switch value {
            case .system: identifier = WorkTimeZoneOptions.system
            case .manual: identifier = WorkTimeZoneOptions.fixedIdentifier(seconds) ?? "GMT"
            case .city:
                let system = TimeZone.autoupdatingCurrent.identifier
                identifier = [preferredCity, system].first { WorkTimeZoneOptions.cities.contains($0) } ?? WorkTimeZoneOptions.cities.first ?? system
            }
        })
    }
    var body: some View {
        HStack(spacing: 8) {
            BrewMenuPicker(L10n.text("ui.time_zone_mode.7760fd87"), selection: mode) {
                Text(L10n.text("time_zone.follow_system")).tag(Mode.system)
                Text(L10n.text("ui.common_cities.fbb40c6b")).tag(Mode.city)
                Text(L10n.text("time_zone.manual")).tag(Mode.manual)
            }.labelsHidden().fixedSize()
            switch currentMode {
            case .system:
                Text(TimeZone.autoupdatingCurrent.identifier).foregroundStyle(.secondary).monospacedDigit()
            case .manual:
                BrewMenuPicker(L10n.text("time_zone.fixed_offset"), selection: Binding(get: { seconds }, set: { offset in
                    if let id = WorkTimeZoneOptions.fixedIdentifier(offset) { identifier = id }
                })) {
                    ForEach(WorkTimeZoneOptions.offsets, id: \.self) { Text(WorkTimeZoneOptions.label($0)).tag($0) }
                }.labelsHidden().monospacedDigit().fixedSize()
            case .city:
                BrewMenuPicker(L10n.text("ui.city_time_zone.66ff1401"), selection: $identifier) {
                    ForEach(Array(Set(WorkTimeZoneOptions.cities + [identifier])).sorted(), id: \.self) { Text($0).tag($0) }
                }.labelsHidden().fixedSize()
            }
        }
    }
}

extension RegionalPayrollPolicy {
    var previewSummary: String {
        [String(taxYear), currency, subdivision].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var previewHelp: String? {
        var lines = validThrough.isEmpty || validFrom <= validThrough ? [[validFrom, validThrough].filter { !$0.isEmpty }.joined(separator: " – ")] : []
        lines += assumptions.map { L10n.text($0) }
        if !unverified.isEmpty {
            lines.append(L10n.text("payroll.unverified_heading") + "\n" + unverified.joined(separator: "\n"))
        }
        let result = lines.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return result.isEmpty ? nil : result.map { "• " + $0 }.joined(separator: "\n\n")
    }

    func selectedStatus(for layer: TaxLayer, input: RegionalPayInput) -> String? {
        let id = layer.statusInput ?? "filingStatus"
        guard let spec = inputs.first(where: { $0.id == id && $0.kind == .choice }) else { return nil }
        return input.choices[id].flatMap { spec.options.contains($0) ? $0 : nil } ?? spec.defaultChoice
    }
}

extension TaxLayer {
    var bandsTitleKey: String { level == .national ? "ui.national_tax_bands.bf103afa" : "ui.regional_tax_bands.e354617b" }
    var usesBands: Bool { formula?.contains("bandTax") ?? true }

    subscript(bandsFor status: String?) -> [TaxBand] {
        get { status.flatMap { bandsByStatus?[$0] } ?? bands }
        set {
            if let status, bandsByStatus?[status] != nil { bandsByStatus?[status] = newValue }
            else { bands = newValue }
        }
    }

    subscript(allowanceFor status: String?) -> Double {
        get { status.flatMap { allowanceByStatus?[$0] } ?? allowance }
        set {
            if let status, allowanceByStatus?[status] != nil { allowanceByStatus?[status] = newValue }
            else { allowance = newValue }
        }
    }
}

extension ContributionRule {
    func displayRate(employee: Bool, currency: String) -> String {
        let locale = LocalizationManager.shared.currentLocale
        if let fixed = employee ? self.employeeFixed : self.employerFixed {
            return "\(fixed.formatted(.number.locale(locale))) \(currency)/\(L10n.text(self.period == .week ? "payroll.period.week" : self.period == .month ? "month" : "payroll.period.year"))"
        }
        if (employee ? self.employeeFormula ?? self.employeeRateFormula : self.employerFormula ?? self.employerRateFormula) != nil || self.amountTable != nil || self.ageTiers != nil {
            return L10n.text("payroll.rate_varies")
        }
        return ((employee ? self.employeeRate : self.employerRate) * 100).formatted(.number.locale(locale).precision(.fractionLength(0 ... 4))) + "%"
    }
}

struct RegionalPayrollView: View {
    @ObservedObject var model: DayPerkModel
    @State private var regionSurfaceID = UUID()
    @State private var incomeSurfaceID = UUID()
    @State private var sourceSurfaceID = UUID()
    @ObservedObject private var localization = LocalizationManager.shared
    @State private var region: PayrollRegion
    @State private var input: RegionalPayInput
    @State private var policy: RegionalPayrollPolicy
    @State private var china: DayPerkConfiguration
    @State private var timeZone: String
    private let onApply: () -> Void
    private let onRegionChange: (PayrollRegion) -> Void
    @State private var refreshingPolicy = false
    @State private var message = ""
    @State private var isError = false

    init(model: DayPerkModel, initialRegion: PayrollRegion? = nil, onRegionChange: @escaping (PayrollRegion) -> Void = { _ in }, onApply: @escaping () -> Void = {}) {
        self.model = model
        self.onApply = onApply
        self.onRegionChange = onRegionChange
        let selectedRegion = initialRegion ?? model.regional.region
        let selectedPolicy = selectedRegion == model.regional.region ? model.regional.selectedPolicy : PayrollCatalog.bundledPolicies(for: selectedRegion).first ?? .custom
        _china = State(initialValue: model.configuration)
        _region = State(initialValue: selectedRegion)
        _input = State(initialValue: model.regional.input)
        _policy = State(initialValue: selectedPolicy)
        _timeZone = State(initialValue: selectedRegion == model.regional.region ? model.regional.timeZoneID : WorkTimeZoneOptions.switchingRegion(from: model.regional.timeZoneID, to: selectedPolicy.timeZone))
    }
    private func text(_ key: String) -> Text { Text(L10n.text(key)) }
    private var canShowAmounts: Bool { model.access.settingsUnlocked && !model.privacy.isPrivacyModeEnabled }
    private var estimate: RegionalPayEstimate? { try? InternationalPayrollCalculator().estimate(input: input, policy: policy) }
    private var availableRegions: [PayrollRegion] {
        PayrollCatalog.selectableRegions(including: region)
    }
    private var choices: [RegionalPayrollPolicy] {
        let presets = PayrollCatalog.bundledPolicies(for: region)
        if policy.country == region, region != .custom, !presets.contains(where: { $0.id == policy.id }) {
            return [policy] + presets
        }
        return presets
    }
    private var employmentKinds: [PayrollEmploymentKind] { PayrollEmploymentKind.allCases.filter { kind in choices.contains { $0.effectiveEmploymentKind == kind } } }
    private var kindChoices: [RegionalPayrollPolicy] { choices.filter { $0.effectiveEmploymentKind == policy.effectiveEmploymentKind } }
    private var subdivisions: [(code: String, name: String)] {
        var seen = Set<String>(), result: [(code: String, name: String)] = []
        for item in kindChoices where seen.insert(item.subdivision).inserted {
            result.append((item.subdivision, L10n.text(item.subdivisionName.isEmpty ? item.subdivision : item.subdivisionName)))
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var cityChoices: [RegionalPayrollPolicy] {
        kindChoices.filter { $0.subdivision == policy.subdivision }.sorted { L10n.text($0.city).localizedStandardCompare(L10n.text($1.city)) == .orderedAscending }
    }
    private func refreshPolicy() {
        let current = policy
        let day = WorkPlan.dayKey(Date(), calendar: model.workCalendar)
        refreshingPolicy = true
        Task { @MainActor in
            defer { refreshingPolicy = false }
            do {
                let updated = try await ReferenceData.refreshed(current, day: day)
                guard policy == current, region == current.country, model.access.settingsUnlocked, !model.privacy.isPrivacyModeEnabled else { return }
                policy = updated
                input = input.adapted(to: updated)
                message = L10n.text("action.refreshed")
                isError = false
            } catch { message = L10n.message(error); isError = true }
        }
    }

    private func select(_ selected: RegionalPayrollPolicy) {
        policy = selected
        timeZone = WorkTimeZoneOptions.switchingRegion(from: timeZone, to: selected.timeZone)
        input = input.adapted(to: selected)
    }
    private func selectEmploymentKind(_ kind: PayrollEmploymentKind) {
        let candidates = choices.filter { $0.effectiveEmploymentKind == kind }
        guard let selected = candidates.first(where: { $0.city == policy.city }) ?? candidates.first else { return }
        select(selected)
        if kind == .domesticWorker { input.frequency = .monthly }
    }
    private func selectSubdivision(_ code: String) {
        let candidates = kindChoices.filter { $0.subdivision == code }
        if let selected = candidates.first(where: { $0.jurisdictionIDs.count == candidates.map(\.jurisdictionIDs.count).min() }) ?? candidates.first { select(selected) }
    }
    private func money(_ value: Double) -> String {
        guard canShowAmounts else { return "•••" }
        return value.formatted(.currency(code: policy.currency).locale(localization.currentLocale).precision(.fractionLength(model.currency.displayDecimalPlaces)))
    }
    private var outdated: Bool { policy.isOutdated(on: WorkPlan.dayKey(Date(), calendar: model.workCalendar)) }
    var body: some View {
        Form {
            BrewSection {
                Group {
                HStack {
                    text("ui.payroll_region.6e425cd7")
                    Spacer()
                    BrewMenuPicker("", selection: $region) { ForEach(availableRegions) { text($0.name).tag($0) } }
                        .labelsHidden().accessibilityLabel(L10n.text("ui.payroll_region.6e425cd7")).fixedSize()
                }
                if region != .china {
                    if region != .custom && !choices.isEmpty { locationPickers }
                }
                HStack {
                    text(L10n.text("ui.work_time_zone.150fd218"))
                    InfoHelp(text: WorkTimeZoneOptions.explanation).frame(width: 18, height: 18)
                    Spacer()
                    WorkTimeZonePicker(identifier: $timeZone, preferredCity: region == .china ? "Asia/Shanghai" : policy.timeZone)
                }
                if region != .china {
                    if outdated {
                        Text(L10n.format("ui.policy_outdated_notice", policy.validThrough)).font(.caption).foregroundStyle(.secondary)
                    }
                    DisclosureGroup { contributionPreview } label: {
                        HStack {
                            BrewSectionHeading(title: L10n.text("ui.policy_details.00e33950"), help: policy.previewHelp)
                            Spacer()
                            Text(verbatim: policy.previewSummary).foregroundStyle(.secondary)
                        }
                    }
                }
                }.modifier(BrewSectionContentSurface(id: regionSurfaceID))
            } header: { text("payroll.section.region") }
            if region == .china {
                chinaRules
            }
            if region != .china {
                if canShowAmounts {
                    BrewSection {
                        Group {
                            BrewMenuPicker(selection: $input.frequency) { ForEach(PayFrequency.allCases) { text($0.rawValue).tag($0) } } label: { text(L10n.text("ui.pay_frequency.69918bf2")) }
                            ForEach(policy.inputs.filter { $0.kind == .choice }) { spec in personalInput(spec) }
                            ForEach(policy.inputs.filter { $0.kind == .toggle }) { spec in personalInput(spec) }
                            number(policy.effectiveEmploymentKind == .selfEmployed ? L10n.text("ui.business_profit_per_period_before_p.3a8b8f24") : L10n.text("ui.gross_pay_per_period.8050bbe1"), value: $input.amount, unit: policy.currency)
                            number(L10n.text("ui.annual_bonus.59651e78"), value: $input.annualBonus, unit: policy.currency)
                            if input.frequency == .hourly { number(L10n.text("ui.hours_per_week.6321dbb4"), value: $input.hoursPerWeek, unit: "h") }
                            ForEach(policy.inputs.filter { $0.kind != .choice && $0.kind != .toggle }) { spec in personalInput(spec) }
                        }.modifier(BrewSectionContentSurface(id: incomeSurfaceID))
                    } header: {
                        BrewSectionHeading(title: L10n.text("payroll.section.income"), help: L10n.text("payroll.personal_inputs_help"))
                    }
                    withdrawableBenefitSection
                    BrewSection {
                        if let result = estimate { estimateRows(result) }
                        else { Text(estimateError).font(.callout).foregroundStyle(model.appearance.palette.danger) }
                    } header: {
                        BrewSectionHeading(title: L10n.text("payroll.section.estimate"),
                            help: L10n.text("ui.all_figures_are_annualized_estimate.8c5bf1b8"))
                    }
                } else if model.privacy.isPrivacyModeEnabled {
                    BrewSection { text("ui.sensitive_information_is_hidden_sho.c47db71b").foregroundStyle(.secondary) }
                } else {
                    BrewSection { SalaryUnlockView(access: model.access, settings: true).frame(height: 200).modifier(BrewSectionContentSurface()) }
                }
                BrewSection {
                    DisclosureGroup {
                        policyEditor
                    } label: {
                        BrewSectionHeading(title: L10n.text("ui.edit_policy.18f41a84"),
                            help: region == .custom ? nil : L10n.text("ui.the_country_module_applies_local_re.47683ccb"))
                    }
                        .modifier(BrewSectionContentSurface())
                }
                if !policy.sources.isEmpty {
                    BrewSection {
                        if ReferenceData.supports(policy) {
                            Button(L10n.text("payroll.refresh")) { refreshPolicy() }
                                .disabled(refreshingPolicy || !model.access.settingsUnlocked || model.privacy.isPrivacyModeEnabled)
                        }
                        ForEach(policy.sources) { source in
                            if let url = URL(string: source.url), url.scheme == "https" { Link(L10n.text(source.title), destination: url) }
                        }.modifier(BrewSectionContentSurface(id: sourceSurfaceID))
                    } header: { text(L10n.text("ui.official_sources.0d08e0a9")) }
                }
            }
        }.formStyle(.grouped).modifier(BrewFormSurface()).disclosureGroupStyle(BrewDisclosureGroupStyle()).buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle())
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    Divider()
                    HStack {
                        Spacer()
                        Button { apply() } label: { text(L10n.text("ui.apply_configuration.3f9fa188")) }
                            .buttonStyle(BrewButtonStyle(prominent: true))
                            .disabled(!model.access.settingsUnlocked || model.privacy.isPrivacyModeEnabled)
                    }.padding(14)
                }.background(model.appearance.palette.surface.opacity(0.18))
            }
            .actionFeedback($message, isError: isError)
            .onChange(of: region) { _, value in
                if value != .custom || policy.country != .custom {
                    select(PayrollCatalog.bundledPolicies(for: value).first ?? .custom)
                }
                if value == .china { timeZone = WorkTimeZoneOptions.switchingRegion(from: timeZone, to: "Asia/Shanghai") }
                onRegionChange(value)
            }
    }

    @ViewBuilder private var locationPickers: some View {
        if employmentKinds.count > 1 {
            HStack {
                text(L10n.text("ui.employment_arrangement.bf548d26"))
                InfoHelp(text: L10n.text("ui.choose_the_legal_income_arrangement.47a8755d")).frame(width: 18, height: 18)
                Spacer()
                BrewMenuPicker(selection: Binding(get: { policy.effectiveEmploymentKind }, set: selectEmploymentKind)) { ForEach(employmentKinds) { text($0 == .employee ? "payroll.employee_status" : $0.rawValue).tag($0) } } label: { text(L10n.text("ui.employment_arrangement.bf548d26")) }
                    .labelsHidden().accessibilityLabel(L10n.text("ui.employment_arrangement.bf548d26")).fixedSize()
            }
        }
        if subdivisions.count > 1 {
            BrewMenuPicker(selection: Binding(get: { policy.subdivision }, set: selectSubdivision)) {
                ForEach(subdivisions, id: \.code) { Text($0.name).tag($0.code) }
            } label: { text("payroll.subdivision") }
        }
        BrewMenuPicker(selection: Binding(get: { policy.id }, set: { id in
            if let selected = cityChoices.first(where: { $0.id == id }) { select(selected) }
        })) { ForEach(cityChoices) { text($0.city).tag($0.id) } } label: { text(L10n.text("ui.city_jurisdiction.3c3b13f6")) }
    }

    @ViewBuilder private func personalInput(_ spec: PayrollPersonalInput) -> some View {
        switch spec.kind {
        case .choice:
            HStack {
                text(spec.label)
                if let help = spec.help { InfoHelp(text: help).frame(width: 18, height: 18) }
                Spacer()
                BrewMenuPicker(selection: Binding(get: { input.choices[spec.id].flatMap { spec.options.contains($0) ? $0 : nil } ?? spec.defaultChoice ?? spec.options[0] },
                                                  set: { input.choices[spec.id] = $0 })) {
                    ForEach(spec.options, id: \.self) { Text(spec.optionLabel($0)).tag($0) }
                } label: { text(spec.label) }.labelsHidden().accessibilityLabel(spec.label).fixedSize()
            }
        case .toggle:
            HStack {
                BrewSectionHeading(title: spec.label, help: spec.help)
                Spacer()
                Toggle(spec.label, isOn: Binding(get: { (input.values[spec.id] ?? spec.defaultValue ?? 0) != 0 }, set: { input.values[spec.id] = $0 ? 1 : 0 }))
                    .labelsHidden().toggleStyle(BrewToggleStyle(showsLabel: false)).accessibilityLabel(spec.label)
            }
        case .count:
            let value = Binding(get: { Int(input.values[spec.id] ?? spec.defaultValue ?? 0) }, set: { input.values[spec.id] = Double($0) })
            HStack {
                BrewSectionHeading(title: spec.label, help: spec.help)
                Spacer()
                Text(value.wrappedValue.formatted(.number.locale(localization.currentLocale).grouping(spec.id == "taxCode" ? .never : .automatic))).monospacedDigit()
                Stepper(spec.label, value: value, in: Int(spec.minimum ?? 0) ... Int(spec.maximum ?? 99_999))
                    .labelsHidden().accessibilityLabel(spec.label)
            }
        case .percent:
            percent(spec.label, value: Binding(get: { input.values[spec.id] ?? spec.defaultValue ?? 0 }, set: { input.values[spec.id] = $0 }), help: spec.help)
        case .amount, .monthlyAmount:
            number(spec.label, value: Binding(get: { input.values[spec.id] ?? spec.defaultValue ?? 0 }, set: { input.values[spec.id] = $0 }),
                   unit: spec.kind == .monthlyAmount ? policy.currency + "/" + L10n.text("month") : policy.currency, help: spec.help)
        }
    }

    private func amountRow(_ label: String, _ value: Double, emphasized: Bool = false) -> some View {
        LabeledContent { Text(money(value)).foregroundStyle(.primary).monospacedDigit().fontWeight(emphasized ? .semibold : .regular) } label: { Text(label) }
    }

    private func estimateRows(_ result: RegionalPayEstimate) -> some View {
        VStack(spacing: 14) {
            amountRow(L10n.text("ui.annual_gross_pay.c8ba8c11"), result.annualGross)
            ForEach(result.deductions.filter { $0.employee > 0 }) { amountRow(L10n.text($0.name), $0.employee) }
            ForEach(result.contributions.filter { $0.employee > 0 }) { amountRow(L10n.text($0.name), $0.employee) }
            ForEach(result.taxes.filter { $0.withheld && $0.amount > 0 }) { amountRow(L10n.text($0.name), $0.amount) }
            amountRow(L10n.text("ui.employer_contributions.402dc5da"), result.employerContributions)
            if result.setAsideTax > 0 {
                amountRow(L10n.text("payroll.paycheck_net"), result.paycheckNet)
                ForEach(result.taxes.filter { !$0.withheld && $0.amount > 0 }) { amountRow(L10n.text($0.name) + " · " + L10n.text("payroll.tax_set_aside"), $0.amount) }
            }
            amountRow(L10n.text("ui.estimated_annual_net.10ffab13"), result.cashNet)
            amountRow(L10n.text("ui.estimated_monthly_net.5949c66d"), result.cashNet / 12, emphasized: true)
        }.padding(12).background(BrewDashboardSurface(appearance: model.appearance))
    }
    private var chinaRules: some View {
        Group {
            BrewSection(L10n.text("ui.city_contribution_presets.24e8ec2f")) {
                BrewMenuPicker(L10n.text("ui.city.317f75c9"), selection: Binding(get: { china.payroll.policy.cityTemplateID ?? "beijing" }, set: { id in
                    if let template = CityPayrollTemplates.all.first(where: { $0.id == id }) { china = template.applying(to: china) }
                })) {
                    ForEach(CityPayrollTemplates.all.sorted { ($0.province?.code ?? "", $0.id) < ($1.province?.code ?? "", $1.id) }) { Text(L10n.text($0.name)).tag($0.id) }
                }
                if let template = CityPayrollTemplates.all.first(where: { $0.id == (china.payroll.policy.cityTemplateID ?? "beijing") }) {
                    ChinaContributionPreview(template: template)
                }
            }
            if canShowAmounts {
                BrewSection(L10n.text("ui.gross_pay_per_period.8050bbe1")) {
                    number(L10n.text("payroll.china_monthly"), value: $china.baseSalary)
                    number(L10n.text("ui.monthly_additional_deductions.d50efaaa"), value: $china.payroll.monthlySpecialAdditionalDeduction)
                    number(L10n.text("ui.social_insurance_contribution_base.b537e541"), value: $china.payroll.contributionBase)
                    number(L10n.text("ui.housing_fund_contribution_base.662ad43b"), value: $china.payroll.housingFundBase)
                }
            }
            BrewSection(L10n.text("ui.cumulative_tax_withholding.74218954"), help: L10n.text("payroll.china_tax_summary")) {
                Grid(horizontalSpacing: 24, verticalSpacing: 8) {
                    GridRow { Text(L10n.text("payroll.china_taxable")); Text(L10n.text("payroll.tax_rate")) }.font(.caption).foregroundStyle(.secondary)
                    ForEach(Array(zip([0, 36_000, 144_000, 300_000, 420_000, 660_000, 960_000], [3, 10, 20, 25, 30, 35, 45])), id: \.0) { lower, rate in
                        GridRow { Text("≥ " + lower.formatted(.number.locale(localization.currentLocale))); Text((Double(rate) / 100).formatted(.percent.locale(localization.currentLocale))) }
                    }
                }.frame(maxWidth: .infinity).monospacedDigit()
            }
            if let template = CityPayrollTemplates.all.first(where: { $0.id == (china.payroll.policy.cityTemplateID ?? "beijing") }) {
                BrewSection(L10n.text("ui.official_sources.0d08e0a9")) {
                    ForEach(template.sources) { source in
                        if let url = URL(string: source.url), url.scheme == "https" { Link(L10n.text(source.title), destination: url) }
                    }
                }
            }
        }
    }

    var withdrawableBenefitSection: some View {
        WithdrawableBenefitsSection(model: model, region: region, currency: policy.currency)
            .id(region.rawValue + policy.currency)
    }


    private var estimateError: String {
        do { _ = try InternationalPayrollCalculator().estimate(input: input, policy: policy); return "" }
        catch { return L10n.text(L10n.message(error)) }
    }
    private var contributionPreview: some View {
        Grid(horizontalSpacing: 24, verticalSpacing: 10) {
            GridRow { text(L10n.text("ui.contributions.7219a025")); text(L10n.text("ui.employee.14014e6a")); text(L10n.text("ui.employer.54a3b64c")) }.font(.caption).foregroundStyle(.secondary)
            if policy.effectiveEmploymentKind == .domesticWorker {
                GridRow {
                    HStack {
                        Text(L10n.text("payroll.cpf"))
                        InfoHelp(text: L10n.text("ui.migrant_domestic_workers_do_not_con.27481618")).frame(width: 18, height: 18)
                    }
                    Text("0%"); Text("0%")
                }
            }
            ForEach(policy.contributions) { rule in
                GridRow { text(rule.name); Text(rule.displayRate(employee: true, currency: policy.currency)); Text(rule.displayRate(employee: false, currency: policy.currency)) }
            }
            ForEach(policy.taxes) { layer in
                GridRow {
                    text(layer.name)
                    Text(L10n.text(layer.withheld ? "payroll.tax_withheld" : "payroll.tax_set_aside")).gridCellColumns(2)
                }
            }
        }.frame(maxWidth: .infinity).monospacedDigit().padding(.vertical, 8)
    }
    @ViewBuilder private var policyEditor: some View {
        if region == .custom {
            BrewMenuPicker(selection: $policy.currency) { ForEach(SupportedCurrency.allCases.filter { $0 != .system }) { Text($0.displayName).tag($0.rawValue) } } label: { text(L10n.text("ui.currency.6f11660c")) }
            TextField(L10n.text("ui.city_jurisdiction.3c3b13f6"), text: $policy.city)
        } else {
            Button { var copy = policy; copy.country = .custom; copy.id = "custom"; region = .custom; policy = copy } label: { text(L10n.text("ui.use_generic_calculation.c4c4898b")) }
        }
        ForEach($policy.taxes) { $layer in
            DisclosureGroup(L10n.text(layer.name)) {
                TextField(L10n.text("payroll.taxable_base_formula"), text: Binding(get: { layer.base ?? "gross" }, set: { layer.base = $0 }))
                    .textFieldStyle(BrewTextFieldStyle()).help(L10n.text("payroll.taxable_base_formula_help"))
                let status = policy.selectedStatus(for: layer, input: input)
                if layer.allowanceFormula == nil {
                    number(L10n.text(layer.level == .national ? "ui.tax_allowance.a0787cae" : "ui.regional_allowance.e87d7e71"),
                           value: Binding(get: { layer[allowanceFor: status] }, set: { layer[allowanceFor: status] = $0 }), unit: policy.currency)
                }
                if layer.usesBands {
                    bands(Binding(get: { layer[bandsFor: status] }, set: { layer[bandsFor: status] = $0 }),
                          title: L10n.text(layer.bandsTitleKey))
                        .id(status)
                }
            }
        }
        Button(L10n.text("payroll.add_tax_layer"), systemImage: "plus") {
            let id = (1...).lazy.map { "tax" + String($0) }.first { !policy.declaredNames.contains($0) }!
            policy.taxes.append(TaxLayer(id: id, name: L10n.text("ui.regional_income_tax.10b35ff3"), level: .state, bands: [TaxBand(lower: 0, rate: 0)]))
        }
        HStack {
            Text(L10n.text("ui.contributions.7219a025"))
            Spacer()
            Button(L10n.text("ui.add_contribution.3f6ea08f"), systemImage: "plus") {
                let id = (1...).lazy.map { "contribution" + String($0) }.first { !policy.declaredNames.contains($0) }!
                policy.contributions.append(ContributionRule(id: id, name: L10n.text("ui.contributions.7219a025"), employeeRate: 0, employerRate: 0))
            }.labelStyle(.iconOnly).help(L10n.text("ui.add_contribution.3f6ea08f"))
        }
        ForEach($policy.contributions) { $rule in
            DisclosureGroup(L10n.text(rule.name)) {
                fixedAmountToggle(employee: true, fixed: $rule.employeeFixed)
                fixedAmountToggle(employee: false, fixed: $rule.employerFixed)
                BrewMenuPicker(selection: $rule.period) {
                    ForEach(ContributionPeriod.allCases) { text("payroll.period." + $0.rawValue).tag($0) }
                } label: { text("payroll.contribution_period") }
                TextField(L10n.text("ui.contributions.7219a025"), text: $rule.name)
                contributionAmount(employee: true, fixed: $rule.employeeFixed, rate: $rule.employeeRate, period: rule.period)
                contributionAmount(employee: false, fixed: $rule.employerFixed, rate: $rule.employerRate, period: rule.period)
                number(L10n.text("payroll.period_floor"), value: Binding(get: { rule.floor ?? 0 }, set: { rule.floor = $0 > 0 ? $0 : nil }), unit: policy.currency)
                number(L10n.text("payroll.period_cap"), value: Binding(get: { rule.ceiling ?? 0 }, set: { rule.ceiling = $0 > 0 ? $0 : nil }), unit: policy.currency)
                ConfirmDeleteButton(message: L10n.text(rule.name)) { policy.contributions.removeAll { $0.id == rule.id } }
                    .labelStyle(.iconOnly).help(L10n.text("ui.remove.c3812fc4"))
            }
        }
        ForEach(policy.values.keys.sorted(), id: \.self) { key in
            number(key, value: Binding(get: { policy.values[key] ?? 0 }, set: { policy.values[key] = $0 }))
        }
    }
    private func fixedAmountToggle(employee: Bool, fixed: Binding<Double?>) -> some View {
        Toggle(L10n.text(employee ? "payroll.fixed_employee_amount" : "payroll.fixed_employer_amount"), isOn: Binding(
            get: { fixed.wrappedValue != nil }, set: { fixed.wrappedValue = $0 ? 0 : nil }))
            .toggleStyle(BrewToggleStyle(checkbox: true))
    }

    @ViewBuilder private func contributionAmount(employee: Bool, fixed: Binding<Double?>, rate: Binding<Double>, period: ContributionPeriod) -> some View {
        let title = L10n.text(employee ? "ui.employee.14014e6a" : "ui.employer.54a3b64c")
        if fixed.wrappedValue != nil {
            number(title, value: Binding(get: { fixed.wrappedValue ?? 0 }, set: { fixed.wrappedValue = $0 }),
                   unit: policy.currency + "/" + L10n.text("payroll.period." + period.rawValue))
        } else {
            percent(title, value: rate)
        }
    }
    private func bands(_ items: Binding<[TaxBand]>, title: String) -> some View {
        DisclosureGroup {
            ForEach(items.wrappedValue.indices, id: \.self) { index in
                let band = items.wrappedValue[index]
                HStack {
                    number(L10n.text("ui.lower_threshold.bb112f3f"), value: items[index].lower, unit: policy.currency)
                    percent(L10n.text("payroll.tax_rate"), value: items[index].rate)
                    ConfirmDeleteButton(message: L10n.text(title) + " · " + band.lower.formatted()) {
                        if let index = items.wrappedValue.firstIndex(of: band) { items.wrappedValue.remove(at: index) }
                    }
                        .labelStyle(.iconOnly).help(L10n.text("ui.remove.c3812fc4"))
                }
            }
        } label: {
            HStack {
                Text(L10n.text(title))
                Spacer()
                Button(L10n.text("ui.add_band.4375e3c6"), systemImage: "plus") {
                    items.wrappedValue.append(TaxBand(lower: (items.wrappedValue.last?.lower ?? 0) + 10_000, rate: 0))
                }.labelStyle(.iconOnly).help(L10n.text("ui.add_band.4375e3c6"))
            }
        }
    }
    private func percent(_ title: String, value: Binding<Double>, help: String? = nil) -> some View {
        number(title, value: Binding(get: { value.wrappedValue * 100 }, set: { value.wrappedValue = $0 / 100 }), unit: "%", help: help)
    }
    private func number(_ title: String, value: Binding<Double>, unit: String? = nil, help: String? = nil) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                TextField("0", value: value, format: .number.locale(localization.currentLocale).grouping(.never).precision(.fractionLength(0 ... (unit == "%" ? 4 : 2))))
                    .labelsHidden().accessibilityLabel(L10n.text(title))
                    .multilineTextAlignment(.trailing).textFieldStyle(BrewTextFieldStyle()).frame(width: ParameterUnit.inputWidth)
                if let unit {
                    ParameterUnit(text: unit, peers: [policy.currency, "%"] + (policy.inputs.contains { $0.kind == .monthlyAmount } ? [policy.currency + "/" + L10n.text("month")] : []))
                }
            }
        } label: {
            HStack {
                text(title)
                if let help { InfoHelp(text: help).frame(width: 18, height: 18) }
            }
        }
    }
    private func apply() {
        do {
            guard model.access.settingsUnlocked && !model.privacy.isPrivacyModeEnabled else { return }
            if region == .china { china.currency = .cny; try DayPerkModel.validate(china, requiresChinaPayroll: true) }
            try model.saveRegionalSettings(region: region, input: input, policy: policy, timeZoneID: timeZone)
            if region == .china {
                var updated = model.configuration
                updated.baseSalary = china.baseSalary; updated.payroll = china.payroll; updated.currency = .cny
                try model.saveConfiguration(updated)
            }
            onApply()
            message = L10n.text("ui.configuration_applied.e8381698"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }
}
