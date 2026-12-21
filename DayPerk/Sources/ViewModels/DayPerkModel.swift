import Combine
import Foundation

struct DayPerkConfiguration {
    var baseSalary: Double
    var housingAllowance: Double
    var workdaysPerMonth: Int
    var startTime: Date
    var endTime: Date
    var weekdays: Set<Weekday>
    var overtimeMultiplier: Double
    var dateOverrides: [String: Bool]
    var currency: SupportedCurrency
    var payroll: PayrollDeductionConfiguration
    var followsCurrentMonth: Bool
    var dailyBreakMinutes: Int = 0
    var breakMode: WorkBreakMode = .totalHours
    var breakPeriods: [WorkBreak] = []
    var linkCaffeine = false
    var overtimeDates: [String: Double] = [:]
    var includeHousingFundInRate = false
    var includeHousingFundInEstimate = false
    var dayStartMinute = 240
    var payday = PaydayRule()
    var automation = WorkAutomationRules()
    var rhythm = WorkRhythm()
    var timeZoneID = TimeZone.current.identifier
    var overtimePayRule = OvertimePayRule()
    var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        return value
    }

    var workMinutesPerDay: Int {
        referenceSchedule.referenceMinutes
    }

    var referenceSchedule: DayWorkSchedule {
        let c = calendar
        return DayWorkSchedule(startMinute: c.component(.hour, from: startTime) * 60 + c.component(.minute, from: startTime),
            endMinute: c.component(.hour, from: endTime) * 60 + c.component(.minute, from: endTime),
            breakMode: breakMode, breakMinutes: dailyBreakMinutes, breaks: breakPeriods)
    }

    func referenceMinutes(for key: String) -> Int {
        rhythm.schedule(for: key, fallback: referenceSchedule).referenceMinutes
    }
}

struct WorkHoursExplanation {
    var title: String
    var detail: String
    var rows: [HelpFormulaRow] = []
}

struct HelpFormulaRow {
    var amount: String
    var label: String
    var isTotal = false
    var isUserProvidedLabel = false
    func resolvedLabel(translate: (String) -> String) -> String { isUserProvidedLabel ? label : translate(label) }
}

struct DayPerkInputError: LocalizedError {
    var message: String
    var errorDescription: String? {
        message
    }
}

final class DayPerkModel: ObservableObject {
    let workStatus = WorkStatusController()
    let regional = RegionalPayrollSettings()
    let payrollTemplates = PayrollTemplateStore()
    var isApplyingPayrollTemplate = false
    @Published var regionalEstimate: RegionalPayEstimate?
    let payroll = PayrollDeductionSettings.shared
    let shortcuts = GlobalShortcutController()
    let goals: RewardGoalsController
    var rewardGoalRefreshPolicy = RewardGoalRefreshPolicy()
    let tracking: WorkTrackingController
    var restoreBackup: ((AppDataArchive) throws -> Void)?
    let currency = MoneyDisplaySettings.shared
    let privacy = PrivacySettings()
    let access: SalaryAccessController
    let appearance = AppearanceSettings.shared
    @Published private(set) var profile: SalaryProfile
    @Published private(set) var schedule: ReferenceSchedule
    @Published var breakdown = PayrollBreakdown.zero
    @Published private(set) var includeHousingFundInRate: Bool
    @Published private(set) var includeHousingFundInEstimate: Bool
    @Published var actionError: String?
    @Published private(set) var baseSalary: Double
    @Published private(set) var housingAllowance: Double
    @Published private(set) var breakMode: WorkBreakMode
    @Published private(set) var breakPeriods: [WorkBreak]
    @Published private(set) var linkCaffeine: Bool
    @Published private(set) var overtimeDates: [String: Double]
    @Published private(set) var dailyBreakMinutes: Int
    @Published private(set) var overtimeMultiplier: Double
    @Published private(set) var dateOverrides: [String: Bool]
    @Published private(set) var dayStartMinute: Int
    @Published private(set) var payday: PaydayRule
    @Published private(set) var rhythm: WorkRhythm
    @Published private(set) var automation: WorkAutomationRules
    @Published var leaveGain = UserDataStore.shared.stored(LeaveGainPolicy.self, forKey: LeaveGainPolicy.key) ?? LeaveGainPolicy()
    @Published var leaveDays: [String: LeaveDay]
    @Published var panelMeasurement: PanelMeasurement?
    @Published private(set) var clockOutCelebration: ClockOutCelebrationState?
    private var clockOutCelebrationTimer: Timer?
    @Published private(set) var paydayCelebration: PaydayCelebrationState?
    private var paydayCelebrationTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var lastTaxMonth = ""
    private var workdaysByMonth: [Int: Int] = [:]
    private var overtimeTotalsDuringRefresh: [Int: [Int: Double]]?

    init(authenticate: ((String, @escaping (Bool) -> Void) -> Void)? = nil, restoringBackup: Bool = false,
         goalNotifications: any RewardGoalNotificationService = NativeRewardGoalNotifications()) {
        goals = RewardGoalsController(notifications: goalNotifications)
        tracking = WorkTrackingController(restoringBackup: restoringBackup, continueUpdate: CommandLine.arguments.contains("--continue-work-update"))
        payroll.payrollCalendar = { [regional] in regional.calendar }
        access = SalaryAccessController(startsUnlocked: LocalPreviewMode.startsUnlocked && !restoringBackup,
                                        allowsInitialSetup: !restoringBackup, authenticate: authenticate)
        leaveDays = UserDataStore.shared.storedMap(LeaveDay.self, forKey: LeaveLedger.storageKey) ?? [:]
        let repo = RepositoryManager.shared
        let loadedProfile = repo.userProfileRepository.load(key: "current")
            ?? SalaryProfile(name: "User", monthlySalary: 0, workdaysPerMonth: 22, currency: "CNY")
        profile = loadedProfile
        schedule = repo.workScheduleRepository.load(key: "current")
            ?? ReferenceSchedule(startTime: Date.createTime(hour: 8, minute: 30), endTime: Date.createTime(hour: 17, minute: 30))
        let savedBase = UserDataStore.shared.object(forKey: "dayperkBaseSalary") as? Double
        let bonusBase = UserDataStore.shared.double(forKey: "payrollAnnualBonusBase")
        let initialBase = savedBase ?? (bonusBase > 0 && bonusBase <= loadedProfile.monthlySalary ? bonusBase : loadedProfile.monthlySalary)
        includeHousingFundInRate = UserDataStore.shared.bool(forKey: "includeHousingFundInRate")
        includeHousingFundInEstimate = UserDataStore.shared.bool(forKey: "includeHousingFundInEstimate")
        baseSalary = initialBase
        housingAllowance = max(0, loadedProfile.monthlySalary - initialBase)
        breakMode = UserDataStore.shared.string(forKey: "dayperkBreakMode").flatMap(WorkBreakMode.init(rawValue:)) ?? .totalHours
        breakPeriods = UserDataStore.shared.storedList(WorkBreak.self, forKey: "dayperkBreakPeriods") ?? []
        linkCaffeine = UserDataStore.shared.object(forKey: "dayperkLinkCaffeine") as? Bool ?? false
        overtimeDates = UserDataStore.shared.storedMap(Double.self, forKey: "dayperkOvertimeDates") ?? [:]
        dailyBreakMinutes = UserDataStore.shared.integer(forKey: "dayperkDailyBreakMinutes")
        dayStartMinute = UserDataStore.shared.object(forKey: "dayperkDayStartMinute") as? Int ?? 240
        payday = UserDataStore.shared.stored(PaydayRule.self, forKey: "dayperkPaydayRule") ?? PaydayRule()
        rhythm = UserDataStore.shared.stored(WorkRhythm.self, forKey: "dayperkWorkRhythm") ?? WorkRhythm()
        automation = UserDataStore.shared.stored(WorkAutomationRules.self, forKey: "dayperkAutomationRules") ?? WorkAutomationRules()
        overtimeMultiplier = UserDataStore.shared.object(forKey: "dayperkOvertimeMultiplier") as? Double ?? 2
        dateOverrides = UserDataStore.shared.storedMap(Bool.self, forKey: "dayperkWorkdayOverrides") ?? [:]
        dateOverrides = ChinaHolidayCalendar.merging(ChinaHolidayCalendar.bundledPlans(), into: dateOverrides, imported: [:]).overrides
        access.protectedInformationWillHide = { [weak self] in self?.endClockOutCelebration(); self?.endPaydayCelebration(); self?.goals.clearCompletionCelebration() }
        access.dataWillLock = { [weak self] in self?.tracking.pauseForDataLock() }
        access.sensitiveInformationWillHide = { [weak self] in self?.tracking.pauseForDataLock() }
        access.dataDidUnlock = { [weak self] in self?.tracking.startAfterDataUnlock(); self?.refreshRewardGoals(force: true) }
        tracking.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            if let self, self.clockOutCelebration != nil, self.tracking.state.isWorking || !self.isTodaySettled { self.endClockOutCelebration() }
            self?.objectWillChange.send()
            self?.refreshIfMonthChanged()
        }.store(in: &cancellables)
        workStatus.workingRequested = { [weak self] enabled, now in self?.tracking.setWorkingForStatus(enabled, at: now) }
        tracking.shouldBridgePause = { [weak self] in
            guard let self else { return true }
            return !self.workStatus.data.enabled
        }
        tracking.allowsDirectWorkControl = { [weak self] in self?.workStatus.canDirectlySetWorking ?? true }
        var previouslyWorking = tracking.state.isWorking
        tracking.$state.sink { [weak self] state in
            guard let self else { return }
            let now = state.lastTick ?? Date()
            if state.isWorking != previouslyWorking {
                previouslyWorking = state.isWorking
                if state.isWorking { self.beginPaydayCelebration(at: now) }
                else { self.endPaydayCelebration() }
            }
        }.store(in: &cancellables)
        workStatus.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        goals.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        goals.configurationDidChange = { [weak self] in self?.refreshRewardGoals(force: true) }
        goals.didComplete = { [weak self] event in
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.access.isDataLocked, !self.privacy.isPrivacyModeEnabled else { return }
                ActionToastCenter.shared.show(String(format: L10n.text("goals.notification.body"), event.name, event.reward))
            }
        }
        payroll.objectWillChange.debounce(for: .milliseconds(40), scheduler: DispatchQueue.main).sink { [weak self] _ in self?.refreshPayroll() }.store(in: &cancellables)
        currency.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        privacy.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in
            if self?.privacy.isPrivacyModeEnabled == true { self?.endClockOutCelebration(); self?.endPaydayCelebration(); self?.goals.clearCompletionCelebration() }
            self?.objectWillChange.send()
        }.store(in: &cancellables)
        access.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        appearance.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
        tracking.updateCalendar(regional.calendar)
        refreshPayroll()
        if restoringBackup { access.lockAllData(triggerAutomation: false) }
        var hasTrackingContext = false
        tracking.stateDidChange = { [weak self] state, now in
            guard let self else { return }
            let key = state.workdayKey(at: now, plan: self.tracking.plan, calendar: self.workCalendar)
            let settled = state.isSettled(at: now, plan: self.tracking.plan, calendar: self.workCalendar)
            self.goals.updateSettlementContext(businessDay: key, isSettled: settled, calendar: self.workCalendar)
            self.workStatus.updateWorking(state.isWorking, onDuty: state.activeWorkday == key && !settled,
                                          businessDay: key, clockedOut: settled, isInitialSnapshot: !hasTrackingContext, at: now)
            hasTrackingContext = true
            self.refreshRewardGoals(at: now)
        }
        tracking.stateDidChange?(tracking.state, Date())
    }

    deinit { clockOutCelebrationTimer?.invalidate(); paydayCelebrationTimer?.invalidate() }

    var workCalendar: Calendar { regional.calendar }
    var usesChinaPayroll: Bool { regional.region == .china }
    var effectiveOverrides: [String: Bool] {
        if usesChinaPayroll { return dateOverrides }
        if rhythm.observesPublicHolidays == false { return regional.manualOverrides }
        return RegionalHolidayCalendar.shared.overrides(country: regional.region.rawValue,
            subdivision: regional.selectedPolicy.subdivision, manual: regional.manualOverrides)
    }
    var activeCurrencyCode: String { usesChinaPayroll ? currency.currentCurrency.currencyCode : regional.selectedPolicy.currency }
    var reportRecords: [WorkDayTotal] {
        let code = activeCurrencyCode
        return tracking.state.days.filter { ($0.currencyCode ?? "CNY") == code }
    }

    func saveRegionalSettings(region: PayrollRegion, input: RegionalPayInput, policy: RegionalPayrollPolicy, timeZoneID: String, benefit: WithdrawableBenefit? = nil) throws {
        if let benefit { try benefit.validate() }
        let customRules = payrollTemplates.library.active.map { $0.region == region && $0.policy.id == policy.id && $0.calculationMode == "rules" } ?? false
        if region != .china && !customRules { _ = try InternationalPayrollCalculator().estimate(input: input, policy: policy) }
        let previous = workCalendar
        let previousKind = regional.selectedPolicy.effectiveEmploymentKind
        try regional.save(region: region, input: input, policy: policy, timeZoneID: timeZoneID)
        if let benefit { try regional.saveBenefit(benefit) }
        tracking.updateCalendar(workCalendar)
        func wallTime(_ value: Date) -> Date {
            workCalendar.date(bySettingHour: previous.component(.hour, from: value), minute: previous.component(.minute, from: value), second: 0, of: Date()) ?? value
        }
        schedule.startTime = wallTime(schedule.startTime); schedule.endTime = wallTime(schedule.endTime)
        try RepositoryManager.shared.workScheduleRepository.save(schedule, key: "current")
        if policy.effectiveEmploymentKind == .domesticWorker && previousKind != .domesticWorker {
            rhythm.enabled = false; rhythm.cycleDays = nil; rhythm.observesPublicHolidays = false
            schedule.workdays = Set(Weekday.allCases.filter { $0 != .sunday })
            overtimeMultiplier = 1
            try RepositoryManager.shared.workScheduleRepository.save(schedule, key: "current")
            UserDataStore.shared.set(try JSONEncoder().encode(rhythm), forKey: "dayperkWorkRhythm")
            UserDataStore.shared.set(overtimeMultiplier, forKey: "dayperkOvertimeMultiplier")
        }
        currency.setCurrency(region == .china ? (SupportedCurrency(rawValue: profile.currency) ?? .cny) : (SupportedCurrency(rawValue: policy.currency) ?? .usd))
        refreshPayroll()
    }

    var configuration: DayPerkConfiguration {
        DayPerkConfiguration(baseSalary: baseSalary, housingAllowance: housingAllowance,
                             workdaysPerMonth: profile.workdaysPerMonth, startTime: schedule.startTime, endTime: schedule.endTime,
                             weekdays: schedule.workdays, overtimeMultiplier: overtimeMultiplier, dateOverrides: usesChinaPayroll ? dateOverrides : regional.manualOverrides,
                             currency: currency.currentCurrency, payroll: payroll.configuration, followsCurrentMonth: payroll.followsCurrentMonth, dailyBreakMinutes: dailyBreakMinutes, breakMode: breakMode, breakPeriods: breakPeriods, linkCaffeine: linkCaffeine, overtimeDates: overtimeDates, includeHousingFundInRate: includeHousingFundInRate, includeHousingFundInEstimate: includeHousingFundInEstimate, dayStartMinute: dayStartMinute, payday: payday, automation: automation, rhythm: rhythm, timeZoneID: regional.timeZoneID, overtimePayRule: overtimePayRule)
    }

    var businessPlan: WorkPlan {
        var plan = tracking.plan
        plan.dayStartMinute = dayStartMinute
        plan.rhythm = rhythm
        plan.weekdays = Set(schedule.workdays.map { $0.calendarWeekday })
        plan.dateOverrides = effectiveOverrides
        let reference = configuration.referenceSchedule
        plan.startMinute = reference.startMinute; plan.endMinute = reference.endMinute
        plan.breakPeriods = reference.breakMode == .timeRanges ? reference.breaks : []
        plan.referenceSeconds = Double(reference.referenceMinutes * 60)
        plan.leaveDays = leaveDays
        plan.leaveGain = leaveGain
        plan.overtimeDates = overtimeDates
        return plan
    }

    var businessTodayKey: String {
        tracking.state.workdayKey(at: Date(), plan: businessPlan, calendar: workCalendar)
    }

    var businessDate: Date {
        let parts = businessTodayKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        return workCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    func workdays(year: Int, month: Int) -> Int {
        let key = year * 12 + month
        if let value = workdaysByMonth[key] { return value }
        let value = businessPlan.regularWorkdays(year: year, month: month, calendar: workCalendar)
        workdaysByMonth[key] = value
        return value
    }

    func dailyTimeValueRate(monthlyBasis: Double, for key: String) -> Double {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return 0 }
        let dailyIncome = monthlyBasis / Double(max(1, workdays(year: parts[0], month: parts[1])))
        return businessPlan.timeValueRate(dailyIncome: dailyIncome, for: key)
    }

    var currentMonthWorkdays: Int {
        workdays(year: workCalendar.component(.year, from: businessDate), month: workCalendar.component(.month, from: businessDate))
    }

    var paydayLabel: String {
        guard let date = payday.displayDate(on: Date(), plan: businessPlan, calendar: workCalendar) else { return "—" }
        return L10n.payday(date, calendar: workCalendar)
    }

    var today: WorkDayTotal {
        let key = businessTodayKey
        var value = tracking.state.days.first { $0.id == key } ?? WorkDayTotal(id: key)
        if value.settledAt == nil {
            value.overtimeSeconds = overtimeDates[key] != nil ? value.seconds : 0
            value.referenceSeconds = tracking.plan.referenceSeconds(for: key)
        }
        return value
    }

    var isTodaySettled: Bool { today.settledAt != nil }
    func balance(for day: WorkDayTotal, income: Double? = nil) -> Double {
        (leaveSummary(for: day.id).excludesWholeDay ? 0 : (income ?? expectedIncome(for: day))) - day.earned
    }
    var settledBalance: Double { balance(for: today) }
    func settledBalanceTitle(for settledBalance: Double) -> String {
        if settledBalance > 0.005 { return L10n.text("ui.today_you_gained.8a4293b8") }
        if settledBalance < -0.005 { return L10n.text("ui.unpaid_overtime_cost_you.7f80cfcd") }
        return L10n.text("ui.all_square_today.0635f05c")
    }
    func finishToday() {
        endPaydayCelebration()
        let wasSettled = isTodaySettled
        let menuAmountWasVisible = !access.hideAfterClockOut
        tracking.finishToday { self.calculatedExpectedIncome(for: $0) }
        if !wasSettled, isTodaySettled { privacy.didClockOut() }
        refreshPayroll()
        refreshRewardGoals(clockOut: true)
        guard !wasSettled, isTodaySettled, settledBalance > 0.005, !privacy.isPrivacyModeEnabled, !access.isDataLocked else { return }
        endClockOutCelebration()
        let celebration = ClockOutCelebrationState(started: Date(), menuAmountWasVisible: menuAmountWasVisible)
        clockOutCelebration = celebration
        let timer = Timer(fire: celebration.endsAt, interval: 0, repeats: false) { [weak self] _ in
            guard self?.clockOutCelebration?.started == celebration.started else { return }
            self?.endClockOutCelebration()
        }
        clockOutCelebrationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func endClockOutCelebration() {
        guard clockOutCelebration != nil else { return }
        clockOutCelebrationTimer?.invalidate(); clockOutCelebrationTimer = nil
        clockOutCelebration = nil
    }

    private func beginPaydayCelebration(at now: Date) {
        guard !access.isDataLocked, !privacy.isPrivacyModeEnabled,
              payday.includes(now, plan: businessPlan, calendar: workCalendar) else { return }
        endClockOutCelebration()
        endPaydayCelebration()
        let celebration = PaydayCelebrationState()
        paydayCelebration = celebration

        schedulePaydayEnd(id: celebration.id, after: 15)
    }

    func paydayAnimationDidStart(id: UUID) {
        guard var celebration = paydayCelebration, celebration.id == id, celebration.started == nil else { return }
        celebration.started = Date()
        paydayCelebration = celebration
        schedulePaydayEnd(id: id, after: PaydayCelebrationState.duration + 0.2)
    }

    private func schedulePaydayEnd(id: UUID, after interval: TimeInterval) {
        paydayCelebrationTimer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in self?.endPaydayCelebration(id: id) }
        paydayCelebrationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func endPaydayCelebration(id: UUID? = nil) {
        guard id == nil || paydayCelebration?.id == id else { return }
        paydayCelebrationTimer?.invalidate(); paydayCelebrationTimer = nil
        paydayCelebration = nil
    }

    var monthEarned: Double {
        let prefix = String(businessTodayKey.prefix(7))
        return reportRecords.filter { $0.id.hasPrefix(prefix) }.reduce(0) { $0 + $1.earned }
    }

    var currentTimeValueMultiplier: Double {
        let day = today
        if day.settledAt != nil {
            guard (day.currencyCode ?? "CNY") == activeCurrencyCode, day.timeValueSeconds != nil else { return 1 }
            if day.seconds > 0 { return day.effectiveTimeValueSeconds / day.seconds }
            guard let multiplier = day.overtimeMultiplier, multiplier.isFinite, multiplier > 0 else { return 1 }
            return multiplier
        }
        return tracking.plan.timeValueMultiplier(for: day.id)
    }

    var minuteRate: Double {
        let day = today
        let rate = day.settledAt != nil ? day.ratePerSecond ?? tracking.plan.ratePerSecond
            : tracking.plan.dayRates[day.id] ?? tracking.plan.ratePerSecond
        return rate * currentTimeValueMultiplier * 60
    }

    func updateWorkdayOverrides(_ value: [String: Bool]) {
        if !usesChinaPayroll {
            regional.updateOverrides(value); refreshPayroll(); return
        }
        dateOverrides = value
        UserDataStore.shared.set(try? JSONEncoder().encode(value), forKey: "dayperkWorkdayOverrides")
        refreshPayroll()
    }

    func expectedWorkSeconds(for day: WorkDayTotal) -> Double {
        tracking.plan.expectedWorkSeconds(for: day, calendar: workCalendar,
            preservingExisting: day.id < businessTodayKey || day.settledAt != nil)
    }

    func expectedIncome(for day: WorkDayTotal) -> Double {
        if day.id < businessTodayKey || day.settledAt != nil, let frozen = day.expectedIncome {
            return frozen
        }
        guard (day.currencyCode ?? activeCurrencyCode) == activeCurrencyCode else { return 0 }
        return calculatedExpectedIncome(for: day)
    }

    private func calculatedExpectedIncome(for day: WorkDayTotal, refreshHistory: Bool = false) -> Double {
        let parts = day.id.split(separator: "-").compactMap { Int($0) }
        let calendar = workCalendar
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return 0 }
        if !usesChinaPayroll { return regionalExpectedIncome(for: day) }
        var c = payroll.configuration
        c.taxYear = parts[0]; c.taxMonth = parts[1]
        let extras = overtimeIncomeByMonth(year: parts[0], refreshHistory: refreshHistory, excludingDay: day.id)
        c.estimatedExtraIncomeByMonth = extras
        let baseline = chinaTimeValueBasis(configuration: c, multiplier: businessPlan.overtimeDateMultiplier(for: day.id), isOvertime: overtimeDates[day.id] != nil, for: day.id).total
        let boundary = calendar.date(byAdding: .minute, value: dayStartMinute, to: date) ?? date
        let days = max(1, workdays(year: parts[0], month: parts[1]))

        let hasReferenceBudget = businessPlan.isRegularWorkday(boundary, calendar: calendar) || overtimeDates[day.id] != nil
        let income = hasReferenceBudget && days > 0 ? baseline / Double(days) * (activeLeave(for: day.id)?.payableFraction ?? 1) : 0
        return PayrollCalculator.money(income)
    }

    var isWorkday: Bool {
        overtimeDates[businessTodayKey] != nil || tracking.plan.isScheduledWorkday(businessDate, calendar: workCalendar)
    }

    var canClockOut: Bool {
        isWorkday && tracking.plan.referenceSeconds(for: businessTodayKey) > 0
    }

    var hasReachedShiftEnd: Bool {
        guard let end = tracking.plan.scheduledInterval(for: businessTodayKey, calendar: workCalendar)?.end else { return false }
        return Date() >= end
    }

    var isOvertime: Bool {
        guard tracking.state.isWorking else { return false }
        return overtimeDates[businessTodayKey] != nil
    }

    var hasExceededReferenceHours: Bool {
        today.unpaidOvertimeSeconds > 0
    }

    var hasSecuredDepartureSurplus: Bool {
        tracking.state.securedSurplusDay == businessTodayKey
    }

    var hasStartedWorkToday: Bool {
        tracking.state.hasStartedWork(on: businessTodayKey)
    }

    var caffeineRuleExplanation: String {
        func status(_ title: String, _ on: Bool) -> String { L10n.text(title) + ": " + L10n.text(on ? L10n.text("ui.on.8da97ddd") : L10n.text("ui.off.3fd47edc")) }
        return [status(L10n.text("ui.start_tracking_when_caffeine_turns.e1db1756"), linkCaffeine && automation.caffeineStartsWork),
                status(L10n.text("ui.extend_the_linking_window_by_thirty.b4c8c769"), automation.caffeineBuffer),
                status(L10n.text("ui.pause_when_caffeine_turns_off_outsi.fd0e9bc5"), linkCaffeine && automation.caffeineStopsWork),
                L10n.text("ui.link_only_on_workdays_or_registered.b8e2acbb"),
                L10n.text("ui.disable_each_rule_in_work_linking_m.2cf23190")].joined(separator: "\n")
    }

    var trackingRuleExplanation: String {
        func status(_ title: String, _ on: Bool) -> String { L10n.text(title) + ": " + L10n.text(on ? L10n.text("ui.on.8da97ddd") : L10n.text("ui.off.3fd47edc")) }
        return [status(L10n.text("ui.discard_sessions_stopped_within_ten.2cfa4ab1"), automation.discardShortSessions),
                status(L10n.text("ui.count_pauses_resumed_within_ten_sec.e8e13e4d"), automation.bridgeShortPauses),
                L10n.format("automation.seconds_summary", String(Int(automation.protectionInterval))),
                status(L10n.text("ui.pause_on_screen_lock_display_sleep.f3dedfeb"), automation.pauseOnSystemLock),
                L10n.text("ui.an_interruption_longer_than_five_se.1e22a9c9"),
                L10n.text("ui.set_each_rule_in_work_linking_data.35bfcb06")].joined(separator: "\n")
    }

    private func displayMoney(_ value: Double) -> String {
        privacy.isPrivacyModeEnabled ? "•••" : currency.formatAmount(value)
    }

    var currentTimeValueBasis: TimeValueBasis {
        let multiplier = businessPlan.overtimeDateMultiplier(for: businessTodayKey)
        let overtime = overtimeDates[businessTodayKey] != nil
        if !usesChinaPayroll {
            return (try? regionalTimeValueBasis(multiplier: multiplier, isOvertime: overtime))
                ?? TimeValueBasis(ordinary: regionalBasis(), referenceWorkdays: currentMonthWorkdays, isOvertime: overtime)
        }
        var config = payroll.configuration
        config.taxYear = workCalendar.component(.year, from: businessDate)
        config.taxMonth = workCalendar.component(.month, from: businessDate)
        config.estimatedExtraIncomeByMonth = overtimeIncomeByMonth(year: config.taxYear, excludingDay: businessTodayKey)
        return chinaTimeValueBasis(configuration: config, multiplier: multiplier, isOvertime: overtime, for: businessTodayKey)
    }

    private func rateOvertimeHighlight(for basis: TimeValueBasis) -> String? {
        guard basis.isOvertime else { return nil }
        return "\(displayMoney(basis.overtimeNet))（\(L10n.text("time_value.overtime_equivalent"))）"
    }

    var rateOvertimeHighlight: String? { rateOvertimeHighlight(for: currentTimeValueBasis) }

    var rateExplanation: String {
        let basis = currentTimeValueBasis
        let hours = (Double(configuration.referenceMinutes(for: businessTodayKey)) / 60)
            .formatted(.number.locale(LocalizationManager.shared.currentLocale))
        let ordinary = "\(displayMoney(basis.ordinary)) ÷ \(currentMonthWorkdays) \(L10n.text("ui.days.49da61ce"))"
        let numerator = basis.isOvertime ? (rateOvertimeHighlight(for: basis) ?? displayMoney(0)) : ordinary
        return "\(numerator) ÷ \(hours)h ÷ 60\n= \(L10n.format("ui.1.aee4ea58", displayMoney(minuteRate)))"
    }

    var workHoursExplanation: WorkHoursExplanation {
        let shift = rhythm.schedule(for: businessTodayKey, fallback: configuration.referenceSchedule)
        let hours = Double(shift.referenceMinutes) / 60
        let rest = Double(shift.restMinutes) / 60
        func time(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
        let period = "\(time(shift.startMinute))–\(time(shift.endMinute))" + (shift.endMinute < shift.startMinute ? " (+1)" : "")
        let rows = [
            HelpFormulaRow(amount: period, label: L10n.text("ui.work_schedule.3d026629")),
            HelpFormulaRow(amount: L10n.format("ui.1.9229f247", String(describing: (hours + rest).formatted(.number.locale(LocalizationManager.shared.currentLocale)))), label: L10n.text("ui.schedule_duration.08e399ee")),
            HelpFormulaRow(amount: L10n.format("ui.1.3c2b25ef", String(describing: rest.formatted(.number.locale(LocalizationManager.shared.currentLocale)))), label: L10n.text("ui.break_duration.1a83afa6")),
            HelpFormulaRow(amount: L10n.format("ui.1.798f3920", String(describing: hours.formatted(.number.locale(LocalizationManager.shared.currentLocale)))), label: L10n.text("ui.daily_reference_hours.c7992324"), isTotal: true),
        ]
        return WorkHoursExplanation(title: L10n.format("ui.1.745f4ea0", String(describing: hours.formatted(.number.locale(LocalizationManager.shared.currentLocale)))),
                                    detail: L10n.format("ui.1_2_3_4.6f872eb4", String(describing: period), String(describing: (hours + rest).formatted(.number.locale(LocalizationManager.shared.currentLocale))), String(describing: rest.formatted(.number.locale(LocalizationManager.shared.currentLocale))), String(describing: hours.formatted(.number.locale(LocalizationManager.shared.currentLocale)))), rows: rows)
    }

    func updateRateOptions(annualBonus: Bool? = nil, deduct: Bool? = nil) {
        var c = configuration
        if let annualBonus {
            c.payroll.includeAnnualBonus = annualBonus
        }
        if let deduct {
            c.payroll.isEnabled = deduct
        }
        do {
            try Self.validate(c, requiresChinaPayroll: usesChinaPayroll)
            payroll.includeAnnualBonus = c.payroll.includeAnnualBonus
            payroll.isEnabled = c.payroll.isEnabled
            actionError = nil
            refreshPayroll()
        } catch { actionError = error.localizedDescription }
    }

    var salaryFormulaRows: [HelpFormulaRow] {
        if activePayrollTemplate?.program.rules.isEmpty == false,
           let adjusted = try? ruleAdjustedAmounts(gross: breakdown.grossMonthlyIncome, net: breakdown.netMonthlyIncome, basis: breakdown.netMonthlyIncome) {
            return [HelpFormulaRow(amount: displayMoney(breakdown.netMonthlyIncome), label: L10n.text("rules.base_estimate"))]
                + adjusted.rows.filter { $0.0.role != .value }.map { HelpFormulaRow(amount: displayMoney(NSDecimalNumber(decimal: $0.1).doubleValue), label: $0.0.name, isUserProvidedLabel: true) }
                + [HelpFormulaRow(amount: displayMoney(adjusted.cash + benefitForEstimate), label: L10n.text("benefits.take_home_total"), isTotal: true)]
        }
        func extraRows(net: Double) -> [HelpFormulaRow] {
            guard !estimateBenefits.isEmpty else { return [] }
            return estimateBenefits.map { HelpFormulaRow(amount: "+ " + displayMoney($0.monthlyAmount),
                label: $0.displayName, isUserProvidedLabel: !$0.usesHousingFundAmount || !$0.name.isEmpty) }
                + [HelpFormulaRow(amount: "= " + displayMoney(net + benefitForEstimate),
                    label: L10n.text("benefits.take_home_total"), isTotal: true)]
        }
        if !usesChinaPayroll, let value = regionalEstimate {
            return [HelpFormulaRow(amount: displayMoney(value.annualGross / 12), label: L10n.text("ui.annual_gross_pay_12.681b2885"))]
                + value.frozenLines.filter { $0.employee > 0 }.map { HelpFormulaRow(amount: "− " + displayMoney($0.employee / 12), label: L10n.text($0.name)) }
                + value.taxes.filter { $0.amount > 0 }.map { HelpFormulaRow(amount: "− " + displayMoney($0.amount / 12), label: L10n.text($0.name) + ($0.withheld ? "" : " · " + L10n.text("payroll.tax_set_aside"))) }
                + [
                   HelpFormulaRow(amount: "= " + displayMoney(value.cashNet / 12), label: L10n.text("ui.estimated_monthly_net.5949c66d"), isTotal: true)]
                + extraRows(net: value.cashNet / 12)
        }
        let b = breakdown
        let current = payroll.records.first { $0.isSalary && $0.year == payroll.configuration.taxYear && $0.month == payroll.configuration.taxMonth }
        let social = current?.personalSocialInsurance ?? b.employeeSocialInsurance
        let fund = current?.personalHousingFund ?? b.housingFund
        var rows: [HelpFormulaRow] = []
        if abs(b.grossMonthlyIncome - b.overtimeGross - profile.monthlySalary) < 0.01 {
            rows.append(HelpFormulaRow(amount: displayMoney(baseSalary), label: L10n.text("ui.base_salary.91910663")))
            rows.append(HelpFormulaRow(amount: "+ " + displayMoney(housingAllowance), label: L10n.text("ui.housing_allowances.4892caa0")))
        } else {
            rows.append(HelpFormulaRow(amount: displayMoney(b.grossMonthlyIncome), label: L10n.text("ui.reported_income_this_month.71276348")))
        }
        if b.overtimeGross > 0 {
            rows.append(HelpFormulaRow(amount: "+ " + displayMoney(b.overtimeGross), label: L10n.text("ui.estimated_overtime_pay.35b587aa")))
        }
        if let current {
            if let social = current.personalSocialInsurance, let fund = current.personalHousingFund,
               abs(social + fund - current.employeeDeductions) < 0.01
            {
                rows.append(HelpFormulaRow(amount: "− " + displayMoney(social), label: L10n.text("ui.employee_social_insurance.1599ba3b")))
                rows.append(HelpFormulaRow(amount: "− " + displayMoney(fund), label: L10n.text("ui.employee_housing_fund.a018d750")))
            } else {
                rows.append(HelpFormulaRow(amount: "− " + displayMoney(current.employeeDeductions), label: L10n.text("ui.recorded_employee_contributions.be7cffad")))
            }
        } else {
            rows.append(HelpFormulaRow(amount: "− " + displayMoney(social), label: L10n.text("ui.employee_social_insurance.1599ba3b")))
            rows.append(HelpFormulaRow(amount: "− " + displayMoney(fund), label: L10n.text("ui.employee_housing_fund.a018d750")))
        }
        rows.append(HelpFormulaRow(amount: "− " + displayMoney(b.individualIncomeTax), label: L10n.text("ui.salary_tax_this_month.60d9b798")))
        rows.append(HelpFormulaRow(amount: "= " + displayMoney(b.netMonthlyIncome), label: L10n.text("ui.take_home_salary.841816fd"), isTotal: true))
        rows += extraRows(net: b.netMonthlyIncome)
        return rows
    }

    var salaryExplanation: String {
        L10n.text("ui.monthly_take_home_estimate_after_ta.6e02423e") + salaryFormulaRows.map { "\($0.amount)  \($0.label)" }.joined(separator: "\n") + L10n.text("ui.social_insurance_is_estimated_check.b072b958")
    }

    static func validate(_ c: DayPerkConfiguration, requiresChinaPayroll: Bool = true) throws {
        try c.overtimePayRule.validate()
        try c.rhythm.validate()
        try c.automation.validate()
        let numbers = [c.baseSalary, c.housingAllowance, c.overtimeMultiplier, c.payroll.contributionBase,
                       c.payroll.housingFundBase, c.payroll.housingFundRate, c.payroll.monthlySpecialAdditionalDeduction,
                       c.payroll.annualBonusBase, c.payroll.annualBonusMonths, c.payroll.policy.pensionRate,
                       c.payroll.policy.medicalRate, c.payroll.policy.unemploymentRate, c.payroll.policy.socialBaseMinimum,
                       c.payroll.policy.socialBaseMaximum, c.payroll.policy.housingBaseMinimum,
                       c.payroll.policy.housingBaseMaximum, c.payroll.policy.employerHousingFundRate]
            + [c.payroll.policy.medicalBaseMinimum, c.payroll.policy.medicalBaseMaximum, c.payroll.policy.unemploymentBaseMinimum, c.payroll.policy.unemploymentBaseMaximum, c.payroll.policy.personalMedicalFixed, c.payroll.policy.supplementaryFundRate, c.payroll.policy.employerSupplementaryFundRate, c.payroll.policy.employerPensionRate, c.payroll.policy.employerMedicalRate, c.payroll.policy.employerUnemploymentRate, c.payroll.policy.employerMaternityRate, c.payroll.policy.employerInjuryRate].compactMap { $0 }
        guard numbers.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1_000_000_000 }) else {
            throw DayPerkInputError(message: L10n.text("ui.amounts_and_rates_must_be_valid_non.9df198ca"))
        }
        guard (!requiresChinaPayroll || c.baseSalary + c.housingAllowance > 0), (1 ... 31).contains(c.workdaysPerMonth), !c.weekdays.isEmpty else {
            throw DayPerkInputError(message: L10n.text("ui.enter_positive_monthly_income_1_31.a6dd3f06"))
        }
        guard (1 ... 31).contains(c.payday.day) else { throw DayPerkInputError(message: L10n.text("ui.payday_must_be_between_1_and_31.8f5500a2")) }
        guard (0 ..< 1440).contains(c.dayStartMinute) else { throw DayPerkInputError(message: L10n.text("ui.invalid_day_start_time.8bbecfb3")) }
        try c.referenceSchedule.validate()
        guard c.dailyBreakMinutes >= 0, c.workMinutesPerDay > 0 else {
            throw DayPerkInputError(message: L10n.text("ui.reference_breaks_must_be_shorter_th.3fda3da0"))
        }
        guard c.overtimeDates.values.allSatisfy(OvertimeRateInput.isValid) else { throw DayPerkInputError(message: L10n.text("ui.overtime_multipliers_must_be_greate.c2b4b41e")) }
        let p = c.payroll.policy
        guard p.socialBaseMinimum <= p.socialBaseMaximum, p.housingBaseMinimum <= p.housingBaseMaximum else {
            throw DayPerkInputError(message: L10n.text("ui.the_minimum_contribution_base_canno.fe3381e2"))
        }
        guard (p.medicalBaseMinimum ?? p.socialBaseMinimum) <= (p.medicalBaseMaximum ?? p.socialBaseMaximum),
              (p.unemploymentBaseMinimum ?? p.socialBaseMinimum) <= (p.unemploymentBaseMaximum ?? p.socialBaseMaximum)
        else {
            throw DayPerkInputError(message: L10n.text("ui.medical_and_unemployment_minimum_ba.5d4300d1"))
        }
        guard c.payroll.housingFundRate + (p.supplementaryFundRate ?? 0) <= 1.000000001, p.employerHousingFundRate + (p.employerSupplementaryFundRate ?? 0) <= 1.000000001 else {
            throw DayPerkInputError(message: L10n.text("ui.total_employee_or_employer_housing.24c2a57b"))
        }
        guard ([p.pensionRate, p.medicalRate, p.unemploymentRate, p.employerHousingFundRate, c.payroll.housingFundRate] + [p.employerPensionRate, p.employerMedicalRate, p.employerUnemploymentRate, p.employerMaternityRate, p.employerInjuryRate].compactMap { $0 }).allSatisfy({ $0 <= 1 }),
              c.payroll.annualBonusMonths <= 24, OvertimeRateInput.isValid(c.overtimeMultiplier)
        else {
            throw DayPerkInputError(message: L10n.text("ui.rates_must_be_0_100_bonuses_at_most.37f50862"))
        }
        guard (1 ... 12).contains(c.payroll.taxMonth), (1 ... 12).contains(c.payroll.employmentStartMonth), (2020 ... 2100).contains(c.payroll.taxYear), (2020 ... 2100).contains(c.payroll.employmentStartYear ?? c.payroll.taxYear) else {
            throw DayPerkInputError(message: L10n.text("ui.check_the_tax_year_and_month.229ba88b"))
        }
        guard c.payroll.annualBonusStartDate.timeIntervalSince1970.isFinite,
              (1900 ... 2100).contains(Calendar(identifier: .gregorian).component(.year, from: c.payroll.annualBonusStartDate)) else {
            throw DayPerkInputError(message: L10n.text("ui.enter_a_valid_hire_date_for_bonus_p.a008c8cd"))
        }
        if c.payroll.isEnabled && requiresChinaPayroll {
            let code = c.currency == .system ? MoneyDisplaySettings.shared.systemCurrency : c.currency
            guard code == .cny else { throw DayPerkInputError(message: L10n.text("ui.chinese_payroll_estimates_require_c.0720a0f3")) }
        }
    }

    func saveBenefits(_ values: [WithdrawableBenefit], region: PayrollRegion, currency: String) throws {
        try regional.saveBenefits(values, region: region, currency: currency)
        if region == regional.region && currency == activeCurrencyCode { refreshPayroll(updateCurrentDay: true) }
        objectWillChange.send()
    }

    func saveScheduleRules(_ rules: [WorkScheduleRule]?) throws {
        var next = rhythm; next.scheduleRules = rules
        next.startNewRules(comparedTo: rhythm, on: WorkPlan.dayKey(Date(), calendar: workCalendar))
        guard rhythm != next else { return }
        try next.validate()
        try UserDataStore.shared.persist(["dayperkWorkRhythm": JSONEncoder().encode(next)])
        rhythm = next
        refreshPayroll(updateCurrentDay: true)
    }

    @discardableResult func correctWorkSchedules(from: Date, through: Date, schedule: DayWorkSchedule? = nil, ruleID: UUID? = nil) throws -> Int {
        let rule = rhythm.scheduleRules?.first { $0.id == ruleID }
        guard (ruleID == nil && schedule != nil) || (ruleID != nil && rule != nil && schedule == nil) else {
            throw DayPerkInputError(message: L10n.text("correction.select_rule"))
        }
        let selected = try WorkDataCorrection.dates(from: from, through: through,
            asOf: businessPlan.businessDayStart(for: Date(), calendar: workCalendar),
            plan: businessPlan, calendar: workCalendar, rule: rule)
        guard !selected.isEmpty, let shift = schedule ?? rule?.schedule else {
            throw DayPerkInputError(message: L10n.text("correction.no_matches"))
        }
        try shift.validate()
        var nextRhythm = rhythm
        var daySchedules = nextRhythm.daySchedules ?? [:]
        for key in selected { daySchedules[key] = shift }
        nextRhythm.daySchedules = daySchedules
        try nextRhythm.validate()
        var nextPlan = businessPlan
        nextPlan.rhythm = nextRhythm
        for day in tracking.state.days where selected.contains(day.id) && (day.currencyCode ?? "CNY") == activeCurrencyCode {
            let expected = day.expectedIncome ?? calculatedExpectedIncome(for: day)
            let payable = activeLeave(for: day.id)?.payableFraction ?? 1
            let oldFullSeconds = activeLeave(for: day.id) == nil ? (day.referenceSeconds ?? businessPlan.scheduledReferenceSeconds(for: day.id)) : businessPlan.leaveSummary(for: day.id).rateSeconds
            let weightedMultiplier = day.seconds > 0 ? day.effectiveTimeValueSeconds / day.seconds : 1
            let dailyBasis = day.ratePerSecond.map { $0 * oldFullSeconds * (nextPlan.ratesIncludeOvertime ? weightedMultiplier : 1) }
                ?? (payable > 0 && weightedMultiplier > 0 ? expected / payable / (nextPlan.ratesIncludeOvertime ? 1 : weightedMultiplier) : 0)
            let usesHourlyOvertime = overtimeDates[day.id] != nil && overtimePayRule.basis != .monthlyWorkdays
            nextPlan.dayRates[day.id] = usesHourlyOvertime ? (day.ratePerSecond ?? 0) : nextPlan.timeValueRate(dailyIncome: dailyBasis, for: day.id)
            nextPlan.expectedIncomes[day.id] = usesHourlyOvertime && oldFullSeconds > 0
                ? expected * Double(shift.referenceMinutes * 60) / oldFullSeconds : expected
            nextPlan.dayGrossRates[day.id] = overtimePayRule.basis == .monthlyWorkdays
                ? (day.grossRatePerSecond ?? 0) * oldFullSeconds / Double(shift.referenceMinutes * 60)
                : (day.grossRatePerSecond ?? overtimeBaseRate(for: day.id))
        }
        try tracking.correctSchedules(nextPlan, days: Set(selected), preferences: ["dayperkWorkRhythm": JSONEncoder().encode(nextRhythm)])
        rhythm = nextRhythm
        refreshPayroll(updateCurrentDay: selected.contains(businessTodayKey))
        return selected.count
    }

    private func correctionPricingPlan(for key: String) -> WorkPlan {
        var plan = tracking.plan
        guard !tracking.state.days.contains(where: { $0.id == key }) else { return plan }
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return plan }
        let basis: Double
        if usesChinaPayroll {
            var config = payroll.configuration
            config.taxYear = parts[0]; config.taxMonth = parts[1]
            config.estimatedExtraIncomeByMonth = overtimeIncomeByMonth(year: parts[0], excludingDay: key)
            basis = chinaTimeValueBasis(configuration: config, multiplier: businessPlan.overtimeDateMultiplier(for: key), isOvertime: overtimeDates[key] != nil, for: key).total
        } else { basis = (try? regionalTimeValueBasis(multiplier: businessPlan.overtimeDateMultiplier(for: key), isOvertime: overtimeDates[key] != nil, for: key))?.total ?? (overtimeDates[key] == nil ? regionalBasis() : 0) }
        plan.ratesIncludeOvertime = true
        plan.dayRates[key] = dailyTimeValueRate(monthlyBasis: basis, for: key)
        plan.dayGrossRates[key] = overtimeBaseRate(for: key)
        plan.expectedIncomes[key] = calculatedExpectedIncome(for: WorkDayTotal(id: key))
        return plan
    }
    func previewWorkCorrection(_ key: String, seconds: Double) -> WorkDayTotal {
        tracking.previewCorrection(key, seconds: seconds, using: correctionPricingPlan(for: key))
    }
    func correctWorkTime(_ key: String, seconds: Double) throws {
        try tracking.correctDay(key, seconds: seconds, using: correctionPricingPlan(for: key))
        refreshPayroll()
    }

    func saveWorkConfiguration(_ settings: DayPerkConfiguration) throws {
        var c = configuration
        c.payday = settings.payday
        c.startTime = settings.startTime; c.endTime = settings.endTime
        c.weekdays = settings.weekdays; c.rhythm = settings.rhythm
        c.dayStartMinute = settings.dayStartMinute
        c.breakMode = settings.breakMode; c.breakPeriods = settings.breakPeriods
        c.dailyBreakMinutes = settings.dailyBreakMinutes
        c.overtimeMultiplier = settings.overtimeMultiplier
        c.overtimePayRule = settings.overtimePayRule
        try Self.validate(c, requiresChinaPayroll: false)
        var nextRhythm = c.rhythm
        nextRhythm.startNewRules(comparedTo: rhythm, on: WorkPlan.dayKey(Date(), calendar: workCalendar))
        let nextSchedule = ReferenceSchedule(startTime: c.startTime, endTime: c.endTime, workdays: c.weekdays)

        try UserDataStore.shared.persist([
            "workSchedule_current": JSONEncoder().encode(nextSchedule),
            "dayperkWorkRhythm": JSONEncoder().encode(nextRhythm),
            "dayperkPaydayRule": JSONEncoder().encode(c.payday),
            "dayperkBreakMode": c.breakMode.rawValue,
            "dayperkBreakPeriods": JSONEncoder().encode(c.breakPeriods),
            "dayperkDailyBreakMinutes": c.dailyBreakMinutes,
            "dayperkDayStartMinute": c.dayStartMinute,
            "dayperkOvertimeMultiplier": c.overtimeMultiplier,
            OvertimePayRule.storageKey: overtimeRulesData(saving: c.overtimePayRule, currency: activeCurrencyCode),
        ])
        schedule = nextSchedule; rhythm = nextRhythm; payday = c.payday
        breakMode = c.breakMode; breakPeriods = c.breakPeriods
        dailyBreakMinutes = c.dailyBreakMinutes; dayStartMinute = c.dayStartMinute
        overtimeMultiplier = c.overtimeMultiplier
        refreshPayroll(updateCurrentDay: true)
    }

    func saveConfiguration(_ c: DayPerkConfiguration) throws {
        try Self.validate(c, requiresChinaPayroll: usesChinaPayroll)
        let savedOvertimeRules = try overtimeRulesData(saving: c.overtimePayRule, currency: usesChinaPayroll ? c.currency.rawValue : activeCurrencyCode)
        var nextRhythm = c.rhythm
        nextRhythm.startNewRules(comparedTo: rhythm, on: WorkPlan.dayKey(Date(), calendar: workCalendar))
        tracking.updatePlan(tracking.plan)
        var newProfile = profile
        newProfile.monthlySalary = c.baseSalary + c.housingAllowance
        newProfile.workdaysPerMonth = c.workdaysPerMonth
        newProfile.currency = usesChinaPayroll ? c.currency.rawValue : profile.currency
        newProfile.updatedAt = Date()
        let newSchedule = ReferenceSchedule(startTime: c.startTime, endTime: c.endTime, workdays: c.weekdays)
        try UserDataStore.shared.performAtomicUpdate({
            try RepositoryManager.shared.userProfileRepository.save(newProfile, key: "current")
            try RepositoryManager.shared.workScheduleRepository.save(newSchedule, key: "current")
            try UserDataStore.shared.set(savedOvertimeRules, forKey: OvertimePayRule.storageKey)
            profile = newProfile
            schedule = newSchedule
            baseSalary = c.baseSalary
            housingAllowance = c.housingAllowance
            includeHousingFundInRate = c.includeHousingFundInRate
            includeHousingFundInEstimate = c.includeHousingFundInEstimate
            UserDataStore.shared.set(includeHousingFundInRate, forKey: "includeHousingFundInRate")
            UserDataStore.shared.set(includeHousingFundInEstimate, forKey: "includeHousingFundInEstimate")
            breakMode = c.breakMode; breakPeriods = c.breakPeriods; linkCaffeine = c.linkCaffeine; overtimeDates = c.overtimeDates
            UserDataStore.shared.set(breakMode.rawValue, forKey: "dayperkBreakMode")
            try UserDataStore.shared.set(JSONEncoder().encode(breakPeriods), forKey: "dayperkBreakPeriods")
            UserDataStore.shared.set(linkCaffeine, forKey: "dayperkLinkCaffeine")
            rhythm = nextRhythm
            try UserDataStore.shared.set(JSONEncoder().encode(rhythm), forKey: "dayperkWorkRhythm")
            automation = c.automation
            try UserDataStore.shared.set(JSONEncoder().encode(automation), forKey: "dayperkAutomationRules")
            try UserDataStore.shared.set(JSONEncoder().encode(overtimeDates), forKey: "dayperkOvertimeDates")
            payday = c.payday
            try UserDataStore.shared.set(JSONEncoder().encode(payday), forKey: "dayperkPaydayRule")
            dayStartMinute = c.dayStartMinute
            UserDataStore.shared.set(dayStartMinute, forKey: "dayperkDayStartMinute")
            dailyBreakMinutes = c.dailyBreakMinutes
            UserDataStore.shared.set(dailyBreakMinutes, forKey: "dayperkDailyBreakMinutes")
            overtimeMultiplier = c.overtimeMultiplier
            if usesChinaPayroll {
                dateOverrides = ChinaHolidayCalendar.merging(ChinaHolidayCalendar.bundledPlans(), into: c.dateOverrides, imported: [:]).overrides
            } else { regional.updateOverrides(c.dateOverrides) }
            UserDataStore.shared.set(baseSalary, forKey: "dayperkBaseSalary")
            UserDataStore.shared.set(overtimeMultiplier, forKey: "dayperkOvertimeMultiplier")
            if usesChinaPayroll { try UserDataStore.shared.set(JSONEncoder().encode(dateOverrides), forKey: "dayperkWorkdayOverrides") }
            payroll.isEnabled = c.payroll.isEnabled
            payroll.contributionBase = c.payroll.contributionBase
            payroll.housingFundBase = c.payroll.housingFundBase
            payroll.housingFundRate = c.payroll.housingFundRate
            payroll.monthlySpecialAdditionalDeduction = c.payroll.monthlySpecialAdditionalDeduction
            payroll.taxMonth = c.payroll.taxMonth
            payroll.taxYear = c.payroll.taxYear
            payroll.employmentStartMonth = c.payroll.employmentStartMonth
            payroll.employmentStartYear = c.payroll.employmentStartYear ?? c.payroll.taxYear
            payroll.includeAnnualBonus = c.payroll.includeAnnualBonus
            payroll.annualBonusBase = c.payroll.annualBonusBase
            payroll.annualBonusMonths = c.payroll.annualBonusMonths
            payroll.annualBonusTaxMethod = c.payroll.annualBonusTaxMethod
            payroll.prorateAnnualBonus = c.payroll.prorateAnnualBonus
            payroll.annualBonusStartDate = c.payroll.annualBonusStartDate
            payroll.policy = c.payroll.policy
            payroll.followsCurrentMonth = c.followsCurrentMonth
            if usesChinaPayroll { currency.setCurrency(c.currency) }
        }, rollback: {})
        refreshPayroll(updateCurrentDay: true)
    }

    func upsertRecord(_ record: PayrollIncomeRecord) throws {
        payroll.records = try Self.upserting(record, into: payroll.records)
        refreshPayroll()
    }

    static func upserting(_ record: PayrollIncomeRecord, into records: [PayrollIncomeRecord]) throws -> [PayrollIncomeRecord] {
        let amounts = [record.income, record.paidTax, record.employeeDeductions,
                       record.basicDeduction ?? 5000, record.specialAdditionalDeduction ?? 0,
                       record.personalSocialInsurance ?? 0, record.personalHousingFund ?? 0, record.employerHousingFund ?? 0, record.otherDeduction ?? 0]
        guard (2020 ... 2100).contains(record.year), (1 ... 12).contains(record.month),
              amounts.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1_000_000_000 }), record.paidTax <= record.income
        else {
            throw DayPerkInputError(message: L10n.text("ui.check_the_year_month_income_deducti.688150f9"))
        }
        if record.isSalary, records.contains(where: { $0.id != record.id && $0.isSalary && $0.year == record.year && $0.month == record.month }) {
            throw DayPerkInputError(message: L10n.text("ui.that_month_already_has_a_salary_rec.37bd11fe"))
        }
        var updated = records
        if let i = updated.firstIndex(where: { $0.id == record.id }) {
            updated[i] = record
        } else {
            updated.append(record)
        }
        return updated
    }

    private var taxRefreshSignature: String {
        let key = businessTodayKey
        let minutes = Int(tracking.state.days.reduce(0) { $0 + (overtimeDates[$1.id] != nil ? $1.seconds : $1.overtimeSeconds) } / 60)
        return "\(key)|\(WorkPlan.dayKey(Date(), calendar: workCalendar))|\(minutes)|\(tracking.state.isWorking)"
    }

    func overtimeIncomeByMonth(year: Int, refreshHistory: Bool = false, excludingDay: String? = nil) -> [Int: Double] {
        let cacheKey = year * 2 + (refreshHistory ? 1 : 0)
        if excludingDay == nil, let cached = overtimeTotalsDuringRefresh?[cacheKey] { return cached }
        let overtimePlan = WorkPlan(overtimeDates: overtimeDates)
        var values: [Int: Double] = [:]
        let today = businessTodayKey
        let code = activeCurrencyCode
        for day in tracking.state.days {
            guard day.id != excludingDay, (day.currencyCode ?? "CNY") == code else { continue }
            let historical = !refreshHistory && day.id < today
            guard (historical && day.overtimeMultiplier != nil) || overtimeDates[day.id] != nil else { continue }
            let parts = day.id.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, parts[0] == year else { continue }
            let rate = overtimeBaseRate(for: day.id)
            if historical {
                values[parts[1], default: 0] += overtimePlan.registeredOvertimeGross(for: day, rate: rate)
            } else if let multiplier = overtimeDates[day.id] {
                values[parts[1], default: 0] += min(day.seconds, Double(max(0, configuration.referenceMinutes(for: day.id)) * 60)) * multiplier * rate
            }
        }
        let result = values.mapValues(PayrollCalculator.money)
        if excludingDay == nil { overtimeTotalsDuringRefresh?[cacheKey] = result }
        return result
    }

    private func refreshIfMonthChanged() {
        let key = taxRefreshSignature
        if key != lastTaxMonth {
            refreshPayroll()
        }
    }

    func refreshHistoricalData() {
        refreshPayroll(refreshHistory: true)
    }

    func refreshPayroll(refreshHistory: Bool = false, leaveChangedDays: Set<String> = [], updateCurrentDay: Bool = false) {
        if let error = payrollTemplates.error { invalidatePayrollRuleCalculation(error); return }
        workdaysByMonth.removeAll(keepingCapacity: true)

        overtimeTotalsDuringRefresh = [:]
        defer { overtimeTotalsDuringRefresh = nil }
        lastTaxMonth = taxRefreshSignature
        if !usesChinaPayroll { refreshRegionalPayroll(refreshHistory: refreshHistory, leaveChangedDays: leaveChangedDays, updateCurrentDay: updateCurrentDay); return }
        var estimateConfig = payroll.configuration
        let businessDate = self.businessDate
        if payroll.followsCurrentMonth {
            estimateConfig.taxYear = workCalendar.component(.year, from: businessDate)
            estimateConfig.taxMonth = workCalendar.component(.month, from: businessDate)
        }
        estimateConfig.isEnabled = true
        estimateConfig.estimatedExtraIncomeByMonth = overtimeIncomeByMonth(year: estimateConfig.taxYear, refreshHistory: refreshHistory)
        estimateConfig.estimatedUnpaidLeaveByMonth = unpaidLeaveDeductions(year: estimateConfig.taxYear, monthlyGross: profile.monthlySalary)
        breakdown = MainlandChinaPayrollModule(configuration: estimateConfig).monthly(gross: profile.monthlySalary)
        if activePayrollTemplate?.calculationMode == "rules" {
            breakdown = PayrollBreakdown(grossMonthlyIncome: profile.monthlySalary, pensionInsurance: 0, medicalInsurance: 0, unemploymentInsurance: 0,
                                         employeeSocialInsurance: 0, individualIncomeTax: 0, netMonthlyIncome: profile.monthlySalary, housingFund: 0)
        }
        do {
            let legacyFund = PayrollCalculator.trackingBasis(gross: profile.monthlySalary, configuration: estimateConfig, includeHousingFund: true).housingFund
            try regional.migrateHousingFundIncome(monthlyAmount: legacyFund, currency: activeCurrencyCode)
        } catch { actionError = error.localizedDescription; return }
        if let template = activePayrollTemplate, !template.program.rules.isEmpty {
            do { _ = try ruleAdjustedAmounts(gross: breakdown.grossMonthlyIncome, net: breakdown.netMonthlyIncome, basis: breakdown.netMonthlyIncome) }
            catch { invalidatePayrollRuleCalculation(error.localizedDescription); return }
        }
        let calendar = workCalendar
        let start = calendar.component(.hour, from: schedule.startTime) * 60 + calendar.component(.minute, from: schedule.startTime)
        let end = calendar.component(.hour, from: schedule.endTime) * 60 + calendar.component(.minute, from: schedule.endTime)
        var liveConfig = payroll.configuration
        liveConfig.taxYear = calendar.component(.year, from: businessDate)
        liveConfig.taxMonth = calendar.component(.month, from: businessDate)
        liveConfig.estimatedExtraIncomeByMonth = overtimeIncomeByMonth(year: liveConfig.taxYear, excludingDay: businessTodayKey)
        let live = chinaTimeValueBasis(configuration: liveConfig, multiplier: businessPlan.overtimeDateMultiplier(for: businessTodayKey), isOvertime: overtimeDates[businessTodayKey] != nil, for: businessTodayKey).total
        var dayRates: [String: Double] = [:]
        var dayGrossRates: [String: Double] = [:]
        for day in reportRecords {
            let parts = day.id.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { continue }
            if day.id < businessTodayKey, !refreshHistory, !leaveChangedDays.contains(day.id),
               let savedRate = day.ratePerSecond, let savedGrossRate = day.grossRatePerSecond {
                dayRates[day.id] = savedRate; dayGrossRates[day.id] = savedGrossRate
                continue
            }
            var config = payroll.configuration
            config.taxYear = parts[0]; config.taxMonth = parts[1]
            config.estimatedExtraIncomeByMonth = overtimeIncomeByMonth(year: config.taxYear, refreshHistory: refreshHistory, excludingDay: day.id)
            let value = chinaTimeValueBasis(configuration: config, multiplier: businessPlan.overtimeDateMultiplier(for: day.id), isOvertime: overtimeDates[day.id] != nil, for: day.id).total
            dayRates[day.id] = dailyTimeValueRate(monthlyBasis: value, for: day.id)
            dayGrossRates[day.id] = overtimeBaseRate(for: day.id)
        }
        var expectedIncomes: [String: Double] = [:]
        for day in reportRecords {
            expectedIncomes[day.id] = refreshHistory || leaveChangedDays.contains(day.id) ? calculatedExpectedIncome(for: day, refreshHistory: true) : expectedIncome(for: day)
        }
        expectedIncomes[businessTodayKey] = calculatedExpectedIncome(for: today, refreshHistory: refreshHistory)
        tracking.updatePlan(WorkPlan(weekdays: Set(schedule.workdays.map { $0.calendarWeekday }), dateOverrides: effectiveOverrides,
                                     startMinute: start, endMinute: end, ratePerSecond: dailyTimeValueRate(monthlyBasis: live, for: businessTodayKey),
                                     overtimeMultiplier: overtimeMultiplier, breakPeriods: breakMode == .timeRanges ? breakPeriods : [], linkCaffeine: linkCaffeine, overtimeDates: overtimeDates, dayRates: dayRates, dayStartMinute: dayStartMinute, expectedIncomes: expectedIncomes, grossRatePerSecond: overtimeBaseRate(for: businessTodayKey), dayGrossRates: dayGrossRates, defaultDailyExpectedIncome: live / Double(max(1, currentMonthWorkdays)), referenceSeconds: Double(max(0, configuration.workMinutesPerDay) * 60), rhythm: rhythm, currencyCode: activeCurrencyCode, automation: automation, leaveDays: leaveDays, ratesIncludeOvertime: true, leaveGain: leaveGain), leaveChangedDays: leaveChangedDays, updateCurrentDay: updateCurrentDay)
        if refreshHistory {
            tracking.refreshHistory()
        }
        payroll.recordDueSalaries(gross: profile.monthlySalary, payday: payday, plan: tracking.plan, calendar: calendar,
            extraIncome: { overtimeIncomeByMonth(year: $0) },
            unpaidLeave: { unpaidLeaveDeductions(year: $0, monthlyGross: profile.monthlySalary) })
    }
}

extension DayPerkModel {
    func saveCalendar(overrides: [String: Bool], overtime: [String: Double], days: [String: LeaveDay], requests: [LeaveRequest], changed: Set<String>) throws {
        try LeaveLedger.validate(days); try LeaveRequests.validate(requests, calendar: workCalendar)
        let requests = try requests.filter { request in
            guard request.excludedPortions?.isEmpty == false else { return true }
            return try !LeaveRequests.materialize([request], plan: businessPlan, calendar: workCalendar).isEmpty
        }
        let overrides = usesChinaPayroll ? ChinaHolidayCalendar.merging(ChinaHolidayCalendar.bundledPlans(), into: overrides, imported: [:]).overrides : overrides
        var preferences: [String: Any] = [LeaveLedger.storageKey: try JSONEncoder().encode(days),
            LeaveRequests.storageKey: try JSONEncoder().encode(requests), "dayperkOvertimeDates": try JSONEncoder().encode(overtime)]
        if usesChinaPayroll { preferences["dayperkWorkdayOverrides"] = try JSONEncoder().encode(overrides) }
        else {
            var calendars = regional.manualCalendars; calendars[regional.calendarKey] = overrides
            preferences["dayperkRegionalDateOverrides"] = try JSONEncoder().encode(calendars)
        }
        var policy = leaveGain
        policy.history = policy.history.filter { days[$0.key] != nil }
        if policy != leaveGain { preferences[LeaveGainPolicy.key] = try JSONEncoder().encode(policy) }
        try UserDataStore.shared.persist(preferences)
        if policy != leaveGain { leaveGain = policy }
        let previousOverrides = usesChinaPayroll ? dateOverrides : regional.manualOverrides
        let calendarChanged = previousOverrides != overrides || overtimeDates != overtime || leaveDays != days
        if previousOverrides != overrides {
            if usesChinaPayroll { dateOverrides = overrides }
            else { regional.updateOverrides(overrides, persist: false) }
        }
        if overtimeDates != overtime { overtimeDates = overtime }
        if leaveDays != days { leaveDays = days }
        if calendarChanged { refreshPayroll(leaveChangedDays: changed, updateCurrentDay: true) }
        objectWillChange.send()
    }
}
