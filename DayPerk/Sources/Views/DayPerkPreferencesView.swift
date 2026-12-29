import SwiftUI

enum PreferencePage: String, CaseIterable, Identifiable {
    case salary = "payroll.settings", work = "schedule.title", today = "correction.title", linking = "linking.title", workStatus = "workstatus.title", statistics = "收入与工时统计", goals = "goals.title", data = "backup.title", display = "settings.language_display_theme"
    var id: String {
        rawValue
    }

    var helpKey: String? {
        switch self {
        case .salary, .work, .linking: nil
        case .goals: "goals.help"
        case .workStatus: "workstatus.help"
        case .data: "backup.help"
        case .statistics: "ui.totals_use_daily_records_authentica.9faba690"
        case .today: "correction.records_help"
        case .display: "ui.theme_background_language_and_preci.32d32254"
        }
    }

    var hidesEditorDuringShowcase: Bool { self == .salary || self == .today }

    var containsSalaryData: Bool {
        self == .salary || self == .today || self == .statistics || self == .goals || self == .data
    }

    func blocksContent(dataLocked: Bool, salaryUnlocked: Bool) -> Bool {
        containsSalaryData && dataLocked
    }

    var icon: String {
        switch self { case .goals: return "target"; case .workStatus: return "tag"; case .data: return "externaldrive"; case .statistics: return "chart.bar"; case .today: return "clock.arrow.circlepath"; case .salary: return "banknote"; case .work: return "calendar"; case .linking: return "cup.and.saucer"; case .display: return "menubar.rectangle" }
    }
}

struct PreferenceSidebarLabel: View {
    var title: String
    var icon: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).frame(width: 16).accessibilityHidden(true)
            Text(title).lineLimit(2).minimumScaleFactor(0.9).allowsTightening(true).truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).padding(.vertical, 10)
            .help(title)
            .accessibilityElement(children: .combine).accessibilityLabel(title)
    }
}

enum SettingsCategory: String, CaseIterable, Identifiable {
    case appearance = "settings.category.appearance"
    case menuBar = "settings.category.menu_bar"
    case privacy = "settings.category.privacy"
    case shortcuts = "settings.category.shortcuts"
    var id: Self { self }
    var title: String { L10n.text(rawValue) }
}

enum CorrectionTab: String, CaseIterable, Identifiable {
    case workTime = "correction.work_time_tab", income = "correction.income_tab"
    var id: String { rawValue }

    func blocksContent(dataLocked: Bool, salaryUnlocked: Bool) -> Bool {
        dataLocked || (self == .income && !salaryUnlocked)
    }
}

struct ConfigurationDraft {
    var config: DayPerkConfiguration
    var values: [String: String]
    private(set) var numberLocale: Locale
    init(_ c: DayPerkConfiguration, locale: Locale = LocalizationManager.shared.currentLocale) {
        numberLocale = locale
        config = c
        let p = c.payroll.policy
        let pairs: [(String, Double)] = [
            ("salary", c.baseSalary), ("allowance", c.housingAllowance), ("days", Double(c.workdaysPerMonth)), ("breakHours", Double(c.dailyBreakMinutes) / 60),
            ("socialBase", c.payroll.contributionBase), ("fundBase", c.payroll.housingFundBase),
            ("fundRate", c.payroll.housingFundRate * 100), ("employerFundRate", p.employerHousingFundRate * 100),
            ("pension", p.pensionRate * 100), ("medical", p.medicalRate * 100), ("unemployment", p.unemploymentRate * 100),
            ("socialMin", p.socialBaseMinimum), ("socialMax", p.socialBaseMaximum),
            ("fundMin", p.housingBaseMinimum), ("fundMax", p.housingBaseMaximum),
            ("additional", c.payroll.monthlySpecialAdditionalDeduction), ("bonusBase", c.payroll.annualBonusBase),
            ("bonusMonths", c.payroll.annualBonusMonths), ("year", Double(c.payroll.taxYear)),
            ("month", Double(c.payroll.taxMonth)), ("startMonth", Double(c.payroll.employmentStartMonth)),
            ("startYear", Double(c.payroll.employmentStartYear ?? c.payroll.taxYear)),
            ("overtime", c.overtimeMultiplier),
            ("overtimePaidDays", c.overtimePayRule.fixedDays),
            ("overtimeStandardHours", c.overtimePayRule.standardDailyHours),
            ("overtimeDailyAmount", c.overtimePayRule.dailyAmount),
            ("medicalFixed", p.personalMedicalFixed ?? 0),
            ("fundSupplemental", (p.supplementaryFundRate ?? 0) * 100),
            ("employerFundSupplemental", (p.employerSupplementaryFundRate ?? 0) * 100),
        ]
        values = Dictionary(uniqueKeysWithValues: pairs.map { ($0.0, Self.numberText($0.1, key: $0.0, locale: locale)) })
        for (key, value) in [("medicalMin", p.medicalBaseMinimum), ("medicalMax", p.medicalBaseMaximum), ("unemploymentMin", p.unemploymentBaseMinimum), ("unemploymentMax", p.unemploymentBaseMaximum)] {
            values[key] = value.map { $0.formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0 ... 2))) } ?? ""
        }
        let employerDefaults = CityPayrollTemplates.all.first { $0.id == (p.cityTemplateID ?? "hangzhou") }?.values ?? [:]
        for (key, value) in [("employerPension", p.employerPensionRate), ("employerMedical", p.employerMedicalRate), ("employerUnemployment", p.employerUnemploymentRate), ("employerMaternity", p.employerMaternityRate), ("employerInjury", p.employerInjuryRate)] {
            values[key] = (value ?? employerDefaults[key].map { $0 / 100 }).map { ($0 * 100).formatted(.number.locale(locale).grouping(.never).precision(.fractionLength(0 ... 2))) } ?? ""
        }
    }

    mutating func updateLocale(_ locale: Locale) {
        for (key, text) in values {
            if let value = LocalizedNumberInput.value(text, locale: numberLocale) {
                values[key] = Self.numberText(value, key: key, locale: locale)
            }
        }
        numberLocale = locale
    }

    private static func numberText(_ value: Double, key: String, locale: Locale) -> String {
        let style = FloatingPointFormatStyle<Double>.number.locale(locale).grouping(.never)
        return value.formatted(["overtimePaidDays", "overtimeStandardHours", "overtimeDailyAmount"].contains(key)
            ? style.precision(.significantDigits(1 ... 17)) : style.precision(.fractionLength(0 ... 2)))
    }

    func number(_ key: String) throws -> Double {
        guard let value = LocalizedNumberInput.value(values[key] ?? "", locale: numberLocale) else {
            throw DayPerkInputError(message: L10n.text("ui.enter_a_complete_number_without_cur.9f19b108"))
        }
        return value
    }

    func integer(_ key: String) throws -> Int {
        let n = try number(key)
        guard n >= 0, n <= 10000, n.rounded() == n else { throw DayPerkInputError(message: L10n.text("ui.years_months_and_workday_counts_mus.f854efc6")) }
        return Int(n)
    }

    func optionalNumber(_ key: String) throws -> Double? {
        if (values[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return nil
        }
        return try number(key)
    }

    func parsedOvertimePayRule() throws -> OvertimePayRule {
        var rule = config.overtimePayRule
        switch rule.basis {
        case .fixedDays:
            rule.fixedDays = try number("overtimePaidDays")
            rule.standardDailyHours = try number("overtimeStandardHours")
        case .monthlyWorkdays:
            break
        case .daily:
            rule.dailyAmount = try number("overtimeDailyAmount")
            rule.standardDailyHours = try number("overtimeStandardHours")
        }
        try rule.validate()
        return rule
    }

    func validatedConfiguration() throws -> DayPerkConfiguration {
        var c = config
        c.baseSalary = try number("salary"); c.housingAllowance = try number("allowance")
        c.workdaysPerMonth = try integer("days"); c.overtimeMultiplier = try number("overtime")
        c.overtimePayRule = try parsedOvertimePayRule()
        c.payroll.contributionBase = try number("socialBase"); c.payroll.housingFundBase = try number("fundBase")
        c.payroll.housingFundRate = try number("fundRate") / 100
        c.payroll.monthlySpecialAdditionalDeduction = try number("additional")
        c.payroll.annualBonusBase = try number("bonusBase"); c.payroll.annualBonusMonths = try number("bonusMonths")
        if c.breakMode == .totalHours {
            let breakHours = try number("breakHours")
            guard breakHours >= 0, breakHours < 24 else { throw DayPerkInputError(message: L10n.text("ui.daily_reference_break_must_be_less.779b5bd7")) }
            c.dailyBreakMinutes = Int((breakHours * 60).rounded())
        }
        c.payroll.taxYear = try integer("year"); c.payroll.taxMonth = try integer("month")
        c.payroll.employmentStartMonth = try integer("startMonth")
        c.payroll.employmentStartYear = try integer("startYear")
        c.payroll.policy.pensionRate = try number("pension") / 100
        c.payroll.policy.medicalRate = try number("medical") / 100
        c.payroll.policy.unemploymentRate = try number("unemployment") / 100
        c.payroll.policy.employerHousingFundRate = try number("employerFundRate") / 100
        c.payroll.policy.socialBaseMinimum = try number("socialMin"); c.payroll.policy.socialBaseMaximum = try number("socialMax")
        c.payroll.policy.housingBaseMinimum = try number("fundMin"); c.payroll.policy.housingBaseMaximum = try number("fundMax")
        c.payroll.policy.personalMedicalFixed = try number("medicalFixed")
        c.payroll.policy.supplementaryFundRate = try number("fundSupplemental") / 100
        c.payroll.policy.employerSupplementaryFundRate = try number("employerFundSupplemental") / 100
        c.payroll.policy.medicalBaseMinimum = try optionalNumber("medicalMin")
        c.payroll.policy.medicalBaseMaximum = try optionalNumber("medicalMax")
        c.payroll.policy.unemploymentBaseMinimum = try optionalNumber("unemploymentMin")
        c.payroll.policy.unemploymentBaseMaximum = try optionalNumber("unemploymentMax")
        c.payroll.policy.employerPensionRate = try optionalNumber("employerPension").map { $0 / 100 }
        c.payroll.policy.employerMedicalRate = try optionalNumber("employerMedical").map { $0 / 100 }
        c.payroll.policy.employerUnemploymentRate = try optionalNumber("employerUnemployment").map { $0 / 100 }
        c.payroll.policy.employerMaternityRate = try optionalNumber("employerMaternity").map { $0 / 100 }
        c.payroll.policy.employerInjuryRate = try optionalNumber("employerInjury").map { $0 / 100 }
        return c
    }
}

struct DayPerkPreferencesView: View {
    @ObservedObject private var access: SalaryAccessController
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance = AppearanceSettings.shared
    @State private var remoteCity: CityPayrollTemplate?
    @State private var refreshingCity = false
    @State private var selectedTemplate = "hangzhou"
    @StateObject private var navigation: PreferencesNavigation
    private var page: PreferencePage {
        get { navigation.page }
        nonmutating set { navigation.page = newValue }
    }
    @StateObject private var pageCache = PreferencesPageCache()
    @State private var openedCategories: Set<SettingsCategory> = []
    @State private var artworkPrepared = false
    @State private var correctionTab: CorrectionTab = .workTime
    @State private var settingsCategory: SettingsCategory = .appearance
    @State private var showingPrivacyPolicy = false
    @State private var shortcutDraft: [GlobalShortcutBinding]
    @State private var savedShortcutBindings: [GlobalShortcutBinding]
    @State private var confirmingDisplayReset = false
    @State private var showingPayrollTemplates = false
    @State private var appliedTemplateRevision = 0
    @State private var payRegion: PayrollRegion
    @State private var payTimeZone: String
    @State private var draft: ConfigurationDraft
    @State private var message = ""
    @State private var isError = false
    @State private var editingRecord: PayrollIncomeRecord?
    @State private var leaveDraft = LeaveRequestDraft()
    @State private var overrideDate = Date()
    @State private var overrideKind = DayArrangement.automatic
    @State private var overrideMultiplier = ""
    @State private var confirmingLeaveReplacement = false
    private let initialReportPeriod: WorkReportPeriod

    init(model: DayPerkModel, initialPage: PreferencePage = .salary, initialCorrectionTab: CorrectionTab = .workTime,
         initialReportPeriod: WorkReportPeriod = .week, initialSettingsCategory: SettingsCategory = .appearance, navigation: PreferencesNavigation? = nil) {
        self.model = model
        self.initialReportPeriod = initialReportPeriod
        _access = ObservedObject(wrappedValue: model.access)
        _selectedTemplate = State(initialValue: model.payroll.policy.cityTemplateID ?? "hangzhou")
        _navigation = StateObject(wrappedValue: navigation ?? PreferencesNavigation(page: initialPage))
        _correctionTab = State(initialValue: initialCorrectionTab)
        _settingsCategory = State(initialValue: initialSettingsCategory)
        _shortcutDraft = State(initialValue: model.shortcuts.bindings)
        _savedShortcutBindings = State(initialValue: model.shortcuts.bindings)
        _payRegion = State(initialValue: model.regional.region)
        _payTimeZone = State(initialValue: model.regional.timeZoneID)
        _draft = State(initialValue: ConfigurationDraft(model.configuration))
    }

    var body: some View {
        ZStack {
            PreferencesPageLifetime(cache: pageCache).frame(width: 0, height: 0).accessibilityHidden(true)
            preferencesContent
        }
            .preferredColorScheme(appearance.palette.scheme).tint(appearance.palette.color).environment(\.locale, language.currentLocale).environment(\.timeZone, model.workCalendar.timeZone)
            .environment(\.rewardGoalProgressAccent, appearance.palette.color)
            .disclosureGroupStyle(BrewDisclosureGroupStyle())
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle()).modifier(RewardGoalsCelebrationOverlay(controller: model.goals, enabled: !access.isDataLocked && !model.privacy.isPrivacyModeEnabled)).modifier(BrewRewardGoalsTheme())
            .onChange(of: language.currentLanguage) { _, _ in
                if let multiplier = LocalizedNumberInput.value(overrideMultiplier, locale: draft.numberLocale) {
                    overrideMultiplier = multiplier.formatted(.number.locale(language.currentLocale).grouping(.never))
                }
                draft.updateLocale(language.currentLocale)
            }
            .onReceive(model.shortcuts.$bindings) { saved in
                if shortcutDraft == savedShortcutBindings { shortcutDraft = saved }
                savedShortcutBindings = saved
            }
            .scrollContentBackground(.hidden)
            .background {
                if page.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) {
                    appearance.palette.canvas
                    if !appearance.style.skin.isPlain {
                        BrewStyleBackdrop(style: appearance.style, palette: appearance.palette, panel: false, inkOpacity: 0.30, inkMountainScene: true)
                        if let veil = appearance.style.skin.windowArtworkVeil { appearance.palette.canvas.opacity(veil) }
                        BrewMaterialTexture(style: appearance.style, palette: appearance.palette, strength: 0.75)
                    }
                } else { BrewBackground(appearance: appearance, artwork: .countryRoadNight) }
            }
            .fontDesign(appearance.style.skin.fontDesign)
            .overlay(BrewPanelTrim(appearance: appearance))
            .clipShape(appearance.style.skin.usesParchment ? AnyShape(BrewParchmentOutline()) : AnyShape(Rectangle()))
            .onChange(of: appearance.style) { _, _ in HoverHelpButton.closeActive() }
            .actionFeedback($message, isError: isError).actionToastHost()
            .onChange(of: access.authenticationMessage) { _, text in ActionToastCenter.shared.show(text, isError: true) }
            .onChange(of: access.isDataLocked) { _, locked in
                ActionToastCenter.shared.dismiss()
                if locked {
                    editingRecord = nil; HoverHelpButton.closeActive()
                    if let window = NSApp.keyWindow { PreferencesWindowLayout.resetFocus(in: window) }
                }
            }
            .onDisappear { ActionToastCenter.shared.dismiss() }
            .sheet(isPresented: $confirmingDisplayReset) {
                displayResetConfirmation.background(GoalSheetOutsideDismissal())
            }
            .sheet(isPresented: $showingPrivacyPolicy) { PrivacyPolicyView().background(GoalSheetOutsideDismissal()) }
            .task(id: page == .display && settingsCategory == .appearance) {
                guard page == .display, settingsCategory == .appearance, !artworkPrepared else { return }
                await Task.detached(priority: .utility) { BrewStyleArtworkPreparation.prepareThumbnails() }.value
                guard !Task.isCancelled else { return }
                artworkPrepared = true
            }
    }

    private var displayResetConfirmation: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.text("display.reset_confirm")).font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(L10n.text("display.reset_help")).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }.modifier(BrewTextLegibility())
            HStack {
                Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) { confirmingDisplayReset = false }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(L10n.text("display.reset"), role: .destructive) {
                    confirmingDisplayReset = false
                    model.resetDisplaySettings { error in
                        if let error { message = L10n.message(error); isError = true }
                        else { draft.config.currency = model.currency.currentCurrency; message = L10n.text("display.reset_done"); isError = false }
                    }
                }.accessibilityIdentifier("display-reset-confirm")
            }
        }
        .padding(24).frame(width: 400)
        .buttonStyle(BrewButtonStyle()).fontDesign(appearance.style.skin.fontDesign)
        .preferredColorScheme(appearance.palette.scheme).tint(appearance.palette.color)
        .background(BrewBackground(appearance: appearance, panel: true))
        .overlay(BrewPanelTrim(appearance: appearance, panel: true))
    }

    private var preferencesContent: some View {
        HStack(spacing: 0) {
            ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text(L10n.text("ui.dayperk.5a2918b6"))
                } icon: {
                    Image(nsImage: CoffeeStatusIcon.make(active: true)).resizable().scaledToFit().frame(width: 30, height: 30)
                }.font(.title2.weight(.semibold)).padding(.horizontal, 6).frame(maxWidth: .infinity, alignment: .center)
                ForEach(PreferencePage.allCases) { item in
                    Button {
                        HoverHelpButton.closeActive()
                        if let window = NSApp.keyWindow { PreferencesWindowLayout.resetFocus(in: window) }
                        page = item; message = ""
                    } label: {
                        PreferenceSidebarLabel(title: L10n.text(item.rawValue), icon: item.icon)
                            .shadow(color: appearance.style.skin.labelHalo ? appearance.palette.surface.opacity(0.98) : .clear, radius: 1)
                            .background(page == item ? appearance.palette.color.opacity(0.16) : .clear, in: BrewContour(style: appearance.style))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 10).padding(.vertical, 16).padding(.top, 20)
            }.frame(width: PreferencesWindowLayout.sidebarWidth).background {
                BrewSidebarSurface(style: appearance.style, palette: appearance.palette,
                    opacity: !page.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) && appearance.usesBackgroundImage ? 0.65 : 0.92)
            }
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["preferences-sidebar"] = anchor }
            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        Text(L10n.text(page.rawValue)).font(.title2.weight(.semibold)).foregroundStyle(appearance.style.skin.titleUsesPrimary ? Color.primary : appearance.palette.color)
                        if let key = page.helpKey {
                            InfoHelp(text: L10n.text(key), preferredEdge: .maxX).frame(width: 18, height: 18)
                        }
                    }.modifier(BrewTextLegibility())
                    BrewTitleSpacer()
                    if page == .display && settingsCategory != .shortcuts {
                        Button { confirmingDisplayReset = true } label: { BrewTitleIcon(kind: .reset) }
                        .accessibilityLabel(L10n.text("display.reset")).help(L10n.text("display.reset_help"))
                        .accessibilityIdentifier("display-reset")
                    }
                    if !access.isDataLocked && (page == .statistics || hidesEditor) {
                        ShowcaseModeButton(model: model)
                    }
                    if page == .salary && access.settingsUnlocked && !model.privacy.isPrivacyModeEnabled && !hidesEditor {
                        Button(L10n.text("templates.title"), systemImage: "square.stack.3d.up") { showingPayrollTemplates = true }
                    }
                    if page.containsSalaryData {
                        Button {
                            if access.settingsUnlocked { access.revokeAuthorization() } else { access.unlockSettings() }
                        } label: {
                            BrewTitleIcon(kind: .lock(open: access.settingsUnlocked))
                        }.accessibilityLabel(L10n.text(access.settingsUnlocked ? "privacy.lock_salary" : "ui.unlock_salary_data.76ac2b3c"))
                            .accessibilityValue(L10n.text(access.settingsUnlocked ? "report.unlocked" : "report.locked"))
                            .help(L10n.text(access.settingsUnlocked ? "privacy.lock_salary" : "ui.unlock_salary_data.76ac2b3c"))
                            .disabled(access.isAuthenticating)
                    }
                }.buttonStyle(BrewTitleActionStyle()).padding(.horizontal, 24).padding(.vertical, 14)
                Divider()
                Group {
                    if page.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) {
                        PreferencesUnlockCard(access: access).frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        PreferencesPageHost(page: page, cache: pageCache) { item in
                            AnyView(pageContent(item))
                        }
                        .opacity(hidesEditor ? 0 : 1)
                        .disabled(hidesEditor)
                        .accessibilityHidden(hidesEditor)
                        .overlay {
                            if hidesEditor {
                                Label(L10n.text("report.showcase_on"), systemImage: "eye.slash").foregroundStyle(.secondary)
                            }
                        }
                    }
                }.frame(maxWidth: 1000, maxHeight: .infinity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["preferences-body"] = anchor }
                if showsSaveFooter {
                Divider()
                HStack {
                    Spacer()
                    if page != .data && page != .today && page != .statistics && !(page == .salary && payRegion != .china) {
                        Button(L10n.text("ui.discard_changes.93eab398")) { draft = ConfigurationDraft(model.configuration); payRegion = model.regional.region; payTimeZone = model.regional.timeZoneID; message = L10n.text("ui.saved_settings_restored.b295a47e"); isError = false }
                        Button(L10n.text("ui.save_settings.6e584e3d"), systemImage: "checkmark", action: save).buttonStyle(BrewButtonStyle(prominent: true)).keyboardShortcut("s", modifiers: .command).disabled(page == .salary && (!access.settingsUnlocked || model.privacy.isPrivacyModeEnabled))
                    }
                }.padding(14)
                }
            }
        }
        .frame(minWidth: PreferencesWindowLayout.minimumSize.width, idealWidth: PreferencesWindowLayout.defaultSize.width,
            minHeight: PreferencesWindowLayout.minimumSize.height, idealHeight: PreferencesWindowLayout.defaultSize.height)
        .preferredColorScheme(appearance.palette.scheme).tint(appearance.palette.color)
        .environment(\.locale, language.currentLocale).environment(\.timeZone, model.workCalendar.timeZone)
        .background(InputFocusDismissal())
        .onChange(of: access.settingsUnlocked) { _, unlocked in
            if !unlocked {
                showingPayrollTemplates = false; editingRecord = nil; HoverHelpButton.closeActive()
            }
        }
        .onChange(of: model.privacy.isStatisticsShowcaseEnabled) { _, active in
            if active {
                showingPayrollTemplates = false; editingRecord = nil; HoverHelpButton.closeActive()
                if let window = NSApp.keyWindow { PreferencesWindowLayout.resetFocus(in: window) }
            }
        }
        .onChange(of: model.privacy.isPrivacyModeEnabled) { _, hidden in
            if hidden {
                if let window = NSApp.keyWindow { PreferencesWindowLayout.resetFocus(in: window) }
                HoverHelpButton.closeActive()
            }
        }
        .onChange(of: model.regional.selectedPolicy.id) { _, _ in draft = ConfigurationDraft(model.configuration) }
        .onChange(of: model.payroll.includeAnnualBonus) { _, value in draft.config.payroll.includeAnnualBonus = value }
        .onChange(of: model.payroll.isEnabled) { _, value in draft.config.payroll.isEnabled = value }
        .onChange(of: model.includeHousingFundInRate) { _, value in draft.config.includeHousingFundInRate = value }
        .onChange(of: model.includeHousingFundInEstimate) { _, value in draft.config.includeHousingFundInEstimate = value }
        .onChange(of: model.rhythm.daySchedules) { previous, saved in
            draft.config.rhythm.mergeSavedDaySchedules(from: previous, to: saved)
        }
        .onChange(of: draft.config.rhythm.scheduleRules) { _, rules in
            var candidate = model.rhythm; candidate.scheduleRules = rules
            guard (try? candidate.validate()) != nil else { return }
            do { try model.saveScheduleRules(rules) }
            catch { message = L10n.message(error); isError = true }
        }
        .onChange(of: overrideDate) { _, _ in loadDateArrangement() }
        .onChange(of: model.configuration.dateOverrides) { _, value in draft.config.dateOverrides = value; loadDateArrangement() }
        .onChange(of: model.overtimeDates) { _, value in draft.config.overtimeDates = value; loadDateArrangement() }
        .onAppear { loadDateArrangement() }
        .sheet(item: $editingRecord) { record in PayrollRecordEditor(model: model, record: record).background(InputFocusDismissal()).background(GoalSheetOutsideDismissal()) }
    }

    private var hidesEditor: Bool {
        page.hidesEditorDuringShowcase && model.privacy.isStatisticsShowcaseEnabled
    }

    private var showsSaveFooter: Bool {
        !hidesEditor && !page.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) && page != .data && page != .today && page != .statistics && page != .goals && page != .workStatus
            && !(page == .salary && payRegion != .china) && !(page == .display && settingsCategory != .appearance)
    }

    @ViewBuilder private func pageContent(_ item: PreferencePage) -> some View {
        if item.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) {
            PreferencesUnlockCard(access: access).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch item {
            case .salary:
                VStack(spacing: 0) {
                    if payRegion == .china { salaryForm }
                    else {
                        RegionalPayrollView(model: model, initialRegion: payRegion, onRegionChange: { payRegion = $0 }) {
                            draft = ConfigurationDraft(model.configuration)
                            payTimeZone = model.regional.timeZoneID
                        }.id(appliedTemplateRevision)
                    }
                }.sheet(isPresented: $showingPayrollTemplates) {
                    PayrollTemplateView(model: model) {
                        payRegion = model.regional.region
                        payTimeZone = model.regional.timeZoneID
                        selectedTemplate = model.payroll.policy.cityTemplateID ?? "hangzhou"
                        draft = ConfigurationDraft(model.configuration)
                        appliedTemplateRevision += 1
                        isError = false
                        message = L10n.text("ui.configuration_applied.e8381698")
                    }
                }
            case .today: correctionContent
            case .work: workForm
            case .linking: WorkLinkingView(config: $draft.config)
            case .workStatus: WorkStatusSettingsView(controller: model.workStatus)
            case .statistics: WorkStatisticsView(model: model, period: initialReportPeriod)
            case .goals: RewardGoalsView(controller: model.goals, currencyCode: model.currency.currentCurrency.currencyCode, calendar: model.workCalendar, businessDay: model.businessTodayKey, masked: model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled, isTodaySettled: model.isTodaySettled)
            case .data: DataTransferView(model: model)
            case .display: displayForm
            }
        }
    }

    private var correctionContent: some View {
        VStack(spacing: 0) {
            BrewSegmentedControl(title: L10n.text("correction.title"), selection: $correctionTab,
                options: CorrectionTab.allCases.map { .init(value: $0, title: L10n.text($0.rawValue)) }, showsLabel: false)
                .padding(.horizontal, 24).padding(.vertical, 14)
            ZStack {
                ForEach(CorrectionTab.allCases) { tab in
                    Group {
                        if tab.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) {
                            PreferencesUnlockCard(access: access).frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else if tab == .workTime {
                            WorkDataCorrectionView(model: model).id(model.workCalendar.timeZone.identifier)
                        } else if model.usesChinaPayroll {
                            historyForm
                        } else {
                            RegionalIncomeHistoryView(model: model)
                        }
                    }.opacity(correctionTab == tab ? 1 : 0)
                        .disabled(correctionTab != tab)
                        .allowsHitTesting(correctionTab == tab)
                        .accessibilityHidden(correctionTab != tab)
                }
            }
        }.onChange(of: correctionTab) { _, _ in HoverHelpButton.closeActive(); message = "" }
    }

    private func breakTime(_ minute: Binding<Int>) -> Binding<Date> {
        ScheduleTimeRange.time(minute, calendar: model.workCalendar)
    }

    private func cityPreview(_ template: CityPayrollTemplate) -> some View { ChinaContributionPreview(template: template) }

    var paydaySection: some View {
        BrewSection(L10n.text("ui.pay_schedule.40744a36")) {
                option(L10n.text("ui.pay_on_previous_workday_if_due_on_a.7024516c"), value: $draft.config.payday.advanceOnRestDay,
                       help: L10n.text("ui.uses_holidays_makeup_workdays_and_c.fa68de76"))
                PaydayDatePicker(rule: $draft.config.payday)
                LabeledContent(L10n.text("ui.estimated_payday_this_month.cb8d3f59"), value: draftPayday)
            }
    }

    private var salaryForm: some View {
        Form {
            BrewSection {
                BrewMenuPicker(L10n.text("ui.payroll_region.6e425cd7"), selection: $payRegion) {
                    ForEach(PayrollCatalog.selectableRegions(including: payRegion)) { Text(L10n.text($0.name)).tag($0) }
                }
                HStack {
                    Text(L10n.text("ui.work_time_zone.150fd218")).modifier(BrewTextLegibility())
                    InfoHelp(text: WorkTimeZoneOptions.explanation).frame(width: 18, height: 18)
                    Spacer()
                    WorkTimeZonePicker(identifier: $payTimeZone, preferredCity: TimeZone.current.identifier)
                }
            }
            BrewSection(L10n.text("ui.city_contribution_presets.24e8ec2f")) {
                if let preset = CityPayrollTemplates.all.first(where: { $0.id == selectedTemplate }) {
                    let template = remoteCity.flatMap { $0.id == selectedTemplate ? $0 : nil } ?? preset
                    HStack(spacing: 10) {
                        Text(L10n.text("ui.city.317f75c9")).modifier(BrewTextLegibility())
                        InfoHelp(text: L10n.text("ui.selecting_a_city_previews_its_defau.b30264ba") + "\n" + L10n.text(template.note))
                            .frame(width: 18, height: 18)
                        Spacer()
                        BrewMenuPicker(L10n.text("ui.city.317f75c9"), selection: $selectedTemplate) {
                            ForEach(CityPayrollTemplates.all) { city in Text(L10n.text(city.name)).tag(city.id) }
                        }.labelsHidden().frame(width: 130)
                        Button(L10n.text("ui.apply_preset.1278b8f6")) {
                            guard access.settingsUnlocked else { access.unlockSettings(); return }
                            do {
                                let c = try template.applying(to: draft.validatedConfiguration())
                                try applyChinaConfiguration(c)
                                draft = ConfigurationDraft(model.configuration)
                                message = L10n.format("ui.1.89855e09", L10n.text(template.name)); isError = false
                            } catch { message = L10n.message(error); isError = true }
                        }.buttonStyle(BrewButtonStyle(prominent: true))
                            .disabled(model.privacy.isPrivacyModeEnabled || refreshingCity)
                    }
                    if ReferenceData.payroll != nil {
                        Button(L10n.text("payroll.refresh")) {
                            refreshingCity = true
                            Task { @MainActor in
                                defer { refreshingCity = false }
                                do {
                                    let catalog = try await ReferenceData.catalog()
                                    guard let city = catalog.mainlandChinaCities.first(where: { $0.id == preset.id }) else { throw URLError(.cannotParseResponse) }
                                    guard selectedTemplate == city.id, access.settingsUnlocked else { return }
                                    remoteCity = city
                                    message = L10n.text("action.refreshed")
                                    isError = false
                                } catch { message = L10n.message(error); isError = true }
                            }
                        }.disabled(refreshingCity || !access.settingsUnlocked)
                    }
                    DisclosureGroup { cityPreview(template) } label: { Text(L10n.text("ui.policy_details.00e33950")).modifier(BrewTextLegibility()) }
                    ChinaTaxDisclosure(template: template).modifier(BrewTextLegibility())
                }
            }
            BrewSection(L10n.text("ui.earnings_basis.457f059d"), help: L10n.text("ui.pay_changes_recalculate_today_from.28108f7e")) {
                option(L10n.text("ui.include_annual_bonus.cd52e941"), value: $draft.config.payroll.includeAnnualBonus,
                       help: L10n.text("ui.spread_the_expected_annual_bonus_ac.696bf43e"))
                option(L10n.text("ui.deduct_tax_employee_contributions.c2f5bdc5"), value: $draft.config.payroll.isEnabled,
                       help: L10n.text("ui.deduct_salary_tax_employee_social_i.d609519d"))
            }
            if !access.settingsUnlocked {
                BrewSection(L10n.text("ui.personal_pay_data.ba469687")) { SalaryUnlockView(access: access, settings: true).frame(height: 210) }
            } else {
                BrewSection(L10n.text("ui.monthly_income.153c8e06"), help: L10n.text("ui.gross_monthly_income_is_base_salary.402a8bcb")) {
                    input(L10n.text("ui.base_salary.91910663"), key: "salary", unit: L10n.text("ui.cny_month.81667177"))
                    input(L10n.text("ui.housing_fixed_allowances.97e613b5"), key: "allowance", unit: L10n.text("ui.cny_month.81667177"))
                }
                annualBonusSection
                WithdrawableBenefitsSection(model: model, region: .china, currency: model.activeCurrencyCode)
                    .id(model.activeCurrencyCode)
                BrewSection(L10n.text("ui.employee_social_insurance.e10217d3")) {
                    input(L10n.text("ui.social_insurance_contribution_base.b537e541"), key: "socialBase", unit: L10n.text("ui.cny.7f77f23a"))
                    input(L10n.text("ui.employee_pension_rate.a5b27045"), key: "pension", unit: "%")
                    input(L10n.text("ui.employee_medical_rate.3f7b1d72"), key: "medical", unit: "%")
                    input(L10n.text("ui.employee_unemployment_rate.e10269ae"), key: "unemployment", unit: "%")
                    input(L10n.text("ui.fixed_monthly_employee_medical_fee.afcc33ba"), key: "medicalFixed", unit: L10n.text("ui.cny.7f77f23a"))
                    DisclosureGroup(L10n.text("ui.contribution_base_ranges.94a8d7c9")) {
                        input(L10n.text("ui.minimum_social_insurance_base.888ad291"), key: "socialMin", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.maximum_social_insurance_base.318aab11"), key: "socialMax", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.minimum_housing_fund_base.3461d838"), key: "fundMin", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.maximum_housing_fund_base.81f611a3"), key: "fundMax", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.minimum_medical_base_optional.235bf1b0"), key: "medicalMin", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.maximum_medical_base_optional.c4f53a0f"), key: "medicalMax", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.minimum_unemployment_base_optional.3ad44c51"), key: "unemploymentMin", unit: L10n.text("ui.cny.7f77f23a"))
                        input(L10n.text("ui.maximum_unemployment_base_optional.9e1ac6bb"), key: "unemploymentMax", unit: L10n.text("ui.cny.7f77f23a"))
                    }
                }
                BrewSection(L10n.text("ui.employer_social_insurance_not_deduc.5b84a37e"), help: L10n.text("ui.employer_contributions_are_not_dedu.97374f66")) {
                    input(L10n.text("ui.employer_pension_rate.4fc34ba2"), key: "employerPension", unit: "%")
                    input(L10n.text("ui.employer_medical_rate.d51883c2"), key: "employerMedical", unit: "%")
                    input(L10n.text("ui.employer_unemployment_rate.573b30eb"), key: "employerUnemployment", unit: "%")
                    input(draft.config.payroll.policy.medicalIncludesMaternity == true ? L10n.text("ui.maternity_rate_included_in_medical.79dad6b6") : L10n.text("ui.employer_maternity_rate.4e8b024e"), key: "employerMaternity", unit: "%")
                    input(L10n.text("ui.employer_work_injury_rate.2cf9d496"), key: "employerInjury", unit: "%")
                }
                BrewSection(L10n.text("ui.housing_fund.397c8572"), help: L10n.text("ui.calculate_employee_and_employer_con.1f4c937a")) {
                    input(L10n.text("ui.housing_fund_contribution_base.662ad43b"), key: "fundBase", unit: L10n.text("ui.cny.7f77f23a"))
                    input(L10n.text("ui.employee_contribution_rate.a58abf26"), key: "fundRate", unit: "%")
                    input(L10n.text("ui.employer_contribution_rate.86245aab"), key: "employerFundRate", unit: "%")
                    input(L10n.text("ui.employee_supplementary_fund_rate.d6f20da0"), key: "fundSupplemental", unit: "%")
                    input(L10n.text("ui.employer_supplementary_fund_rate.8e4f685d"), key: "employerFundSupplemental", unit: "%")
                }
                BrewSection(L10n.text("ui.cumulative_tax_withholding.74218954"), help: L10n.text("ui.enter_eligible_rent_mortgage_educat.f08b9f10")) {
                    Toggle(L10n.text("ui.follow_current_year_month.7abf4e9f"), isOn: $draft.config.followsCurrentMonth)
                    input(L10n.text("ui.monthly_additional_deductions.d50efaaa"), key: "additional", unit: L10n.text("ui.cny.7f77f23a"))
                    input(L10n.text("ui.employment_tax_start_year.5ea6a9a7"), key: "startYear", unit: L10n.text("ui.year.62ef900a"))
                    input(L10n.text("ui.employment_tax_start_month.8688eeee"), key: "startMonth", unit: L10n.text("ui.1_12.f2bbe386"))
                    input(L10n.text("ui.tax_year.b3501a38"), key: "year", unit: L10n.text("ui.year.62ef900a")).disabled(draft.config.followsCurrentMonth)
                    input(L10n.text("ui.tax_month.7b6528e4"), key: "month", unit: L10n.text("ui.1_12.f2bbe386")).disabled(draft.config.followsCurrentMonth)
                }
            }
        }.formStyle(.grouped).modifier(BrewFormSurface())
    }

    private var bonusPreview: PayrollDeductionConfiguration {
        var c = (try? draft.validatedConfiguration())?.payroll ?? draft.config.payroll
        c.annualBonusBase = LocalizedNumberInput.value(draft.values["bonusBase"] ?? "", locale: draft.numberLocale) ?? 0
        c.annualBonusMonths = LocalizedNumberInput.value(draft.values["bonusMonths"] ?? "", locale: draft.numberLocale) ?? 0
        c.taxYear = draft.config.followsCurrentMonth ? model.payroll.configuration.taxYear : (Int(draft.values["year"] ?? "") ?? c.taxYear)
        return c
    }

    var annualBonusSection: some View {
        let c = bonusPreview
        let factor = PayrollCalculator.annualBonusProrationFactor(for: c)
        let bonus = PayrollCalculator.annualBonusGross(for: c)
        let gross = (LocalizedNumberInput.value(draft.values["salary"] ?? "", locale: draft.numberLocale) ?? 0)
            + (LocalizedNumberInput.value(draft.values["allowance"] ?? "", locale: draft.numberLocale) ?? 0)
        let comparison = PayrollCalculator.annualBonusComparison(grossMonthlyIncome: gross, configuration: c)
        func amount(_ value: Double) -> String {
            model.privacy.isPrivacyModeEnabled ? "•••" : model.currency.formatAmount(value, currencyCode: "CNY")
        }
        return BrewSection(L10n.text("ui.annual_bonus.2cbdbdcd"), help: L10n.text("ui.the_preview_updates_as_you_type_sav.392e6844")) {
            option(L10n.text("ui.prorate_bonus_by_hire_date.0af4c900"), value: $draft.config.payroll.prorateAnnualBonus,
                   help: L10n.text("ui.full_year_bonus_remaining_full_mont.aee7d486"))
            if c.prorateAnnualBonus {
                HStack {
                    Text(L10n.text("ui.hire_date_for_bonus_proration.d19e73cb"))
                    Spacer()
                    BrewDatePicker(title: L10n.text("ui.hire_date_for_bonus_proration.d19e73cb"), selection: $draft.config.payroll.annualBonusStartDate, calendar: model.workCalendar)
                        .labelsHidden().datePickerStyle(.field).fixedSize()
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                }
            }
            HStack(spacing: 10) {
                Text(L10n.text("bonus.tax_method"))
                InfoHelp(text: L10n.text("bonus.comparison_help") + "\n\n" + L10n.text(c.taxYear > 2027
                    ? "bonus.policy_after_2027" : "bonus.policy_through_2027")).frame(width: 18, height: 18)
                Spacer()
                BrewMenuPicker(L10n.text("bonus.tax_method"), selection: Binding(get: {
                    bonusPreview.effectiveAnnualBonusTaxMethod
                }, set: { draft.config.payroll.annualBonusTaxMethod = $0 })) {
                    ForEach(AnnualBonusTaxMethod.allCases, id: \.self) { method in
                        Text(method.title).tag(method).disabled(c.taxYear > 2027 && method == .separate)
                    }
                }.labelsHidden().fixedSize()
            }
            input(L10n.text("ui.bonus_salary_base_excluding_allowan.242f88eb"), key: "bonusBase", unit: L10n.text("ui.cny.7f77f23a"))
            input(L10n.text("ui.full_year_bonus_months.0a77d19e"), key: "bonusMonths", unit: L10n.text("ui.months.e5afd16c"))
            if c.prorateAnnualBonus {
                LabeledContent(L10n.text("ui.proration_factor.7abe80c0"), value: model.privacy.isPrivacyModeEnabled ? "•••" : factor.formatted(.percent.locale(language.currentLocale).precision(.fractionLength(2))))
                LabeledContent(L10n.text("ui.prorated_bonus_months.1735f7b8"), value: model.privacy.isPrivacyModeEnabled ? "•••" : (max(0, c.annualBonusMonths) * factor).formatted(.number.locale(language.currentLocale).precision(.fractionLength(4))))
            }
            LabeledContent(L10n.text("ui.bonus_year.3fb39d7f"), value: String(c.taxYear))
            LabeledContent(L10n.text("ui.estimated_gross_bonus.c867693a"), value: amount(bonus)).monospacedDigit()
            if let separateTax = comparison.separateTax {
                LabeledContent(L10n.text("bonus.separate_tax"), value: amount(separateTax)).monospacedDigit()
            }
            LabeledContent(L10n.text("bonus.combined_tax"), value: amount(comparison.combinedTax)).monospacedDigit()
            LabeledContent(L10n.text("bonus.selected_tax"), value: amount(comparison.selectedTax)).monospacedDigit()
            LabeledContent(L10n.text("ui.estimated_net_bonus.8c692d8b"), value: amount(max(0, bonus - comparison.selectedTax)))
                .monospacedDigit().foregroundStyle(appearance.palette.color)
        }
    }

    private var draftCalendarPlan: WorkPlan {
        let overrides = model.usesChinaPayroll || draft.config.rhythm.observesPublicHolidays == false ? draft.config.dateOverrides
            : RegionalHolidayCalendar.shared.overrides(country: model.regional.region.rawValue, subdivision: model.regional.selectedPolicy.subdivision, manual: draft.config.dateOverrides)
        return WorkPlan(weekdays: Set(draft.config.weekdays.map { $0.calendarWeekday }), dateOverrides: overrides, dayStartMinute: draft.config.dayStartMinute, rhythm: draft.config.rhythm)
    }

    private var draftMonth: DateComponents {
        model.workCalendar.dateComponents([.year, .month], from: draftCalendarPlan.businessDayStart(for: Date(), calendar: model.workCalendar))
    }

    private var draftWorkdays: Int {
        draftCalendarPlan.regularWorkdays(year: draftMonth.year!, month: draftMonth.month!, calendar: model.workCalendar)
    }

    private var draftPayday: String {
        let month = model.workCalendar.dateComponents([.year, .month], from: Date())
        guard let year = month.year, let number = month.month,
              let date = draft.config.payday.date(year: year, month: number, plan: draftCalendarPlan, calendar: model.workCalendar) else { return "—" }
        return L10n.payday(date, calendar: model.workCalendar)
    }

    private var workForm: some View {
        Form {
            paydaySection
            BrewSection {
                HolidayCalendarView(overrides: Binding(get: { draft.config.dateOverrides }, set: {
                    draft.config.dateOverrides = $0; model.updateWorkdayOverrides($0)
                }), selectedDate: Binding(get: { leaveDraft.isSelecting ? leaveDraft.selection.start : overrideDate }, set: { if leaveDraft.isSelecting { leaveDraft.selection.start = $0 } else { leaveDraft.base.start = $0 }; overrideDate = $0 }),
                    overtimeDates: draft.config.overtimeDates, region: model.regional.region,
                    subdivision: model.regional.selectedPolicy.subdivision, rhythm: draft.config.rhythm,
                    weekdays: Set(draft.config.weekdays.map(\.calendarWeekday)), workCalendar: model.workCalendar,
                    leaveDays: model.leaveDays, selectionEnd: leaveDraft.isSelecting ? $leaveDraft.selection.end : nil,
                    confirmedRange: leaveDraft.isSelecting ? leaveDraft.confirmedBase.map { $0.start ... $0.end } : nil,
                    selectionBounds: leaveDraft.isSelecting ? leaveDraft.selectionBounds : nil, selectionID: leaveDraft.isSelecting ? leaveDraft.selectedSegmentID : nil)
            } header: {
                HStack {
                    Text(L10n.text("schedule.calendar"))
                    InfoHelp(text: L10n.text("leave.calendar_help")).frame(width: 18, height: 18)
                    Spacer()
                    if leaveDraft.isSelecting {
                        Button(L10n.text("ui.cancel.2cd0f3be")) {
                            leaveDraft = LeaveRequestDraft()
                            message = ""
                        }.buttonStyle(BrewButtonStyle())
                    }
                    Button(L10n.text(leaveDraft.isSelecting ? "leave.finish" : "leave.begin")) {
                        if leaveDraft.isSelecting {
                            do {
                                try model.saveLeaveRequest(&leaveDraft, finish: true)
                                message = L10n.text("leave.saved_feedback")
                                isError = false
                            } catch { message = L10n.message(error); isError = true }
                        } else {
                            leaveDraft.base.start = overrideDate
                            leaveDraft.beginSelection()
                        }
                    }.buttonStyle(BrewButtonStyle(prominent: leaveDraft.isSelecting))
                }
            }
            if !leaveDraft.isSelecting { dayArrangementSection }
            LeaveEditorSections(model: model, draft: $leaveDraft)
            BrewSection(L10n.text("ui.day_boundary.cee973d7"), help: L10n.text("ui.a_new_day_starts_at_04_00_by_defaul.ecd80cc0")) {
                DatePicker(L10n.text("ui.day_starts_at.5d2e5da4"), selection: breakTime($draft.config.dayStartMinute), displayedComponents: .hourAndMinute).datePickerStyle(.field)
            }
            BrewSection(L10n.text("ui.reference_schedule_earnings_rate.d067ffc0")) {
                ScheduleTimeRange(startTitle: "ui.work_starts.8a53fbd1", endTitle: "ui.work_ends.6d4cffbc", start: $draft.config.startTime, end: $draft.config.endTime)
                BrewSegmentedControl(title: L10n.text("ui.break_mode.0cbad458"), selection: $draft.config.breakMode,
                    options: WorkBreakMode.allCases.map { .init(value: $0, title: L10n.text($0.rawValue)) })
                if draft.config.breakMode == .totalHours {
                    HStack(spacing: 6) {
                        let title = L10n.text("ui.daily_reference_break.8e206a2b")
                        Text(title)
                        InfoHelp(text: L10n.text("ui.a_total_break_duration_affects_the.d22ff989")).frame(width: 18, height: 18)
                        Spacer(minLength: 12)
                        TextField("", text: Binding(get: { draft.values["breakHours"] ?? "" }, set: { draft.values["breakHours"] = $0 }))
                            .labelsHidden().accessibilityLabel(title).multilineTextAlignment(.trailing)
                            .monospacedDigit().frame(width: ParameterUnit.inputWidth)
                        ParameterUnit(text: L10n.text("ui.hours.3b6fefc5"))
                    }
                } else {
                    HStack {
                        helpRow(L10n.text("ui.exclude_break_periods.570bd524"), help: L10n.text("ui.subtract_these_periods_from_the_ref.0764cb00"))
                        AddBreakButton(schedule: draft.config.referenceSchedule) { draft.config.breakPeriods.append($0) }
                    }
                    ForEach($draft.config.breakPeriods) { $period in
                        HStack {
                            ScheduleTimeRange(startTitle: "ui.break_starts.65d83a76", endTitle: "ui.break_ends.91dcd170", start: breakTime($period.startMinute), end: breakTime($period.endMinute))
                            ConfirmDeleteButton(L10n.text("ui.remove.6135d415"), message: L10n.text("ui.exclude_break_periods.570bd524")) {
                                draft.config.breakPeriods.removeAll { $0.id == period.id }
                            }
                                .labelStyle(.iconOnly).help(L10n.text("ui.remove.6135d415"))
                        }
                    }
                }
                HStack {
                    Text(L10n.text("ui.workdays_this_month.d364b7f9"))
                    InfoHelp(text: L10n.text("ui.counts_this_month_s_regular_workday.f043ceeb")).frame(width: 18, height: 18)
                    Spacer()
                    Text(verbatim: "\(draftWorkdays)").monospacedDigit()
                    Text(L10n.text("ui.days.49da61ce")).foregroundStyle(.secondary)
                }
                input(L10n.text("ui.default_overtime_multiplier.1e83e128"), key: "overtime", unit: L10n.text("ui.message.16729fb4"))
                OvertimePayRuleEditor(rule: $draft.config.overtimePayRule, values: $draft.values,
                    currencySymbol: model.currency.currencySymbol, masksDailyAmount: model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled)
                WorkRhythmEditor(rhythm: $draft.config.rhythm, weekdays: $draft.config.weekdays, calendar: model.workCalendar, allowsHolidayOptOut: !model.usesChinaPayroll, fallback: draft.config.referenceSchedule)

            }
            WorkScheduleRulesEditor(rhythm: $draft.config.rhythm, fallback: draft.config.referenceSchedule, calendar: model.workCalendar)

        }.formStyle(.grouped).modifier(BrewFormSurface())
    }

    private func loadDateArrangement() {
        let key = WorkPlan.dayKey(overrideDate, calendar: model.workCalendar)
        let multiplier = model.overtimeDates[key] ?? model.overtimeMultiplier
        overrideMultiplier = multiplier.formatted(.number.locale(language.currentLocale).grouping(.never))
        if model.overtimeDates[key] != nil {
            overrideKind = .overtime
        } else if let working = model.configuration.dateOverrides[key] {
            overrideKind = working ? .makeup : .rest
        } else { overrideKind = .automatic }
    }

    private func applyDateArrangement() {
        do {
            let multiplier = LocalizedNumberInput.value(overrideMultiplier, locale: language.currentLocale) ?? 0
            try model.applyDayArrangement(overrideKind, on: overrideDate, multiplier: multiplier)
            draft.config.dateOverrides = model.configuration.dateOverrides
            draft.config.overtimeDates = model.overtimeDates
            message = L10n.text("schedule.day_arrangement_saved"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }

    private var dayArrangementSection: some View {
        let key = WorkPlan.dayKey(overrideDate, calendar: model.workCalendar)
        let dateLabel = HolidayCalendarView.dateLabel(overrideDate, calendar: model.workCalendar, locale: language.currentLocale)
        let allowsMakeup = model.businessPlan.canMakeupWorkday(overrideDate, calendar: model.workCalendar)
            || (model.configuration.dateOverrides[key] == true && model.overtimeDates[key] == nil)
        return BrewSection(L10n.text("ui.day_type.8646b42e"), help: L10n.text("schedule.day_arrangement_help")) {
            LabeledContent(L10n.text("correction.selected_date"), value: dateLabel)
            HStack {
                BrewSegmentedControl(title: L10n.text("ui.day_type.8646b42e"), selection: $overrideKind,
                    options: DayArrangement.allCases.filter { $0 != .makeup || allowsMakeup }.map { .init(value: $0, title: $0.title) }, showsLabel: false)
                Button(L10n.text("schedule.apply_day_arrangement"), systemImage: "checkmark") {
                    if model.leaveDays[key] != nil { confirmingLeaveReplacement = true }
                    else { applyDateArrangement() }
                }.labelStyle(.iconOnly).help(L10n.text("schedule.apply_day_arrangement"))
                    .buttonStyle(BrewButtonStyle(prominent: true))
                    .alert(L10n.format("leave.remove_day", dateLabel), isPresented: $confirmingLeaveReplacement) {
                        Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) {}
                        Button(L10n.text("schedule.apply_day_arrangement"), role: .destructive, action: applyDateArrangement)
                    }
            }
            if overrideKind == .overtime {
                HStack {
                    Text(L10n.text("ui.date_specific_overtime_multiplier.a6550a91"))
                    Spacer()
                    OvertimeMultiplierField(text: $overrideMultiplier, locale: language.currentLocale)
                }
            }
            DayScheduleEditor(rhythm: $draft.config.rhythm, day: WorkPlan.dayKey(overrideDate, calendar: model.workCalendar), fallback: draft.config.referenceSchedule, calendar: model.workCalendar)
        }
    }

    private var historyForm: some View {
        Form {
            BrewSection {
                if model.payroll.records.isEmpty {
                    Text(L10n.text("history.empty")).foregroundStyle(.secondary).padding(.vertical, 20)
                }
                ForEach(model.payroll.records.sorted { ($0.year, $0.month) > ($1.year, $1.month) }) { record in
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Image(systemName: record.isSalary ? "banknote" : "doc.text").foregroundStyle(appearance.palette.color)
                            Text(L10n.format("ui.1_2_3.40e21d2f", String(record.year), String(record.month), L10n.text(record.isSalary ? "ui.salary.7f4e3a98" : "ui.service_income.bdced03d"))).font(.headline)
                            Spacer()
                            BrewManagementButton(action: .edit) { editingRecord = record }
                                .disabled(model.privacy.isPrivacyModeEnabled).accessibilityLabel(L10n.text("ui.edit.05183656")).help(L10n.text("ui.edit.05183656"))
                        }
                        HStack(spacing: 16) {
                            historyMetric("history.gross", amount: record.income)
                            historyMetric("history.tax", amount: record.paidTax)
                            historyMetric("history.net", amount: max(0, record.income - record.paidTax - record.employeeDeductions))
                        }
                        if record.isSalary, record.personalSocialInsurance != nil || record.personalHousingFund != nil || record.employerHousingFund != nil {
                            DisclosureGroup(L10n.text("history.deductions")) {
                                VStack(alignment: .leading, spacing: 8) {
                                    if let social = record.personalSocialInsurance {
                                        LabeledContent(L10n.text("ui.employee_social_insurance.1599ba3b"), value: historyAmount(social))
                                    }
                                    if let fund = record.personalHousingFund {
                                        LabeledContent(L10n.text("ui.employee_housing_fund.a018d750"), value: historyAmount(fund))
                                    }
                                    if let employer = record.employerHousingFund {
                                        LabeledContent(L10n.text("ui.employer_housing_fund_not_deducted.02e83284"), value: historyAmount(employer))
                                    }
                                }.font(.callout).padding(.top, 10)
                            }.font(.callout)
                        }
                    }.padding(.vertical, 8)
                }
            } header: {
                HStack {
                    Text(L10n.text("ui.reported_income_records.73fd79b8"))
                    InfoHelp(text: L10n.text("ui.current_salary_does_not_overwrite_a.dfc5794b")).frame(width: 18, height: 18)
                    Spacer()
                    Button(L10n.text("ui.add_past_income.79c5d643"), systemImage: "plus") {
                        let c = model.workCalendar.dateComponents([.year, .month], from: Date())
                        editingRecord = PayrollIncomeRecord(year: c.year!, month: c.month!, isSalary: true, income: 0, paidTax: 0, employeeDeductions: 0)
                    }.labelStyle(.iconOnly).help(L10n.text("ui.add_past_income.79c5d643")).disabled(model.privacy.isPrivacyModeEnabled)
                }
            }
        }.formStyle(.grouped).modifier(BrewFormSurface())
    }

    private func historyMetric(_ title: String, amount: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(L10n.text(title)).font(.caption).foregroundStyle(.secondary)
            Text(historyAmount(amount)).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    var displayPrivacySections: some View {
        Group {
            displayPrecisionSections
            displayMenuBarSections
            displayProtectionSections
        }
    }

    private var displayPrecisionSections: some View {
        BrewSection(L10n.text("ui.display_precision.0147b3b3")) {
            BrewMenuPicker(L10n.text("ui.app_amount_decimal_places.02c84c61"), selection: Binding(get: { model.currency.displayDecimalPlaces }, set: { model.currency.setDisplayPrecision($0) })) {
                ForEach(0 ... 2, id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            BrewMenuPicker(L10n.text("ui.menu_bar_decimal_places.ac37c0bf"), selection: Binding(get: { model.currency.menuBarDecimalPlaces }, set: { model.currency.setMenuBarPrecision($0) })) {
                ForEach(0 ... 2, id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
        }
    }

    private var displayMenuBarSections: some View {
        BrewSection(L10n.text("ui.menu_bar.a304cb9c")) {
            if model.currency.menuBarAmountContent == .earned {
                option(L10n.text("settings.menu_amount_colors"), value: Binding(get: { model.currency.menuBarAmountColors }, set: { model.currency.setMenuBarAmountColors($0) }),
                       help: L10n.text("settings.menu_amount_colors_help"))
            }
            option(L10n.text("ui.hide_sensitive_info_immediate.db53b98c"), value: Binding(get: { model.privacy.isPrivacyModeEnabled }, set: { access.setSensitiveInformationHidden($0, privacy: model.privacy) }),
                   help: L10n.text("ui.mask_salary_rates_and_personal_cont.17c28ac3"))
            option(L10n.text("settings.menu_amount_when_idle"), value: Binding(get: { !access.hideWhenPaused }, set: { access.setHideWhenPaused(!$0) }),
                   help: L10n.text("settings.menu_amount_when_idle_help"))
            option(L10n.text("settings.showcase_after_clock_out"), value: Binding(get: { model.privacy.showcaseAfterClockOut }, set: { model.privacy.showcaseAfterClockOut = $0 }))
            option(L10n.text("settings.menu_after"), value: Binding(get: { !access.hideAfterClockOut }, set: { access.setHideWhenPaused(!$0, afterClockOut: true) }),
                   help: L10n.text("settings.menu_amount_when_idle_help"))
            BrewMenuPicker(L10n.text("settings.menu_amount_content"), selection: Binding(get: { model.currency.menuBarAmountContent }, set: { model.currency.setMenuBarAmountContent($0) })) {
                ForEach(MenuBarAmountContent.allCases) { Text($0.title).tag($0) }
            }
            CorrectionStepsEditor(statuses: model.workStatus.data)
            if model.workStatus.data.enabled {
                BrewMenuPicker(L10n.text("allocation.default"), selection: Binding(get: { model.workStatus.data.addedTimeStatus.id },
                    set: { model.workStatus.setAddedTimeStatus($0) })) {
                    ForEach(model.workStatus.data.available.filter(\.isWorking)) { status in
                        Text(verbatim: status.title).tag(status.id)
                    }
                }
            }
        }
    }

    private var displayProtectionSections: some View {
        BrewSection {
            option(L10n.text("ui.require_authentication_for_income_b.6a58b99e"), value: Binding(get: { access.dashboardProtected }, set: { access.setDashboardProtected($0) }),
                   help: L10n.text("ui.protect_income_details_while_caffei.bc5ceda6"))
                .disabled(access.isAuthenticating)
            AuthorizationValidityView(access: access)
        } header: {
            HStack {
                BrewSectionHeading(title: L10n.text("ui.pay_data_protection.2684cbc1"))
                Spacer()
                Button(L10n.text("privacy.policy.title")) { showingPrivacyPolicy = true }
                    .buttonStyle(.plain)
                    .font(.callout)
                    .foregroundStyle(appearance.palette.color)
                    .accessibilityIdentifier("privacy-policy-open")
            }
        }
    }

    private var displayForm: some View {
        VStack(spacing: 0) {
            BrewSegmentedControl(title: L10n.text("settings.categories"), selection: $settingsCategory,
                options: SettingsCategory.allCases.map { .init(value: $0, title: $0.title) }, showsLabel: false)
                .padding(.horizontal, 24).padding(.vertical, 14)
                .accessibilityIdentifier("settings-categories")
            ZStack {
                ForEach(SettingsCategory.allCases.filter { $0 == settingsCategory || openedCategories.contains($0) }) { category in
                    settingsContent(category)
                        .opacity(settingsCategory == category ? 1 : 0)
                        .disabled(settingsCategory != category)
                        .allowsHitTesting(settingsCategory == category)
                        .accessibilityHidden(settingsCategory != category)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: settingsCategory, initial: true) { _, category in
            openedCategories.insert(category)
            if let window = NSApp.keyWindow { PreferencesWindowLayout.resetFocus(in: window) }
            HoverHelpButton.closeActive()
        }
    }

    @ViewBuilder private func settingsContent(_ category: SettingsCategory) -> some View {
        switch category {
        case .appearance: appearanceSettingsForm
        case .menuBar: Form { displayMenuBarSections }.formStyle(.grouped).modifier(BrewFormSurface())
        case .privacy:
            Form {
                displayProtectionSections
            }.formStyle(.grouped).modifier(BrewFormSurface())
        case .shortcuts: GlobalShortcutSettingsView(controller: model.shortcuts, workStatus: model.workStatus, draft: $shortcutDraft, isActive: settingsCategory == .shortcuts && page == .display)
        }
    }

    private var appearanceSettingsForm: some View {
        Form {
            BrewSection {
                HStack {
                    Label(language.languageHeading, systemImage: "globe").font(.headline)
                    Spacer()
                    BrewMenuPicker(language.languageHeading, selection: Binding(get: { language.currentLanguage }, set: { language.setLanguage($0) })) {
                        ForEach(AppLanguage.allCases) { Text($0.displayName).tag($0) }
                    }.labelsHidden().fixedSize().accessibilityIdentifier("settings-language")
                }
                if let channel = AppUpdateChannel.current { AppUpdateRow(channel: channel) }
            }
            BrewSection(L10n.text("style.title")) {
                BrewStylePicker(appearance: appearance, artworkPrepared: artworkPrepared) {
                    customAppearanceOptions
                }
            }
            BrewSection(L10n.text("ui.currency.6f11660c")) {
                HStack {
                    Text(L10n.text("ui.currency.745e4182"))
                    InfoHelp(text: L10n.text("ui.currency_selection_changes_display.e7033bec")).frame(width: 18, height: 18)
                    Spacer()
                    BrewMenuPicker(L10n.text("ui.currency.745e4182"), selection: $draft.config.currency) {
                        ForEach(SupportedCurrency.allCases) { currency in Text(currency.displayName).tag(currency) }
                    }.labelsHidden().fixedSize().id(language.effectiveLanguageCode)
                }
            }
            displayPrecisionSections

        }.formStyle(.grouped).modifier(BrewFormSurface())
    }

    private var customAppearanceOptions: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("ui.theme_color.7d5ce714")).font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                    ForEach(BrewTheme.allCases) { theme in
                        Button { appearance.select(theme) } label: {
                            VStack(spacing: 7) {
                                Circle().fill(theme.color).frame(width: 24, height: 24)
                                Text(L10n.text(theme.rawValue)).font(.caption)
                            }.frame(maxWidth: .infinity).padding(10)
                                .background(appearance.theme == theme ? theme.color.opacity(0.18) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(appearance.theme == theme ? theme.color : Color.clear))
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(L10n.text(theme.rawValue))
                            .accessibilityAddTraits(appearance.theme == theme ? .isSelected : [])
                    }
                }
            VStack(alignment: .leading, spacing: 12) {
                Text(L10n.text("ui.background_image.36887d9b")).font(.headline)
                BackgroundImageSettingsView(appearance: appearance)
            }
        }
    }

    private func input(_ title: String, key: String, unit: String, help: String? = nil) -> some View {
        HStack {
            Text(LocalizedStringKey(title))
                .shadow(color: appearance.style.skin.labelHalo ? appearance.palette.surface.opacity(0.98) : .clear, radius: 0.8)
            if let help { InfoHelp(text: help).frame(width: 18, height: 18) }
            Spacer(minLength: 12)
            if key == "overtime" {
                OvertimeMultiplierField(text: Binding(get: { draft.values[key] ?? "" }, set: { draft.values[key] = $0 }), locale: draft.numberLocale)
            } else if model.privacy.isPrivacyModeEnabled && !["days", "breakHours", "year", "month", "startYear", "startMonth"].contains(key) {
                Text("•••").frame(width: ParameterUnit.inputWidth, alignment: .trailing)
                    .help(L10n.text("ui.sensitive_information_is_hidden_sho.c47db71b"))
            } else {
                TextField("", text: Binding(get: { draft.values[key] ?? "" }, set: { draft.values[key] = $0 }))
                    .labelsHidden()
                    .accessibilityLabel(Text(LocalizedStringKey(title)))
                    .multilineTextAlignment(.trailing).textFieldStyle(BrewTextFieldStyle()).frame(width: ParameterUnit.inputWidth)
            }
            if key != "overtime" {
                ParameterUnit(text: unit, peers: unitPeers(for: key))
            }
        }
    }

    private func unitPeers(for key: String) -> [String] {
        switch key {
        case "bonusBase", "bonusMonths":
            return [L10n.text("ui.cny.7f77f23a"), L10n.text("ui.months.e5afd16c")]
        case "additional", "startYear", "startMonth", "year", "month":
            return [L10n.text("ui.cny.7f77f23a"), L10n.text("ui.year.62ef900a"), L10n.text("ui.1_12.f2bbe386")]
        case "salary", "allowance":
            return []
        default:
            return ["%", L10n.text("ui.cny.7f77f23a")]
        }
    }

    private func historyAmount(_ value: Double) -> String {
        model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled ? "•••" : model.currency.formatAmount(value, currencyCode: "CNY")
    }

    private func option(_ title: String, value: Binding<Bool>, help: String? = nil) -> some View {
        HStack {
            Text(LocalizedStringKey(title))
                .shadow(color: appearance.style.skin.labelHalo ? appearance.palette.surface.opacity(0.98) : .clear, radius: 0.8)
            if let help { InfoHelp(text: help).frame(width: 18, height: 18) }
            Spacer()
            Toggle(title, isOn: value).labelsHidden().toggleStyle(BrewToggleStyle(checkbox: true, showsLabel: false))
                .accessibilityLabel(Text(LocalizedStringKey(title)))
        }
    }

    private func helpRow(_ title: String, help: String) -> some View {
        HStack { Text(LocalizedStringKey(title)).foregroundStyle(.secondary); InfoHelp(text: help).frame(width: 18, height: 18); Spacer() }
    }

    private func applyChinaConfiguration(_ configuration: DayPerkConfiguration) throws {
        var config = configuration; config.currency = .cny
        try DayPerkModel.validate(config, requiresChinaPayroll: true)
        let previous = model.workCalendar
        try model.saveRegionalSettings(region: .china, input: model.regional.input, policy: .custom, timeZoneID: payTimeZone)
        config.startTime = model.workCalendar.date(bySettingHour: previous.component(.hour, from: configuration.startTime), minute: previous.component(.minute, from: configuration.startTime), second: 0, of: Date()) ?? config.startTime
        config.endTime = model.workCalendar.date(bySettingHour: previous.component(.hour, from: configuration.endTime), minute: previous.component(.minute, from: configuration.endTime), second: 0, of: Date()) ?? config.endTime
        try model.saveConfiguration(config)
    }

    private func save() {
        guard !page.blocksContent(dataLocked: access.isDataLocked, salaryUnlocked: access.settingsUnlocked) else { return }
        do {
            if page == .salary {
                guard access.settingsUnlocked else { return }
                try applyChinaConfiguration(draft.validatedConfiguration())
            } else {
                var configuration = model.configuration
                switch page {
                case .work:
                    configuration.payday = draft.config.payday
                    configuration.startTime = draft.config.startTime; configuration.endTime = draft.config.endTime
                    configuration.weekdays = draft.config.weekdays; configuration.rhythm = draft.config.rhythm
                    configuration.dayStartMinute = draft.config.dayStartMinute
                    configuration.breakMode = draft.config.breakMode; configuration.breakPeriods = draft.config.breakPeriods
                    if configuration.breakMode == .totalHours {
                        let hours = try draft.number("breakHours")
                        guard hours >= 0, hours < 24 else { throw DayPerkInputError(message: L10n.text("ui.daily_reference_break_must_be_less.779b5bd7")) }
                        configuration.dailyBreakMinutes = Int((hours * 60).rounded())
                    }
                    configuration.overtimeMultiplier = try draft.number("overtime")
                    configuration.overtimePayRule = try draft.parsedOvertimePayRule()
                case .linking:
                    configuration.linkCaffeine = draft.config.linkCaffeine; configuration.automation = draft.config.automation
                case .display:
                    configuration.currency = draft.config.currency
                default: return
                }
                if page == .work { try model.saveWorkConfiguration(configuration) }
                else { try model.saveConfiguration(configuration) }
            }
            draft = ConfigurationDraft(model.configuration)
            message = L10n.text("ui.settings_saved_earnings_and_linking.0e5a739a"); isError = false
        } catch { message = L10n.message(error); isError = true }
    }
}

struct OvertimePayRuleEditor: View {
    @Binding var rule: OvertimePayRule
    @Binding var values: [String: String]
    var currencySymbol: String
    var masksDailyAmount = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L10n.text("overtime.rule.title"))
                InfoHelp(text: L10n.text("time_value.overtime_help")).frame(width: 18, height: 18)
                Spacer(minLength: 12)
                BrewMenuPicker(L10n.text("overtime.rule.title"), selection: $rule.basis) {
                    ForEach(OvertimePayBasis.allCases) { basis in
                        Text(L10n.text("overtime.rule.basis." + basis.rawValue)).tag(basis)
                    }
                }.labelsHidden().accessibilityIdentifier("overtime-pay-rule-basis")
            }
            if rule.basis == .fixedDays {
                HStack(spacing: 20) {
                    numberField("overtime.rule.paid_days", key: "overtimePaidDays", unit: L10n.text("ui.days.49da61ce"), width: 72)
                    numberField("overtime.rule.standard_hours", key: "overtimeStandardHours", unit: L10n.text("ui.hours.3b6fefc5"), width: 60)
                    Spacer(minLength: 0)
                }
            } else if rule.basis == .daily {
                HStack(spacing: 20) {
                    if masksDailyAmount {
                        HStack(spacing: 6) {
                            Text(L10n.text("overtime.rule.daily_amount"))
                            Text("•••").frame(width: 100, alignment: .trailing)
                            Text(L10n.format("overtime.rule.daily_unit", currencySymbol)).font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        numberField("overtime.rule.daily_amount", key: "overtimeDailyAmount",
                            unit: L10n.format("overtime.rule.daily_unit", currencySymbol), width: 100)
                    }
                    numberField("overtime.rule.standard_hours", key: "overtimeStandardHours", unit: L10n.text("ui.hours.3b6fefc5"), width: 60)
                    Spacer(minLength: 0)
                }
            }
        }.accessibilityIdentifier("overtime-pay-rule-editor")
    }

    private func numberField(_ title: String, key: String, unit: String, width: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(L10n.text(title)).fixedSize(horizontal: false, vertical: true)
            TextField("", text: Binding(get: { values[key] ?? "" }, set: { values[key] = $0 }))
                .labelsHidden().accessibilityLabel(L10n.text(title)).accessibilityIdentifier("overtime-pay-rule-" + key)
                .multilineTextAlignment(.trailing).monospacedDigit().textFieldStyle(BrewTextFieldStyle()).frame(width: width)
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct PaydayDatePicker: View {
    @Binding var rule: PaydayRule
    var body: some View {
        HStack(spacing: 12) {
            BrewSegmentedControl(title: L10n.text("ui.payday.4f151a17"), selection: $rule.usesLastDay, options: [
                .init(value: false, title: L10n.text("ui.fixed_day_of_month.8c3da631")),
                .init(value: true, title: L10n.text("ui.last_day_of_month.9de7e7f4")),
            ])
            if !rule.usesLastDay {
                BrewMenuPicker(L10n.text("ui.day_of_month.992d6e34"), selection: $rule.day) {
                    ForEach(1 ... 31, id: \.self) { day in Text(verbatim: "\(day)").tag(day) }
                }.labelsHidden().frame(width: 72)
            }
        }
    }
}

private struct PreferencesUnlockCard: View {
    @ObservedObject var access: SalaryAccessController
    @ObservedObject private var appearance = AppearanceSettings.shared

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield")
                .font(.system(size: 30, weight: .medium)).foregroundStyle(appearance.palette.color)
                .frame(width: 64, height: 64)
                .background(appearance.palette.color.opacity(0.1), in: Circle())
            VStack(spacing: 9) {
                Text(L10n.text("ui.personal_pay_data_locked.7c5c22a5"))
                    .font(.title3.weight(.semibold))
                Text(L10n.text("ui.unlock_with_touch_id_or_your_mac_lo.63a2ffa2"))
                    .font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.multilineTextAlignment(.center)
            Button(L10n.text("ui.unlock.7bf1885f")) {
                if access.isDataLocked { access.unlockAllData() } else { access.unlockSettings() }
            }.buttonStyle(BrewButtonStyle(prominent: true)).disabled(access.isAuthenticating)
                .keyboardShortcut(.defaultAction)
        }.padding(30).frame(maxWidth: 420)
            .background(BrewSurface(appearance: appearance, radius: 16))
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["preferences-unlock-card"] = anchor }
            .accessibilityElement(children: .contain).accessibilityIdentifier("preferences-unlock-card")
            .padding(24)
    }
}

struct PayrollRecordEditor: View {
    @ObservedObject var model: DayPerkModel
    let original: PayrollIncomeRecord
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var isSalary: Bool
    @State private var income: String
    @State private var paidTax: String
    @State private var social: String
    @State private var fund: String
    @State private var employerFund: String
    @State private var fundConfirmed: Bool
    @State private var additional: String
    @State private var basic: String
    @State private var other: String
    @State private var confirmingChange = false
    @State private var confirmed: Bool
    @State private var error = ""

    init(model: DayPerkModel, record: PayrollIncomeRecord) {
        self.model = model; original = record
        _date = State(initialValue: model.workCalendar.date(from: DateComponents(year: record.year, month: record.month, day: 1)) ?? Date())
        _isSalary = State(initialValue: record.isSalary)
        func value(_ x: Double) -> String {
            x.formatted(.number.locale(LocalizationManager.shared.currentLocale).grouping(.never).precision(.fractionLength(2)))
        }
        _income = State(initialValue: record.income > 0 ? value(record.income) : "")
        _paidTax = State(initialValue: record.income > 0 ? value(record.paidTax) : "")
        let guessedFund = min(record.employeeDeductions, model.breakdown.housingFund)
        _social = State(initialValue: value(record.personalSocialInsurance ?? max(0, record.employeeDeductions - guessedFund)))
        _fund = State(initialValue: value(record.personalHousingFund ?? guessedFund))
        _employerFund = State(initialValue: value(record.employerHousingFund ?? 0))
        _fundConfirmed = State(initialValue: record.housingFundConfirmed ?? false)
        _additional = State(initialValue: value(record.specialAdditionalDeduction ?? model.payroll.monthlySpecialAdditionalDeduction))
        _basic = State(initialValue: value(record.basicDeduction ?? 5000))
        _other = State(initialValue: value(record.otherDeduction ?? 0))
        _confirmed = State(initialValue: record.deductionsConfirmed)
    }

    var body: some View {
        let editing = model.payroll.records.contains { $0.id == original.id }
        let draft = try? editedRecord()
        let hidden = model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled
        return VStack(spacing: 0) {
            HStack {
                Text(L10n.text(editing ? "history.edit" : "ui.add_past_income.79c5d643")).font(.title2.weight(.semibold))
                Spacer()
            }.padding(.horizontal, 24).padding(.vertical, 14)
            Form {
                BrewSection {
                    BrewDatePicker(title: L10n.text("ui.reporting_month.04bf8d83"), selection: $date, calendar: model.workCalendar,
                        bounds: (model.workCalendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? .distantPast)...Date(), monthsOnly: true)
                    BrewSegmentedControl(title: L10n.text("history.kind"), selection: $isSalary, options: [
                        .init(value: true, title: L10n.text("ui.salary.7f4e3a98")),
                        .init(value: false, title: L10n.text("ui.service_income.bdced03d")),
                    ])
                    field(L10n.text("ui.actual_gross_income.94c20345"), text: $income)
                    field(L10n.text("ui.actual_tax_paid.d9ffa396"), text: $paidTax)
                }
                if isSalary {
                    BrewSection(L10n.text("history.deductions")) {
                        Toggle(L10n.text("ui.housing_fund_amount_confirmed.72659dd8"), isOn: $fundConfirmed)
                        field(L10n.text("ui.employee_social_insurance.1599ba3b"), text: $social)
                        field(L10n.text("ui.employee_housing_fund.a018d750"), text: $fund)
                        field(L10n.text("ui.employer_housing_fund_not_deducted.02e83284"), text: $employerFund)
                    }
                    BrewSection(L10n.text("ui.cumulative_tax_withholding.74218954")) {
                        field(L10n.text("ui.additional_deductions_this_month.45964537"), text: $additional)
                        field(L10n.text("ui.basic_deduction_this_month.921e9d15"), text: $basic)
                        field(L10n.text("ui.other_eligible_deductions.85a6b17c"), text: $other)
                    }
                    BrewSection(L10n.text("history.verify")) {
                        Toggle(L10n.text("ui.deductions_verified_against_payslip.59e5dd38"), isOn: $confirmed)
                        Button(L10n.text("ui.estimate_contributions_from_current.56a0e651"), action: estimateContributions)
                            .disabled(hidden || amount(income) == nil)
                    }
                }
            }.formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
            Divider()
            HStack {
                if !hidden, let draft {
                    let net = max(0, draft.income - draft.paidTax - draft.employeeDeductions)
                    Text(L10n.text("history.net")).foregroundStyle(.secondary)
                    Text(model.currency.formatAmount(net, currencyCode: "CNY")).monospacedDigit()
                } else if !hidden, !income.isEmpty || !paidTax.isEmpty {
                    Text(L10n.text("ui.enter_valid_nonnegative_amounts_ver.b3f40d73")).font(.callout).foregroundStyle(.red)
                }
                Spacer()
                Button(L10n.text("ui.cancel.2cd0f3be"), systemImage: "xmark") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L10n.text("ui.save_record.93426c72"), systemImage: "checkmark") {
                    if editing && original.isSalary && !isSalary { confirmingChange = true }
                    else { save() }
                }
                .buttonStyle(BrewButtonStyle(prominent: true)).disabled(hidden || draft == nil)
                .alert(L10n.text("history.change_kind"), isPresented: $confirmingChange) {
                    Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) {}
                    Button(L10n.text("ui.save_record.93426c72"), role: .destructive, action: save)
                }
            }.padding(.horizontal, 24).padding(.vertical, 14)
        }.frame(width: 650, height: isSalary ? 650 : 380).preferredColorScheme(model.appearance.palette.scheme)
            .tint(model.appearance.palette.color).buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle(checkbox: true))
            .background(BrewSecondarySurface(radius: 16))
            .actionFeedback($error, isError: true).actionToastHost()
    }

    private func estimateContributions() {
        guard let gross = amount(income) else { error = L10n.text("ui.enter_the_income_first.efef1db2"); return }
        var config = model.payroll.configuration; config.records = []
        let estimate = PayrollCalculator.calculate(grossMonthlyIncome: gross, configuration: config)
        let format = FloatingPointFormatStyle<Double>.number.locale(LocalizationManager.shared.currentLocale).grouping(.never).precision(.fractionLength(2))
        social = estimate.employeeSocialInsurance.formatted(format); fund = estimate.housingFund.formatted(format)
        confirmed = false; fundConfirmed = false
        ActionToastCenter.shared.show(L10n.text("ui.estimated_check_payslip.cb2a8276"))
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title); Spacer()
            if model.privacy.isPrivacyModeEnabled || model.privacy.isStatisticsShowcaseEnabled {
                Text("•••").frame(width: ParameterUnit.inputWidth, alignment: .trailing).help(L10n.text("ui.sensitive_information_is_hidden_sho.c47db71b"))
            } else {
                TextField("0", text: text).labelsHidden().accessibilityLabel(title).multilineTextAlignment(.trailing).monospacedDigit().textFieldStyle(BrewTextFieldStyle()).frame(width: ParameterUnit.inputWidth)
            }
            ParameterUnit(text: L10n.text("ui.cny.7f77f23a"))
        }
    }

    private func amount(_ text: String) -> Double? {
        guard let value = LocalizedNumberInput.value(text, locale: LocalizationManager.shared.currentLocale),
              (0 ... 1_000_000_000).contains(value) else { return nil }
        return value
    }

    private func editedRecord() throws -> PayrollIncomeRecord {
        func required(_ text: String) throws -> Double {
            guard let value = amount(text) else { throw DayPerkInputError(message: L10n.text("ui.enter_valid_nonnegative_amounts_ver.b3f40d73")) }
            return value
        }
        var r = original
        let c = model.workCalendar.dateComponents([.year, .month], from: date)
        r.year = c.year!; r.month = c.month!; r.isSalary = isSalary
        r.income = try required(income); r.paidTax = try required(paidTax)
        if isSalary {
            r.personalSocialInsurance = try required(social); r.personalHousingFund = try required(fund)
            r.employerHousingFund = try required(employerFund); r.housingFundConfirmed = fundConfirmed
            r.employeeDeductions = PayrollCalculator.money(r.personalSocialInsurance! + r.personalHousingFund!)
            r.specialAdditionalDeduction = try required(additional); r.basicDeduction = try required(basic)
            r.otherDeduction = try required(other); r.deductionsConfirmed = confirmed
        } else {
            r.deductionsConfirmed = false; r.employeeDeductions = 0; r.personalSocialInsurance = nil; r.personalHousingFund = nil
            r.employerHousingFund = nil; r.housingFundConfirmed = nil
            r.specialAdditionalDeduction = nil; r.basicDeduction = nil; r.otherDeduction = nil
        }
        return r
    }

    private func save() {
        guard model.access.settingsUnlocked, !model.privacy.isPrivacyModeEnabled, !model.privacy.isStatisticsShowcaseEnabled else { return }
        do {
            let r = try editedRecord()
            try model.upsertRecord(r); ActionToastCenter.shared.show(L10n.text("action.saved")); dismiss()
        } catch { self.error = L10n.message(error) }
    }
}

struct ParameterUnit: View {
    static let inputWidth: CGFloat = 76
    let text: String
    var peers: [String] = []

    var body: some View {
        ZStack {
            ForEach(peers, id: \.self) { unit in
                Text(verbatim: unit).hidden().accessibilityHidden(true)
            }
            Text(verbatim: text)
        }
        .font(.caption).foregroundStyle(.secondary).fixedSize()
    }
}
