import SwiftUI

enum BrewStylePreviewSurface: String, CaseIterable, Identifiable {
    case window, panel
    var id: Self { self }
    var title: String { L10n.text("style.preview." + rawValue) }
}

struct BrewStylePreviewSession: Equatable {
    static let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }()
    static let plan = WorkPlan(startMinute: 540, endMinute: 1080, ratePerSecond: 520.0 / (320 * 60), defaultDailyExpectedIncome: 780)
    static let timeline: WorkStatusTimeline = {
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 9))!
        var cursor = start
        let activities = [("work", 40), ("focus", 80), ("busy", 20), ("repetitive", 20), ("lowvalue", 20),
                          ("meaningful", 40), ("challenging", 40), ("rest", 20), ("preview-overtime", 60), ("preview-paused", 20)]
        let segments = activities.map { id, minutes in
            if id == "meaningful" { cursor.addTimeInterval(3600) }
            let segment = WorkStatusSegment(statusID: id, start: cursor, end: cursor.addingTimeInterval(Double(minutes * 60)))
            cursor = segment.end
            return segment
        }
        return WorkStatusTimeline(interval: DateInterval(start: start, duration: 9 * 3600), segments: segments)
    }()
    static let dayKey = WorkPlan.dayKey(timeline.interval.start, calendar: calendar)
    static let initialAllocation: WorkAllocation = {
        let data = sampleStatuses
        let working = Set(data.available.filter(\.isWorking).map(\.id))
        let segments = timeline.segments.filter { working.contains($0.statusID) }
        var value = WorkAllocation(through: .distantPast)
        value.include(segments, until: timeline.interval.end, seconds: segments.reduce(0) { $0 + $1.seconds })
        return value
    }()
    private static let colors = BrewTheme.allCases.prefix(10).map { WorkStatusDefinition.hex($0.color) }
    private static var definitions: [WorkStatusDefinition] {
        var samples = WorkStatusDefinition.presets
        samples.append(WorkStatusDefinition(id: "preview-overtime", name: L10n.text("ui.overtime.00b738a1"), colorHex: "", countsAsWork: true, isNameCustomized: true))
        samples.append(WorkStatusDefinition(id: "preview-paused", name: L10n.text("ui.paused.eb0c326b"), colorHex: "", countsAsWork: false, isNameCustomized: true))
        return samples.enumerated().map { index, definition in
            var sample = definition
            sample.colorHex = colors[index]
            return sample
        }
    }

    private static var sampleStatuses: WorkStatusData {
        var data = WorkStatusData()
        data.enabled = true
        data.definitions = definitions
        data.selectedID = "focus"
        data.addedTimeStatusID = "focus"
        return data
    }

    var statuses = Self.sampleStatuses
    var correcting = false
    var allocation = Self.initialAllocation
    var recorded: Double { allocation.totals.values.reduce(0, +) }
    var today: WorkDayTotal {
        var day = WorkDayTotal(id: Self.dayKey, seconds: recorded, referenceSeconds: Self.plan.referenceSeconds,
                               settledAt: clockedOut ? Self.timeline.interval.end : nil, allocation: allocation)
        day.earned = Self.plan.amount(for: day)
        return day
    }
    var monthlyValue: Double { 12_620 + today.earned }
    var estimatedPay: Double { Self.plan.defaultDailyExpectedIncome * 22 }
    var statusTotals: [WorkStatusTotal] {
        let ledger = WorkAllocationLedger(segments: Self.timeline.segments, definitions: statuses.definitions,
            interval: Self.timeline.interval, plan: Self.plan, calendar: Self.calendar)
        return ledger.totals(days: [today], at: Self.timeline.interval.end)
    }

    func yuan(_ value: Double, signed: Bool = false) -> String {
        let sign = value < 0 ? "-" : signed && value > 0 ? "+" : ""
        return sign + "¥" + abs(value).formatted(.number.locale(Locale(identifier: "zh_CN")).precision(.fractionLength(2)))
    }

    func allocationContext(for seconds: Double) -> WorkAllocationContext? {
        guard statuses.enabled else { return nil }
        return WorkAllocationContext(original: allocation, definitions: statuses.definitions,
                                     delta: seconds - recorded, defaultID: statuses.addedTimeStatus.id)
    }

    mutating func saveCorrection(_ seconds: Double, draft: WorkAllocationDraft) throws {
        if let context = allocationContext(for: seconds) {
            allocation = try context.result(draft)
        } else {
            allocation.adjust(by: seconds - recorded)
        }
        correcting = false
    }

    mutating func selectStatus(_ id: String) {
        guard let status = statuses.available.first(where: { $0.id == id }) else { return }
        statuses.selectedID = status.id
        working = status.isWorking
        clockedOut = false
    }

    mutating func relocalize() {
        statuses.definitions = Self.definitions
    }

    var fieldValues: [String: String] = [:]
    var savedValues: [String: String] = [:]
    var working = true
    var ruleEnabled = true
    var ruleExpanded = true
    var ruleWeekdays: Set<Int> = [2, 3, 4, 5, 6]
    var shiftStartMinute = 540
    var shiftEndMinute = 1080
    var caffeine = true
    var clockedOut = false
    var masked = false
    var locked = false
    var sharing = false
    var includeAnnualBonus = false
    var savedIncludeAnnualBonus = false
    var savedDeductTax = true
    var deductTax = true
    var canClockOut = true
    var canDirectlySetWorking: Bool { !statuses.enabled || statuses.effectiveAllowsDirectWorkToggle }
    var hasReachedShiftEnd = true
    var payday = Self.calendar.date(from: DateComponents(year: 2026, month: 12, day: 31))
    var paydayLabel: String { payday.map { L10n.payday($0, calendar: Self.calendar) } ?? "—" }

    mutating func saveForm() {
        savedValues = fieldValues
        savedIncludeAnnualBonus = includeAnnualBonus
        savedDeductTax = deductTax
    }

    mutating func discardForm() {
        fieldValues = savedValues
        includeAnnualBonus = savedIncludeAnnualBonus
        deductTax = savedDeductTax
    }

    mutating func setWorking(_ value: Bool) {
        working = value
        if statuses.selected.isWorking != value { statuses.selectedID = value ? "work" : "rest" }
        if value { clockedOut = false }
    }

    mutating func clockOut() {
        working = false
        clockedOut = true
    }
}

struct BrewStylePreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var language = LocalizationManager.shared
    @State private var style: BrewVisualStyle
    @State private var surface: BrewStylePreviewSurface
    @State private var page: PreferencePage
    @State private var session = BrewStylePreviewSession()
    @StateObject private var rewardPreview: BrewRewardGoalPreviewSession
    @StateObject private var preparation = BrewStylePreviewPreparation()
    @State private var requestedStyle: BrewVisualStyle?
    @State private var selectionTask: Task<Void, Never>?
    private var palette: BrewPalette { style.palette() }
    static let pages: [PreferencePage] = [.salary, .work, .statistics, .goals]

    init(style: BrewVisualStyle, surface: BrewStylePreviewSurface = .window, page: PreferencePage = .salary,
         rewardPreview: BrewRewardGoalPreviewSession = BrewRewardGoalPreviewSession()) {
        _style = State(initialValue: style)
        _surface = State(initialValue: surface)
        _page = State(initialValue: page)
        _rewardPreview = StateObject(wrappedValue: rewardPreview)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.frame(height: 104)
            Divider()
            HStack {
                BrewSegmentedControl(title: L10n.text("style.preview"), selection: $surface,
                    options: BrewStylePreviewSurface.allCases.map { .init(value: $0, title: $0.title) }, showsLabel: false)
                    .frame(width: 300)
                Spacer()
            }.padding(.horizontal, 24).frame(height: 58)
            GeometryReader { geometry in
                if surface == .window {
                    appWindow.frame(width: geometry.size.width - 48, height: geometry.size.height - 24)
                        .padding(.horizontal, 24)
                } else {
                    BrewStylePreviewPanelViewport(panel: BrewStylePreviewPanel(style: style, session: $session,
                        openSettings: { surface = .window; page = .salary }, quit: { dismiss() }))
                        .frame(width: max(1, geometry.size.width - 48), height: max(1, geometry.size.height - 24))
                        .padding(.horizontal, 24).padding(.vertical, 12)
                }
            }.frame(minHeight: 0, maxHeight: .infinity).layoutPriority(-1)
        }
        .frame(width: min(900, sizeLimit.width), height: min(740, sizeLimit.height), alignment: .topLeading)
        .clipped()
        .background(BrewStylePreviewChrome(style: style, palette: palette)).foregroundStyle(Color.primary)
        .background(InputFocusDismissal())
        .background(BrewStylePreviewDismissal { dismiss() })
        .brewPreviewMenuTheme(style: style, palette: palette)
        .preferredColorScheme(palette.scheme).tint(palette.color).fontDesign(style.skin.fontDesign)
        .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle()).modifier(BrewRewardGoalsTheme())
        .environment(\.locale, language.currentLocale)
        .environment(\.colorScheme, palette.scheme)
        .environment(\.brewPreparedArtwork, preparation.artwork)
        .task { await preparation.prewarm(around: style) }
        .onDisappear { selectionTask?.cancel(); preparation.cancel() }
        .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
        .onChange(of: surface) { _, _ in session.correcting = false }
        .onChange(of: language.currentLanguage) { _, _ in session.relocalize(); rewardPreview.relocalize() }
    }

    private var sizeLimit: CGSize {
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1280, height: 980)
        return CGSize(width: max(1, screen.width - 80), height: max(1, screen.height - 100))
    }

    private var header: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(L10n.format("style.preview.title", style.title)).font(.title2.weight(.semibold))
                        .lineLimit(2).minimumScaleFactor(0.85)
                        .accessibilityIdentifier("visual-style-preview-title")
                    if requestedStyle != nil { ProgressView().controlSize(.small) }
                }
                BrewStylePreviewKeyword(style: style)
            }.frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Button { moveStyle(-1) } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(palette.color)
                    .help(L10n.text("style.preview.previous")).accessibilityLabel(L10n.text("style.preview.previous"))
                    .accessibilityIdentifier("visual-style-preview-previous")
                Button { moveStyle(1) } label: { Image(systemName: "chevron.right").frame(width: 28, height: 28).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(palette.color)
                    .help(L10n.text("style.preview.next")).accessibilityLabel(L10n.text("style.preview.next"))
                    .accessibilityIdentifier("visual-style-preview-next")
                BrewManagementButton(action: .cancel) { dismiss() }
                    .keyboardShortcut(session.correcting ? nil : KeyboardShortcut.cancelAction)
                    .help(L10n.text("style.preview.close")).accessibilityLabel(L10n.text("style.preview.close"))
                    .accessibilityIdentifier("visual-style-preview-close")
            }.fixedSize(horizontal: true, vertical: false)
        }.padding(24)
    }

    private var appWindow: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Label {
                    Text(L10n.text("ui.dayperk.5a2918b6"))
                } icon: {
                    Image(nsImage: CoffeeStatusIcon.make(active: true)).resizable().scaledToFit().frame(width: 30, height: 30)
                }.font(.title2.weight(.semibold)).frame(maxWidth: .infinity, alignment: .center).padding(.bottom, 12)
                ForEach(Self.pages) { item in
                    Button { page = item } label: {
                        PreferenceSidebarLabel(title: L10n.text(item.rawValue), icon: item.icon)
                            .shadow(color: style.skin.labelHalo ? palette.surface.opacity(0.98) : .clear, radius: 1)
                            .background(page == item ? palette.color.opacity(0.16) : .clear, in: BrewContour(style: style))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(page == item ? .isSelected : [])
                        .accessibilityIdentifier("visual-style-preview-page-" + item.id)
                }
                Spacer()
            }.padding(.horizontal, 10).padding(.vertical, 16).frame(width: PreferencesWindowLayout.sidebarWidth).frame(maxHeight: .infinity)
                .background(BrewSidebarSurface(style: style, palette: palette))
            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 8) {
                        Text(L10n.text(page.rawValue)).font(.title2.weight(.semibold)).foregroundStyle(style.skin.titleUsesPrimary ? Color.primary : palette.color)
                        if let key = page.helpKey {
                            InfoHelp(text: L10n.text(key), preferredEdge: .maxX, anchorsToControl: true)
                                .foregroundStyle(palette.color).frame(width: 18, height: 18)
                                .accessibilityIdentifier("visual-style-preview-page-help")
                        }
                    }.modifier(BrewTextLegibility())
                    Spacer()
                }.padding(.horizontal, 24).padding(.vertical, 14)
                Divider()
                if page == .goals {
                    rewardPreview.goalsView
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            BrewStylePreviewPage(style: style, page: page, session: $session).padding(24).id("preview-page-top")
                        }.scrollContentBackground(.hidden)
                            .onChange(of: page) { _, _ in proxy.scrollTo("preview-page-top", anchor: .top) }
                    }
                }
            }
        }
        .background(BrewBackground(appearance: .shared, artwork: .countryRoadNight).id(style))
        .overlay(BrewPanelTrim(appearance: .shared))
        .clipShape(style.skin.usesParchment ? AnyShape(BrewParchmentOutline()) : AnyShape(BrewContour(style: style, radius: 14)))
        .overlay(BrewContour(style: style, radius: 14).stroke(palette.border, lineWidth: style.skin.usesParchment ? 0 : style.skin.borderWidth))
    }

    private func moveStyle(_ offset: Int) {
        let styles = BrewVisualStyle.presets
        guard let index = styles.firstIndex(of: requestedStyle ?? style), !styles.isEmpty else { return }
        let next = styles[(index + offset + styles.count) % styles.count]
        selectionTask?.cancel()
        requestedStyle = next
        selectionTask = Task {
            guard !Task.isCancelled else { return }
            let artwork = await preparation.prepareSelection(next)
            guard !Task.isCancelled, requestedStyle == next else { return }
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                preparation.activate(next, artwork: artwork)
                style = next
                requestedStyle = nil
            }
            await preparation.prewarm(around: next)
        }
    }
}

struct BrewStylePreviewPanelViewport: NSViewRepresentable {
    let panel: BrewStylePreviewPanel

    func makeNSView(context: Context) -> BrewStylePreviewPanelContainer {
        BrewStylePreviewPanelContainer(panel: panel, environment: context.environment)
    }

    func updateNSView(_ view: BrewStylePreviewPanelContainer, context: Context) {
        view.update(panel, environment: context.environment)
    }
}

final class BrewStylePreviewPanelContainer: NSView {
    private let sizingController: NSHostingController<AnyView>
    private let displayController = NSHostingController(rootView: AnyView(EmptyView()))
    private var panel: BrewStylePreviewPanel
    private var environment: EnvironmentValues
    private var needsPanelUpdate = true
    var panelHost: NSView { displayController.view }
    var style: BrewVisualStyle { panel.style }
    private(set) var naturalSize = CGSize.zero
    private(set) var panelScale: CGFloat = 1
    private(set) var panelFrame = CGRect.zero
    override var isFlipped: Bool { true }

    init(panel: BrewStylePreviewPanel, environment: EnvironmentValues = EnvironmentValues()) {
        self.panel = panel
        self.environment = environment
        sizingController = NSHostingController(rootView: AnyView(panel.environment(\.self, environment)))
        super.init(frame: .zero)
        sizingController.sizingOptions = []
        displayController.sizingOptions = []
        addSubview(panelHost)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("预览浮窗不支持归档初始化") }

    func update(_ panel: BrewStylePreviewPanel, environment: EnvironmentValues = EnvironmentValues()) {
        self.panel = panel
        self.environment = environment
        sizingController.rootView = AnyView(panel.environment(\.self, environment))
        needsPanelUpdate = true
        needsLayout = true
        layoutSubtreeIfNeeded()
    }

    override func layout() {
        super.layout()
        let measured = sizingController.sizeThatFits(in: CGSize(width: 430, height: 10000))
        guard bounds.width > 0, bounds.height > 0, measured.height.isFinite, measured.height > 0 else { return }
        let nextSize = CGSize(width: 430, height: ceil(measured.height))
        guard needsPanelUpdate || naturalSize != nextSize || panelHost.frame != bounds else { return }
        naturalSize = nextSize
        panelScale = min(1, bounds.width / naturalSize.width, bounds.height / naturalSize.height)
        let fitted = CGSize(width: naturalSize.width * panelScale, height: naturalSize.height * panelScale)
        panelFrame = CGRect(x: (bounds.width - fitted.width) / 2, y: 0, width: fitted.width, height: fitted.height)
        displayController.rootView = AnyView(panel.environment(\.self, environment)
            .frame(width: naturalSize.width, height: naturalSize.height, alignment: .topLeading)
            .scaleEffect(panelScale, anchor: .topLeading)
            .frame(width: fitted.width, height: fitted.height, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        panelHost.frame = bounds
        panelHost.layoutSubtreeIfNeeded()
        needsPanelUpdate = false
    }
}

struct BrewStylePreviewPage: View {
    let style: BrewVisualStyle
    let page: PreferencePage
    private var palette: BrewPalette { style.palette() }
    @Binding var session: BrewStylePreviewSession

    var body: some View {
        if page == .goals {
            rewards
        } else {
            VStack(alignment: .leading, spacing: 22) {
                switch page {
                case .work: schedule
                case .statistics: statistics
                default: payroll
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var payroll: some View {
        Group {
            card("ui.earnings_basis.457f059d", help: "ui.pay_changes_recalculate_today_from.28108f7e") {
                BrewStylePreviewEarningsBasis(session: $session)
            }
            card("ui.monthly_income.153c8e06", help: "ui.gross_monthly_income_is_base_salary.402a8bcb") {
                field("ui.base_salary.91910663", value: "20520.00", unit: L10n.text("ui.cny_month.81667177"))
                Divider()
                field("ui.housing_fixed_allowances.97e613b5", value: "1314.00", unit: L10n.text("ui.cny_month.81667177"))
                Divider()
                row("ui.work_time_zone.150fd218", value: "Asia/Shanghai")
            }
            card("ui.monthly_take_home_estimate.9787e060") {
                row("ui.base_salary.91910663", value: session.yuan(20_520))
                Divider()
                row("ui.estimated_monthly_net.5949c66d", value: session.yuan(session.estimatedPay), color: palette.color)
            }
            HStack {
                Spacer()
                Button(L10n.text("ui.discard_changes.93eab398")) { session.discardForm() }
                Button(L10n.text("ui.save_settings.6e584e3d"), systemImage: "checkmark") { session.saveForm() }
                    .buttonStyle(BrewButtonStyle(prominent: true))
            }
        }
    }

    private var schedule: some View {
        Group {
            card("schedule.title") {
                ScheduleTimeRange(startTitle: "ui.shift_starts.a9a90d2f", endTitle: "ui.shift_ends.03ef2368",
                    start: ScheduleTimeRange.time($session.shiftStartMinute, calendar: BrewStylePreviewSession.calendar),
                    end: ScheduleTimeRange.time($session.shiftEndMinute, calendar: BrewStylePreviewSession.calendar))
                    .environment(\.timeZone, BrewStylePreviewSession.calendar.timeZone)
                Divider()
                Toggle(L10n.text("ui.working_track_earnings.6c6c56ea"), isOn: Binding(get: { session.working }, set: { session.setWorking($0) }))
                    .disabled(!session.canDirectlySetWorking).saturation(session.canDirectlySetWorking ? 1 : 0)
                Divider()
                row("ui.daily_reference_break.8e206a2b", value: 1.formatted(.number.locale(LocalizationManager.shared.currentLocale)) + " " + L10n.text("ui.hours.3b6fefc5"))
            }
            card("schedule.special_rules") {
                HStack {
                    Button { session.ruleExpanded.toggle() } label: {
                        HStack {
                            Text(L10n.text("schedule.every_week")).font(.headline)
                            Image(systemName: session.ruleExpanded ? "chevron.down" : "chevron.right").font(.caption)
                        }
                    }.accessibilityAddTraits(session.ruleExpanded ? .isSelected : [])
                    Spacer()
                    Toggle("", isOn: $session.ruleEnabled).labelsHidden()
                        .accessibilityLabel(L10n.text("schedule.special_rules"))
                }
                if session.ruleExpanded {
                    BrewStylePreviewWeekdays(weekdays: $session.ruleWeekdays, calendar: localizedCalendar)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    row("ui.shift_starts.a9a90d2f", value: "09:00–18:00")
                }
            }
        }
    }

    private var localizedCalendar: Calendar {
        var calendar = BrewStylePreviewSession.calendar
        calendar.locale = LocalizationManager.shared.currentLocale
        return calendar
    }

    private var statistics: some View {
        let today = session.today
        let plan = BrewStylePreviewSession.plan
        let balance = plan.defaultDailyExpectedIncome - today.earned
        let difference = Int(today.seconds - plan.referenceSeconds)
        return Group {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                WorkReportMetricCard(appearance: .shared, title: L10n.text("ui.expected_income.7b122310"), value: session.yuan(plan.defaultDailyExpectedIncome))
                WorkReportMetricCard(appearance: .shared, title: L10n.text("ui.time_value.a472b6c3"), value: session.yuan(today.earned))
                WorkReportMetricCard(appearance: .shared, title: L10n.text("ui.balance.8a31af5a"), value: session.yuan(balance, signed: true),
                    valueColor: WorkBalancePresentation.color(for: balance, visible: true, palette: palette))
                WorkReportMetricCard(appearance: .shared, title: L10n.text("report.expected_work_time"), value: WorkDurationInput.format(plan.referenceSeconds))
                WorkReportMetricCard(appearance: .shared, title: L10n.text("ui.work_time.1a0937e5"), value: WorkDurationInput.format(today.seconds))
                WorkReportMetricCard(appearance: .shared, title: L10n.text("report.time_difference"),
                    value: WorkReportPresentation.duration(difference, showcase: false, signed: true),
                    valueColor: WorkBalancePresentation.timeColor(for: difference, palette: palette))
            }
            BrewStylePreviewActivityView(style: style, session: session)
        }
    }

    private var rewards: some View {
        BrewRewardGoalPreview().modifier(BrewRewardGoalsTheme())
    }

    private func card<Content: View>(_ title: String, help: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            BrewSectionHeading(title: L10n.text(title), help: help.map(L10n.text)).font(.headline)
                .modifier(BrewTextLegibility())
            VStack(spacing: 14, content: content).padding(18).background(BrewSurface(appearance: .shared))
        }
    }

    private func field(_ title: String, value: String, unit: String? = nil) -> some View {
        HStack {
            Text(L10n.text(title))
                .shadow(color: style.skin.labelHalo ? palette.surface.opacity(0.98) : .clear, radius: 0.8)
            Spacer(minLength: 12)
            TextField("", text: Binding(get: { session.fieldValues[title] ?? value }, set: { session.fieldValues[title] = $0 }))
                .labelsHidden().multilineTextAlignment(.trailing).frame(width: ParameterUnit.inputWidth)
                .accessibilityLabel(L10n.text(title))
            if let unit {
                ParameterUnit(text: unit).accessibilityHidden(true)
                    .shadow(color: style.skin.labelHalo ? palette.surface.opacity(0.98) : .clear, radius: 0.8)
            }
        }
    }

    private func row(_ title: String, value: String, color: Color = .secondary) -> some View {
        HStack(spacing: 16) {
            Text(L10n.text(title))
                .shadow(color: style.skin.labelHalo ? palette.surface.opacity(0.98) : .clear, radius: 0.8)
            Spacer(minLength: 12)
            Text(value).monospacedDigit().foregroundStyle(color)
                .shadow(color: style.skin.labelHalo ? palette.surface.opacity(0.98) : .clear, radius: 0.8)
        }
    }

}

struct BrewStylePreviewEarningsBasis: View {
    @Binding var session: BrewStylePreviewSession
    @Environment(\.brewVisualStyleOverride) private var style
    @Environment(\.brewPaletteOverride) private var palette

    var body: some View {
        VStack(spacing: 14) {
            option("ui.include_annual_bonus.cd52e941", value: $session.includeAnnualBonus,
                help: "ui.spread_the_expected_annual_bonus_ac.696bf43e", id: "annual-bonus")
            Divider()
            option("ui.deduct_tax_employee_contributions.c2f5bdc5", value: $session.deductTax,
                help: "ui.deduct_salary_tax_employee_social_i.d609519d", id: "deduct-tax")
        }
    }

    private func option(_ title: String, value: Binding<Bool>, help: String, id: String) -> some View {
        HStack {
            Text(L10n.text(title))
                .shadow(color: style.map { [.cubism, .western, .ukiyoe].contains($0) } == true ? palette?.surface.opacity(0.98) ?? .white : .clear, radius: 0.8)
            InfoHelp(text: L10n.text(help)).frame(width: 18, height: 18)
            Spacer()
            Toggle(L10n.text(title), isOn: value).labelsHidden()
                .toggleStyle(BrewToggleStyle(checkbox: true, showsLabel: false))
                .accessibilityLabel(L10n.text(title))
                .accessibilityIdentifier("visual-style-preview-" + id)
        }
    }
}

struct BrewStylePreviewWeekdays: View {
    @Binding var weekdays: Set<Int>
    var calendar: Calendar

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0 ..< 7) { offset in
                let day = (offset + 1) % 7 + 1
                Toggle(isOn: Binding(get: { weekdays.contains(day) }, set: { selected in
                    if selected { weekdays.insert(day) } else { weekdays.remove(day) }
                })) { Text(calendar.shortStandaloneWeekdaySymbols[day - 1]) }
                    .toggleStyle(BrewToggleStyle(checkbox: true))
                    .accessibilityLabel(calendar.standaloneWeekdaySymbols[day - 1])
                    .accessibilityIdentifier("visual-style-preview-weekday-" + String(day))
            }
        }
    }
}

struct BrewStylePreviewActivityView: View {
    let style: BrewVisualStyle
    var session = BrewStylePreviewSession()
    static let calendar = BrewStylePreviewSession.calendar
    static let timeline = BrewStylePreviewSession.timeline
    var definitions: [WorkStatusDefinition] { session.statuses.definitions }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("workstatus.distribution")).font(.headline)
            WorkStatusDistributionView(totals: session.statusTotals,
                timeline: Self.timeline, definitions: definitions, calendar: Self.calendar)
                .padding(18).background(BrewSurface(appearance: .shared))
        }.environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
    }
}

struct BrewStylePreviewPanel: View {
    let style: BrewVisualStyle
    private var palette: BrewPalette { style.palette() }
    @Binding var session: BrewStylePreviewSession
    var openSettings: () -> Void = {}
    var quit: () -> Void = {}

    var body: some View {
        let today = session.today
        let plan = BrewStylePreviewSession.plan
        let balance = plan.defaultDailyExpectedIncome - today.earned
        let color = WorkBalancePresentation.dashboardColor(for: balance, visible: !session.masked || session.sharing,
            hasStartedWork: today.seconds > 0, palette: palette)
        return DashboardContent(appearance: .shared, today: today,
            status: DashboardWorkStatus(isWorking: session.working, isSettled: session.clockedOut,
                                        isRegisteredOvertime: false, exceededReference: today.unpaidOvertimeSeconds > 0),
            registeredOvertime: false, caffeine: $session.caffeine,
            linkCaffeine: plan.linkCaffeine,
            working: Binding(get: { session.working }, set: { session.setWorking($0) }),
            automation: plan.automation,
            allowsDirectWork: session.canDirectlySetWorking,
            rate: L10n.format("ui.1.aee4ea58", money(session.yuan(plan.ratePerSecond * 60))), rateHelp: rateHelp,
            month: money(session.yuan(session.monthlyValue)), income: plan.defaultDailyExpectedIncome,
            balance: balance, balanceColor: color, amount: { money(session.yuan($0), isBalance: $1) },
            pay: DashboardPaySummarySection(appearance: .shared, estimate: money(session.yuan(session.estimatedPay)), paydayLabel: session.paydayLabel,
                help: InfoHelp(text: L10n.text("ui.monthly_take_home_estimate_after_ta.6e02423e"),
                    formula: [HelpFormulaRow(amount: money(session.yuan(session.estimatedPay)), label: L10n.text("ui.estimated_take_home_pay.c2558b90"), isTotal: true)],
                    maskValues: session.sharing), openPaySchedule: openSettings),
            toolbar: toolbar) { EmptyView() }
            .padding(.top, style.skin.panelTopInset)
            .allowsHitTesting(!session.correcting).accessibilityHidden(session.correcting)
            .background(BrewBackground(appearance: .shared, panel: true).id(style))
            .overlay(BrewPanelTrim(appearance: .shared, panel: true))
            .overlay {
                if session.correcting {
                    QuickTimeEditor(recorded: session.recorded, help: session.statuses.allocationHelp,
                        contextFor: session.allocationContext, amounts: correctionAmounts,
                        dismiss: { session.correcting = false }) { seconds, draft in
                        try session.saveCorrection(seconds, draft: draft)
                    }
                }
            }
            .clipShape(BrewPanelOutline(style: style))
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
            .environment(\.colorScheme, palette.scheme).foregroundStyle(Color.primary)
            .fontDesign(style.skin.fontDesign).preferredColorScheme(palette.scheme).tint(palette.color)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle())
    }

    private func correctionAmounts(_ seconds: Double) -> QuickTimeEditor.Amounts {
        guard !session.masked, !session.sharing, !session.locked else { return ("•••", "•••", .secondary) }
        let plan = BrewStylePreviewSession.plan
        let value = plan.amount(for: WorkDayTotal(id: BrewStylePreviewSession.dayKey, seconds: seconds))
        let difference = plan.defaultDailyExpectedIncome - value
        let color = WorkBalancePresentation.dashboardColor(for: difference, visible: true, hasStartedWork: true, palette: palette)
        return (session.yuan(value), session.yuan(difference, signed: true), color)
    }

    private func money(_ text: String, isBalance: Bool = false) -> String {
        WorkReportPresentation.money(text, showcase: session.sharing, unlocked: !session.locked, privacyEnabled: session.masked,
            isBalance: isBalance, balanceIsIncome: !WorkReportPresentation.canShareBalance(expectedIncome: BrewStylePreviewSession.plan.defaultDailyExpectedIncome, timeValue: session.today.earned))
    }

    private var rateHelp: InfoHelp {
        InfoHelp(
            text: L10n.text("ui.only_configured_after_tax_withdrawa.353441d4"),
            options: [HelpOption(title: L10n.text("ui.include_annual_bonus.e30ae43d"), isOn: session.includeAnnualBonus, change: { session.includeAnnualBonus = $0 }),
                      HelpOption(title: L10n.text("ui.deduct_tax_employee_contributions.176b107c"), isOn: session.deductTax, change: { session.deductTax = $0 })],
            hours: WorkHoursExplanation(title: L10n.format("ui.1.745f4ea0", "8"),
                detail: L10n.format("ui.1_2_3_4.6f872eb4", "09:00–18:00", "9", "1", "8"), rows: [
                    HelpFormulaRow(amount: "09:00–18:00", label: L10n.text("ui.work_schedule.3d026629")),
                    HelpFormulaRow(amount: L10n.format("ui.1.9229f247", "9"), label: L10n.text("ui.schedule_duration.08e399ee")),
                    HelpFormulaRow(amount: L10n.format("ui.1.3c2b25ef", "1"), label: L10n.text("ui.break_duration.1a83afa6")),
                    HelpFormulaRow(amount: L10n.format("ui.1.798f3920", "8"), label: L10n.text("ui.daily_reference_hours.c7992324"), isTotal: true)
                ]), maskValues: session.sharing)
    }

    var toolbar: DashboardToolbar {
        DashboardToolbar(privacyHidden: session.masked, showcaseEnabled: session.sharing,
            clockOutTitle: L10n.text(session.clockedOut ? "ui.back_to_work.671b04a8"
                : session.hasReachedShiftEnd ? "clockout.action" : "ui.clock_out_early.6b901f17"),
            canClockOut: session.canClockOut,
            status: session.statuses.enabled ? AnyView(WorkStatusPicker(data: session.statuses, active: !session.clockedOut) {
                session.selectStatus($0)
            }) : nil,
            correctTime: { session.correcting = true },
            openSettings: openSettings, lock: { session.locked.toggle() }, togglePrivacy: { session.masked.toggle() },
            clockOut: {
                if session.clockedOut { session.setWorking(true) }
                else { session.clockOut() }
            }, toggleShowcase: { session.sharing.toggle() }, quit: quit)
    }
}
