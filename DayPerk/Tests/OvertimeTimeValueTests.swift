import Foundation
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimeTimeValueTests {
    private var calendar: Calendar { var value = Calendar(identifier: .gregorian); value.timeZone = TimeZone(secondsFromGMT: 0)!; return value }
    private var start: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 9))! }
    private var plan: WorkPlan {
        var value = WorkPlan(startMinute: 540, endMinute: 1020, ratePerSecond: 2.75 / 60, dayStartMinute: 0, grossRatePerSecond: 1, currencyCode: "CNY")
        value.automation.discardShortSessions = false
        value.automation.bridgeShortPauses = false
        return value
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func independentOvertimeDaysUseOnlyBasicPayWhileOrdinaryDaysKeepTheirBenefits() throws {
        let benefits = [WithdrawableBenefit(id: "fund", name: "固定提取", monthlyAmount: 500)]
        let settings: [String: Any] = ["dayperkBaseSalary": 10000.0,
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "隔离成分测试", monthlySalary: 12000, workdaysPerMonth: 22)),
            "payrollIncludeAnnualBonus": true, "payrollAnnualBonusBase": 12000.0, "payrollAnnualBonusMonths": 1.0,
            "dayperkWithdrawableBenefitsV2": try JSONEncoder().encode(["CN:CNY": benefits])]
        try withIncomeModel(foreign: false, additionalPreferences: settings) { model, now in
            let key = model.businessTodayKey, history = try #require(model.tracking.state.days.first { $0.id != key })
            let workdays = Double(model.currentMonthWorkdays), reference = model.tracking.plan.scheduledReferenceSeconds(for: key)
            try model.tracking.correctToday(seconds: reference, at: now)
            for multiplier in [1.0, 2, 1.75, 0.5, 1] {
                try model.saveCalendar(overrides: [key: true], overtime: multiplier == 1 ? [:] : [key: multiplier],
                                       days: [:], requests: [], changed: [key])
                let basis = multiplier == 1 ? 13500 : 10000 * multiplier
                #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(basis / workdays)) < 0.011)
                #expect(abs(model.minuteRate - basis / workdays / reference * 60) < 0.000001)
                #expect(abs(model.today.earned - basis / workdays) < 0.000001)
                #expect(abs(model.monthEarned - history.earned - basis / workdays) < 0.000001)
                #expect(model.tracking.state.days.first { $0.id == history.id } == history)
            }
            try model.saveCalendar(overrides: [key: true], overtime: [key: 1], days: [:], requests: [], changed: [key])
            #expect(model.currentTimeValueBasis.isOvertime)
            #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(10000 / workdays)) < 0.011)
            #expect(model.rateOvertimeHighlight != nil && !model.rateExplanation.contains("+"))
            model.updateRateOptions(annualBonus: false)
            model.updateBenefitOptions(id: "fund", includeInRate: false)
            try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
            #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(20000 / workdays)) < 0.011)
            #expect(abs(model.today.earned - 20000 / workdays) < 0.000001)
            let beforeClockOut = model.today.earned
            model.finishToday()
            #expect(model.isTodaySettled && model.today.earned == beforeClockOut)
            #expect(model.rateExplanation.contains(L10n.text("time_value.overtime_equivalent")))
        }
    }

    @Test func currentDayBudgetAndAccumulatedValueFollowTheSameMultiplierWhileHistoryStaysFrozen() {
        var current = plan
        current.ratePerSecond = 1
        current.referenceSeconds = 800
        current.defaultDailyExpectedIncome = 800
        let old = WorkDayTotal(id: "2026-12-03", seconds: 500, earned: 500, ratePerSecond: 1,
            expectedIncome: 800, overtimeMultiplier: 0, grossRatePerSecond: 1, referenceSeconds: 800,
            currencyCode: "CNY", settledAt: start.addingTimeInterval(-86400))
        var state = WorkTrackingState(days: [old, WorkDayTotal(id: "2026-12-04", seconds: 200, earned: 200, currencyCode: "CNY")])
        for multiplier in [1.0, 2, 1.5, 1] {
            current.overtimeDates = multiplier == 1 ? [:] : ["2026-12-04": multiplier]
            state.reprice(using: current, at: start, calendar: calendar)
            let today = state.days[1]
            #expect(state.days[0] == old)
            #expect(today.seconds == 200)
            #expect(today.expectedIncome == 800 * multiplier)
            #expect(today.earned == 200 * multiplier)
            #expect((today.expectedIncome ?? 0) - today.earned == 600 * multiplier)
            #expect(state.days.reduce(0) { $0 + $1.earned } == 500 + 200 * multiplier)
        }
    }

    @Test func defaultDailyBudgetsMultiplyOnceAndExplicitBudgetsAlreadyContainTheFinalAmount() {
        var current = plan
        current.defaultDailyExpectedIncome = 800
        current.overtimeDates["2026-12-06"] = 2
        #expect(current.expectedIncome(for: "2026-12-06", calendar: calendar) == 1600)
        var leave = LeaveDay(); leave.set(.morning, pay: .unpaid)
        current.leaveDays["2026-12-06"] = leave
        #expect(current.expectedIncome(for: "2026-12-06", calendar: calendar) == 800)
        current.expectedIncomes["2026-12-06"] = 1234
        #expect(current.expectedIncome(for: "2026-12-06", calendar: calendar) == 1234)
    }

    @Test func todaysPauseAndRollbackCopiesFollowItsMultiplierWithoutRewritingEarlierDays() {
        var current = plan
        current.ratePerSecond = 1; current.defaultDailyExpectedIncome = 800
        current.overtimeDates["2026-12-04"] = 1.5
        let yesterday = WorkDayTotal(id: "2026-12-03", seconds: 100, earned: 200, ratePerSecond: 1,
            expectedIncome: 1600, overtimeMultiplier: 2, grossRatePerSecond: 1, referenceSeconds: 800,
            currencyCode: "CNY", settledAt: start.addingTimeInterval(-86400), timeValueSeconds: 200)
        let today = WorkDayTotal(id: "2026-12-04", seconds: 200, earned: 400, currencyCode: "CNY", timeValueSeconds: 400)
        let entries = [yesterday, today], pause = WorkPause(at: start, days: entries, sessionBaseline: entries)
        var state = WorkTrackingState(days: entries, sessionBaseline: entries, pendingPause: pause, pendingClockOut: pause)
        state.reprice(using: current, at: start, calendar: calendar)
        let copies = state.days + state.sessionBaseline! + state.pendingPause!.days + state.pendingPause!.sessionBaseline!
            + state.pendingClockOut!.days + state.pendingClockOut!.sessionBaseline!
        #expect(copies.filter { $0.id == yesterday.id }.allSatisfy { $0 == yesterday })
        #expect(copies.filter { $0.id == today.id }.allSatisfy { $0.seconds == 200 && $0.timeValueSeconds == 300 && $0.earned == 300 })
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func realChineseAndForeignModelsRepriceTodaysWholeContributionAndKeepTheSameSurplusAtSettlement() throws {
        for fixture in [(false, false), (true, false), (false, true), (true, true)] {
            try withIncomeModel(foreign: fixture.0, deduct: fixture.1) { model, now in
                let key = model.businessTodayKey
                let history = try #require(model.tracking.state.days.first { $0.id != key })
                let base = model.expectedIncome(for: model.today)
                let rate = model.tracking.plan.dayRates[key] ?? model.tracking.plan.ratePerSecond
                #expect(base > 0 && rate > 0)
                try model.tracking.correctToday(seconds: 200 / rate, at: now)
                for multiplier in [1.0, 2, 1.5, 1] {
                    let dates = multiplier == 1 ? [:] : [key: multiplier]
                    try model.saveCalendar(overrides: [key: true], overtime: dates, days: [:], requests: [], changed: [key])
                    let ratio = (model.tracking.plan.dayRates[key] ?? model.tracking.plan.ratePerSecond) / rate
                    #expect(multiplier == 1 ? abs(ratio - 1) < 0.000001 : ratio > 1)
                    #expect(abs(model.minuteRate - rate * ratio * 60) < 0.000001)
                    #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(base * ratio)) < 0.011)
                    let expectedBudget = model.tracking.plan.expectedIncome(for: key, calendar: model.workCalendar)
                    #expect(abs((model.today.expectedIncome ?? 0) - expectedBudget) < 0.011)
                    #expect(abs(model.today.earned - 200 * ratio) < 0.000001)
                    #expect(abs(model.settledBalance - (PayrollCalculator.money(base * ratio) - 200 * ratio)) < 0.011)
                    let previousMonth = history.id.hasPrefix(String(key.prefix(7))) ? history.earned : 0
                    #expect(abs(model.monthEarned - (previousMonth + 200 * ratio)) < 0.000001)
                    let yearPrefix = String(key.prefix(4))
                    var yearly = 0.0
                    for day in model.reportRecords where day.id.hasPrefix(yearPrefix) { yearly += day.earned }
                    let expectedYearly = history.earned + 200 * ratio
                    #expect(abs(yearly - expectedYearly) < 0.000001, "yearly=\(yearly), expected=\(expectedYearly)")
                    #expect(model.tracking.state.days.first { $0.id == history.id } == history)
                    print("OT一致口径 \(model.activeCurrencyCode) deduct=\(fixture.1) M=\(multiplier) expected=\(model.expectedIncome(for: model.today)) today=\(model.today.earned) balance=\(model.settledBalance) month=\(model.monthEarned)")
                }
                try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                let earned = model.today.earned
                model.finishToday()
                #expect(model.isTodaySettled && model.today.earned == earned)
                let sample = try #require(RewardGoalAccrual.sample(for: model.today, businessDay: key,
                    currentCurrencyCode: model.activeCurrencyCode, fallbackIncome: { -1 }))
                #expect(abs(sample.amount - model.settledBalance) < 0.000001)
                #expect(model.tracking.state.days.first { $0.id == history.id } == history)
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func realAfterTaxBudgetsAndGrossOvertimeEachApplyTheirMultiplierOnce() throws {
        for foreign in [false, true] {
            try withIncomeModel(foreign: foreign, deduct: true) { model, now in
                let key = model.businessTodayKey, base = model.expectedIncome(for: model.today)
                let rate = model.tracking.plan.dayRates[key] ?? model.tracking.plan.ratePerSecond
                try model.tracking.correctToday(seconds: 200 / rate, at: now)
                try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                let doubledRate = model.tracking.plan.dayRates[key] ?? 0
                #expect(model.expectedIncome(for: model.today) > base)
                #expect(abs(model.today.earned - 200 / rate * doubledRate) < 0.000001)
                let day = model.today
                let gross = min(day.seconds, day.referenceSeconds!) * 2 * day.grossRatePerSecond!
                #expect(abs(model.breakdown.overtimeGross - PayrollCalculator.money(gross)) < 0.011)
                #expect(abs(model.tracking.plan.registeredOvertimeGross(for: day, rate: 0) - gross) < 0.000001)
                if foreign {
                    let annual = try #require(model.regionalEstimate)
                    #expect(abs(annual.annualGross - model.regional.input.annualBase - gross * 12) < 0.011)
                } else {
                    #expect(abs(model.breakdown.grossMonthlyIncome - model.profile.monthlySalary - PayrollCalculator.money(gross)) < 0.011)
                }
                let amount = day.earned
                model.finishToday()
                #expect(model.today.earned == amount && abs(model.minuteRate - doubledRate * 60) < 0.000001)
                try model.saveCalendar(overrides: [key: true], overtime: [key: 1.5], days: [:], requests: [], changed: [key])
                let revisedRate = model.tracking.plan.dayRates[key] ?? 0
                #expect(model.isTodaySettled && abs(model.today.earned - 200 / rate * revisedRate) < 0.000001)
                #expect(model.expectedIncome(for: model.today) > base && model.today.earned < amount)
                #expect(abs(model.minuteRate - revisedRate * 60) < 0.000001)
                #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(revisedRate * model.today.referenceSeconds!)) < 0.011)
                print("OT税后一致口径 \(model.activeCurrencyCode) base=\(base) M=1.5 expected=\(model.expectedIncome(for: model.today)) today=\(model.today.earned) rate=\(model.minuteRate) gross=\(model.breakdown.overtimeGross)")
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func changingReferenceHoursAndCorrectingDurationNeverSquareTodaysMultiplier() throws {
        for foreign in [false, true] {
            try withIncomeModel(foreign: foreign) { model, now in
                let key = model.businessTodayKey
                let rate = model.tracking.plan.dayRates[key] ?? model.tracking.plan.ratePerSecond
                let reference = model.tracking.plan.scheduledReferenceSeconds(for: key)
                try model.tracking.correctToday(seconds: 200 / rate, at: now)
                try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                let expected = model.expectedIncome(for: model.today)
                let shift = DayWorkSchedule(startMinute: 540, endMinute: 1020, breakMode: .totalHours, breakMinutes: 0)
                _ = try model.correctWorkSchedules(from: now, through: now, schedule: shift)
                #expect(abs(model.today.earned - 400 * reference / 28800) < 0.000001)
                #expect(model.expectedIncome(for: model.today) == expected)
                let preview = model.previewWorkCorrection(key, seconds: 7200)
                try model.tracking.correctToday(seconds: 7200, at: now)
                #expect(preview.timeValueSeconds == nil && model.today.timeValueSeconds == nil)
                #expect(abs(model.today.earned - expected / 4) < 0.011)
                #expect(abs(preview.earned - model.today.earned) < 0.000001)
            }
        }
        try withIncomeModel(foreign: false, historicalOvertime: true) { model, now in
            let old = try #require(model.tracking.state.days.first { $0.id != model.businessTodayKey })
            let date = try #require(calendar.date(byAdding: .day, value: -1, to: now))
            let shift = DayWorkSchedule(startMinute: 540, endMinute: 780, breakMode: .totalHours, breakMinutes: 0)
            _ = try model.correctWorkSchedules(from: date, through: date, schedule: shift)
            let revised = try #require(model.tracking.state.days.first { $0.id == old.id })
            #expect(revised.seconds == 7200 && revised.timeValueSeconds == nil)
            #expect(revised.expectedIncome == 1600 && abs(revised.earned - 800) < 0.000001)
        }
    }

    @Test func todaysWholeValueUsesItsCurrentMultiplierAndPausesNeverAccrue() {
        let key = "2026-12-04"
        var current = plan, state = WorkTrackingState()
        state.setWorking(true, at: start, plan: current, calendar: calendar)
        state.accrue(until: start.addingTimeInterval(60), plan: current, calendar: calendar)
        #expect(abs(state.days[0].earned - 2.75) < 0.000001)
        current.overtimeDates[key] = 2
        state.reprice(using: current, at: start.addingTimeInterval(60), calendar: calendar)
        #expect(abs(state.days[0].earned - 5.5) < 0.000001)
        state.accrue(until: start.addingTimeInterval(120), plan: current, calendar: calendar)
        #expect(abs(state.days[0].earned - 11) < 0.000001)
        state.setWorking(false, at: start.addingTimeInterval(120), plan: current, calendar: calendar)
        state.accrue(until: start.addingTimeInterval(180), plan: current, calendar: calendar)
        #expect(abs(state.days[0].earned - 11) < 0.000001)
        state.setWorking(true, at: start.addingTimeInterval(180), plan: current, calendar: calendar)
        state.accrue(until: start.addingTimeInterval(240), plan: current, calendar: calendar)
        #expect(abs(state.days[0].earned - 16.5) < 0.000001)
        #expect(current.registeredOvertimeGross(for: state.days[0], rate: 1) == 360)
        current.overtimeDates.removeValue(forKey: key)
        state.reprice(using: current, at: start.addingTimeInterval(240), calendar: calendar)
        #expect(abs(state.days[0].earned - 8.25) < 0.000001)
        state.accrue(until: start.addingTimeInterval(300), plan: current, calendar: calendar)
        #expect(abs(state.days[0].earned - 11) < 0.000001 && state.days[0].seconds == 240)
    }

    @Test func fractionalAndPerDayMultipliersApplyOnceWhileUndeclaredOvertimeUsesTheRegularRate() {
        for (day, multiplier) in [(4, 1.75), (5, 2.5), (6, 0.5)] {
            let began = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 20))!
            let key = WorkPlan.dayKey(began, calendar: calendar)
            var current = plan, state = WorkTrackingState()
            current.overtimeMultiplier = 9
            current.overtimeDates[key] = multiplier
            state.setWorking(true, at: began, plan: current, calendar: calendar)
            state.accrue(until: began.addingTimeInterval(60), plan: current, calendar: calendar)
            #expect(abs(state.days[0].earned - 2.75 * multiplier) < 0.000001)
            #expect(abs(current.registeredOvertimeGross(for: state.days[0], rate: 1) - 60 * multiplier) < 0.000001)
        }
        var state = WorkTrackingState()
        state.setWorking(true, at: start, plan: plan, calendar: calendar)
        state.accrue(until: start.addingTimeInterval(10 * 3600), plan: plan, calendar: calendar)
        #expect(abs(state.days[0].earned - 10 * 60 * 2.75) < 0.000001)
        #expect(plan.registeredOvertimeGross(for: state.days[0], rate: 1) == 0)
    }
    @Test func changingTodaysMultiplierRepricesAllOfItsTimeIncludingLegacyDuration() throws {
        var current = plan
        let key = "2026-12-04"
        var state = WorkTrackingState(days: [WorkDayTotal(id: key, seconds: 60, earned: 2.75, currencyCode: "CNY")])
        current.overtimeDates[key] = 2
        state.reprice(using: current, at: start, calendar: calendar)
        #expect(state.days[0].timeValueSeconds == 120 && abs(state.days[0].earned - 5.5) < 0.000001)
        state.setWorking(true, at: start, plan: current, calendar: calendar)
        state.accrue(until: start.addingTimeInterval(60), plan: current, calendar: calendar)
        #expect(state.days[0].timeValueSeconds == 240 && abs(state.days[0].earned - 11) < 0.000001)
        current.overtimeDates[key] = 1.75
        state.reprice(using: current, at: start.addingTimeInterval(60), calendar: calendar)
        #expect(state.days[0].timeValueSeconds == 210 && abs(state.days[0].earned - 9.625) < 0.000001)
        state.accrue(until: start.addingTimeInterval(120), plan: current, calendar: calendar)
        #expect(state.days[0].seconds == 180 && state.days[0].timeValueSeconds == 315)
        #expect(abs(state.days[0].earned - 14.4375) < 0.000001)
        let restored = try JSONDecoder().decode(WorkTrackingState.self, from: JSONEncoder().encode(state))
        #expect(restored == state)
    }

    @Test func relaunchPreservesTheSavedWeightedAmountAndOnlyBillsNewlyResumedTime() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-relaunch-" + UUID().uuidString))
        var current = plan
        current.overtimeDates["2026-12-04"] = 2
        let first = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
        defer { first.discardForRestore() }
        first.updatePlan(current, at: start)
        first.setWorking(true, at: start)
        first.updatePlan(current, at: start.addingTimeInterval(60))
        let before = first.state.days[0]
        #expect(before.timeValueSeconds == 120 && abs(before.earned - 5.5) < 0.000001)
        let restarted = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
        defer { restarted.discardForRestore() }
        restarted.updatePlan(current, at: start.addingTimeInterval(3600))
        #expect(!restarted.state.isWorking && restarted.state.days[0].seconds == 60 && restarted.state.days[0].timeValueSeconds == 120)
        #expect(abs(restarted.state.days[0].earned - before.earned) < 0.000001)
        restarted.setWorking(true, at: start.addingTimeInterval(3600))
        restarted.finishToday(at: start.addingTimeInterval(3660))
        #expect(restarted.state.days[0].seconds == 120 && restarted.state.days[0].timeValueSeconds == 240)
        #expect(abs(restarted.state.days[0].earned - 11) < 0.000001)
    }

    @Test func correctionsScaleWeightedDurationAndForeignRateInferenceNeverMultipliesItTwice() throws {
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-correction-" + UUID().uuidString))
        let day = WorkDayTotal(id: "2026-12-04", seconds: 120, earned: 8.25, ratePerSecond: 2.75 / 60, expectedIncome: 22,
            currencyCode: "CNY", timeValueSeconds: 180)
        try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(WorkTrackingState(days: [day]))])
        let controller = WorkTrackingController(defaults: store, calendar: calendar, observeSystem: false)
        defer { controller.discardForRestore() }
        var current = plan
        current.overtimeDates[day.id] = 1.5
        controller.updatePlan(current, at: start)
        try controller.correctToday(seconds: 240, at: start)
        #expect(controller.state.days[0].seconds == 240 && controller.state.days[0].timeValueSeconds == 360)
        #expect(abs(controller.state.days[0].earned - 16.5) < 0.000001)
        let later = start.addingTimeInterval(86400)
        controller.updatePlan(current, at: later)
        let preview = controller.previewCorrection(day.id, seconds: 60, at: later)
        #expect(preview.timeValueSeconds == 90 && abs(preview.earned - 4.125) < 0.000001)
        try controller.correctDay(day.id, seconds: 60, at: later)
        #expect(controller.state.days[0] == preview)
        var foreign = WorkDayTotal(id: "2026-12-03", seconds: 100, earned: 25, manualAdjustment: 5, currencyCode: "USD", timeValueSeconds: 200)
        plan.stamp(&foreign, calendar: calendar, preservingExisting: true)
        #expect(foreign.ratePerSecond == 0.1 && foreign.expectedIncome == nil && foreign.currencyCode == "USD")
        #expect(foreign.earned == 25 && foreign.timeValueSeconds == 200)
    }

    @Test func backupPreservesWeightedAndLegacyDaysAndGoalSettlementUsesTheSameTimeValue() throws {
        var current = plan, state = WorkTrackingState()
        current.overtimeDates["2026-12-04"] = 2
        current.defaultDailyExpectedIncome = 22
        state.setWorking(true, at: start, plan: current, calendar: calendar)
        state.finishToday(at: start.addingTimeInterval(120), plan: current, calendar: calendar)
        let day = state.days[0]
        #expect(day.timeValueSeconds == 240 && abs(day.earned - 11) < 0.000001)
        let sample = try #require(RewardGoalAccrual.sample(for: day, businessDay: day.id, currentCurrencyCode: "CNY", fallbackIncome: { 22 }))
        #expect(day.expectedIncome == 44 && abs(sample.amount - 33) < 0.000001)
        state.days.append(WorkDayTotal(id: "2026-12-03", seconds: 60, earned: 2.75, currencyCode: "CNY"))
        let store = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-backup-" + UUID().uuidString))
        try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(state)])
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let archive = try AppDataBackup.create(defaults: store, backgroundURL: image)
        let destination = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-restore-" + UUID().uuidString))
        try AppDataBackup.restore(archive, defaults: destination, domain: "app.dayperk.tests.overtime-value", backgroundURL: image)
        let restored = try JSONDecoder().decode(WorkTrackingState.self, from: #require(destination.data(forKey: "manualWorkTrackingV1")))
        #expect(restored == state && restored.days[1].timeValueSeconds == nil)
        for value in [-1.0, Double(120 * 99999 + 1)] {
            var invalid = state
            invalid.days[0].timeValueSeconds = value
            try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(invalid)])
            let invalidArchive = try AppDataBackup.create(defaults: store, backgroundURL: image)
            #expect(try AppDataBackup.restore(invalidArchive, defaults: destination, domain: "app.dayperk.tests.overtime-value", backgroundURL: image).skipped == ["manualWorkTrackingV1"])
            #expect(try JSONDecoder().decode(WorkTrackingState.self, from: #require(destination.data(forKey: "manualWorkTrackingV1"))) == restored)
            invalid = state
            var invalidCopy = day; invalidCopy.timeValueSeconds = value
            invalid.pendingPause = WorkPause(at: start, days: [invalidCopy], sessionBaseline: [invalidCopy])
            try store.persist(["manualWorkTrackingV1": JSONEncoder().encode(invalid)])
            let invalidPauseArchive = try AppDataBackup.create(defaults: store, backgroundURL: image)
            #expect(try AppDataBackup.restore(invalidPauseArchive, defaults: destination, domain: "app.dayperk.tests.overtime-value", backgroundURL: image).skipped == ["manualWorkTrackingV1"])
            #expect(try JSONDecoder().decode(WorkTrackingState.self, from: #require(destination.data(forKey: "manualWorkTrackingV1"))) == restored)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func theRealModelKeepsTheConfiguredDailyRateWhenPausedOrClockedOut() throws {
        for multiplier in [2.0, 1.75] {
            try withModel(multiplier: multiplier) { model, began in
                #expect(abs(model.minuteRate - 2.75 * multiplier) < 0.000001)
                model.tracking.setWorking(true, at: began)
                #expect(model.isOvertime && abs(model.minuteRate - 2.75 * multiplier) < 0.000001)
                #expect(model.rateOvertimeHighlight != nil)
                #expect(model.rateExplanation.contains(model.rateOvertimeHighlight ?? "不存在的加班费项"))
                model.tracking.setWorking(false, at: began.addingTimeInterval(60))
                #expect(abs(model.minuteRate - 2.75 * multiplier) < 0.000001)
                #expect(abs(model.today.earned - 2.75 * multiplier) < 0.000001)
                model.tracking.setWorking(true, at: began.addingTimeInterval(120))
                #expect(abs(model.minuteRate - 2.75 * multiplier) < 0.000001)
                model.tracking.finishToday(at: began.addingTimeInterval(180))
                #expect(model.isTodaySettled && abs(model.minuteRate - 2.75 * multiplier) < 0.000001)
                #expect(abs(model.today.earned - 5.5 * multiplier) < 0.000001)
            }
        }
        try withModel(multiplier: nil) { model, began in
            model.tracking.setWorking(true, at: began)
            #expect(!model.isOvertime && abs(model.minuteRate - 2.75) < 0.000001)
            model.tracking.setWorking(false, at: began.addingTimeInterval(60))
            #expect(abs(model.today.earned - 2.75) < 0.000001)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func theRealModelKeepsASettledForeignCurrencyRateInsteadOfApplyingTodaysOvertimeMultiplier() throws {
        try withModel(multiplier: 2, foreignSettlement: true) { model, _ in
            #expect(model.isTodaySettled && model.today.currencyCode == "USD")
            #expect(model.today.ratePerSecond == 0.1 && model.today.timeValueSeconds == 200)
            #expect(abs(model.minuteRate - 6) < 0.000001 && model.today.earned == 25)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func zeroDurationClockOutRetainsTheKnownDailyRateButLegacyNilDoesNotInventWeight() throws {
        for multiplier in [2.0, 1.75] {
            try withModel(multiplier: multiplier) { model, began in
                model.tracking.finishToday(at: began)
                #expect(model.isTodaySettled && model.today.seconds == 0 && model.today.timeValueSeconds == 0)
                #expect(abs(model.minuteRate - 2.75 * multiplier) < 0.000001)
            }
        }
        try withModel(multiplier: 2, legacySettlement: true) { model, _ in
            #expect(model.isTodaySettled && model.today.timeValueSeconds == nil && model.today.seconds == 0)
            #expect(model.currentTimeValueMultiplier == 1)
            #expect(abs(model.minuteRate - (model.today.ratePerSecond ?? 0) * 60) < 0.000001)
        }
    }

    func withIncomeModel(foreign: Bool, deduct: Bool = false, historicalOvertime: Bool = false,
                         additionalPreferences: [String: Any] = [:],
                         updateWorkday: Bool = true,
                         overtimeRule: OvertimePayRule? = OvertimePayRule(basis: .monthlyWorkdays),
                         run: (DayPerkModel, Date) throws -> Void) throws {
        let store = UserDataStore.shared, before = store.dictionaryRepresentation(), now = Date()
        let key = WorkPlan.dayKey(now, calendar: calendar)
        let oldKey = WorkPlan.dayKey(now.addingTimeInterval(-86400), calendar: calendar)
        let code = foreign ? "USD" : "CNY"
        var policy = RegionalPayrollPolicy.custom
        policy.currency = code; policy.timeZone = "UTC"
        if deduct { policy.taxes[0].bands = [TaxBand(lower: 0, rate: 0.2)] }
        var input = RegionalPayInput(); input.amount = 13200
        let old = historicalOvertime
            ? WorkDayTotal(id: oldKey, seconds: 7200, overtimeSeconds: 7200, earned: 400, ratePerSecond: 800 / 28800,
                expectedIncome: 1600, overtimeMultiplier: 2, grossRatePerSecond: 1, referenceSeconds: 28800,
                currencyCode: code, settledAt: now.addingTimeInterval(-86400), timeValueSeconds: 14400)
            : WorkDayTotal(id: oldKey, seconds: 500, earned: 500, ratePerSecond: 1,
                expectedIncome: 800, currencyCode: code, settledAt: now.addingTimeInterval(-86400))
        let state = WorkTrackingState(days: [old])
        var preferences: [String: Any] = ["appCurrency": code, "dayperkDayStartMinute": 0, "dayperkWorkTimeZone": "UTC",
            "dayperkPayrollRegion": (foreign ? PayrollRegion.custom : .china).rawValue,
            "dayperkRegionalPolicy": try JSONEncoder().encode(policy), "dayperkRegionalPayInput": try JSONEncoder().encode(input),
            "dayperkBaseSalary": 13200.0, "payrollDeductionEnabled": deduct,
            "dayperkOvertimeDates": try JSONEncoder().encode(historicalOvertime ? [oldKey: 2.0] : [:]),
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "隔离口径测试", monthlySalary: 13200, workdaysPerMonth: 22, currency: code)),
            "manualWorkTrackingV1": try JSONEncoder().encode(state)]
        if let overtimeRule {
            preferences[OvertimePayRule.storageKey] = try JSONEncoder().encode([(foreign ? "CUSTOM:USD" : "CN:CNY"): overtimeRule])
        }
        preferences.merge(additionalPreferences) { _, value in value }
        try store.replace(with: preferences)
        PayrollDeductionSettings.shared.reloadFromStorage(); MoneyDisplaySettings.shared.reloadFromStorage()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.tracking.discardForRestore(); model.tracking.stateDidChange = nil
        model.tracking.allowsDirectWorkControl = nil; model.tracking.shouldBridgePause = { false }
        defer {
            model.endClockOutCelebration(); model.endPaydayCelebration(); model.tracking.discardForRestore(); model.shortcuts.stop()
            try? store.replace(with: before)
            PayrollDeductionSettings.shared.reloadFromStorage(); MoneyDisplaySettings.shared.reloadFromStorage()
        }
        if updateWorkday { model.updateWorkdayOverrides([key: true]) }
        try run(model, now)
    }

    private func withModel(multiplier: Double?, foreignSettlement: Bool = false, legacySettlement: Bool = false, run: (DayPerkModel, Date) throws -> Void) throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let store = UserDataStore.shared, before = store.dictionaryRepresentation()
        let began = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let key = WorkPlan.dayKey(began, calendar: calendar)
        var state = WorkTrackingState()
        if foreignSettlement {
            state.days = [WorkDayTotal(id: key, seconds: 100, earned: 25, manualAdjustment: 5, expectedIncome: 120,
                currencyCode: "USD", settledAt: began, timeValueSeconds: 200)]
        } else if legacySettlement {
            state.days = [WorkDayTotal(id: key, expectedIncome: 44, overtimeMultiplier: 2, currencyCode: "CNY", settledAt: began)]
        }
        let dates = multiplier.map { [key: $0] } ?? [:]
        try store.replace(with: ["appCurrency": "CNY", "dayperkDayStartMinute": 0, "dayperkWorkTimeZone": "UTC",
            "dayperkPayrollRegion": PayrollRegion.china.rawValue, "dayperkBaseSalary": 10000.0,
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "隔离加班测试", monthlySalary: 10000, workdaysPerMonth: 22, currency: "CNY")),
            "dayperkOvertimeDates": try JSONEncoder().encode(dates), "manualWorkTrackingV1": try JSONEncoder().encode(state)])
        PayrollDeductionSettings.shared.reloadFromStorage(); MoneyDisplaySettings.shared.reloadFromStorage()
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true)
        model.tracking.discardForRestore()
        model.tracking.stateDidChange = nil
        model.tracking.allowsDirectWorkControl = nil
        model.tracking.shouldBridgePause = { false }
        defer {
            model.endClockOutCelebration(); model.endPaydayCelebration(); model.tracking.discardForRestore(); model.shortcuts.stop()
            try? store.replace(with: before)
            PayrollDeductionSettings.shared.reloadFromStorage(); MoneyDisplaySettings.shared.reloadFromStorage()
        }
        var current = plan
        current.overtimeDates = dates
        current.expectedIncomes[key] = 22
        current.dateOverrides[key] = true
        model.tracking.updatePlan(current, at: began)
        try run(model, began)
    }

}
