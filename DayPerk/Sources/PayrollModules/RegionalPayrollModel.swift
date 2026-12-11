import Foundation

extension DayPerkModel {
    private func rawRegionalEstimate(input: RegionalPayInput, policy: RegionalPayrollPolicy, contributions: [PayrollAmountLine]? = nil) throws -> RegionalPayEstimate {
        if selectedPayrollTemplate?.calculationMode == "rules" {
            return RegionalPayEstimate(annualGross: input.annualBase + input.annualBonus, annualIncomeTax: 0, annualRegionalTax: 0, contributions: [])
        }
        return try InternationalPayrollCalculator().estimate(input: input, policy: policy, frozenContributions: contributions)
    }
    private func regionalResult(bonus: Bool, extraMonthly: Double = 0, unpaidLeave: Double = 0) throws -> RegionalPayEstimate {
        var input = regional.input
        if !bonus { input.annualBonus = 0 }
        if unpaidLeave > 0 {
            let periods = input.frequency.periods(hoursPerWeek: input.hoursPerWeek)
            if periods > 0 { input.amount = max(0, input.amount - unpaidLeave * 12 / periods) }
        }

        let policy = regional.selectedPolicy
        let baseline = try rawRegionalEstimate(input: input, policy: policy)
        guard extraMonthly != 0 else { return baseline }
        let extra = extraMonthly * 12
        let periods = input.frequency.periods(hoursPerWeek: input.hoursPerWeek)
        guard periods > 0 else { return baseline }
        input.amount = max(0, baseline.annualGross - input.annualBonus + extra) / periods
        input.includesEmployerBenefit = false
        return try rawRegionalEstimate(input: input, policy: policy, contributions: baseline.contributions)
    }

    func regionalBasis(extraMonthly: Double = 0) -> Double {
        guard let result = try? regionalResult(bonus: payroll.includeAnnualBonus, extraMonthly: extraMonthly) else { return 0 }
        let raw = result.monthlyTimeValueBasis(deduct: payroll.isEnabled, benefits: withdrawableBenefits)
        return (try? ruleAdjustedAmounts(gross: result.annualGross / 12, net: result.cashNet / 12, basis: raw, tax: (result.annualIncomeTax + result.annualRegionalTax) / 12, contributions: result.employeeContributions / 12).timeValue) ?? 0
    }

    var regionalMonthlyBasicGross: Double {
        (try? regionalResult(bonus: false)).map { $0.annualGross / 12 } ?? 0
    }

    func regionalTimeValueBasis(multiplier: Double, isOvertime: Bool = false, for key: String? = nil) throws -> TimeValueBasis {
        let ordinary = regionalBasis()
        let dayKey = key ?? businessTodayKey
        let parts = dayKey.split(separator: "-").compactMap { Int($0) }
        let days = parts.count == 3 ? max(1, workdays(year: parts[0], month: parts[1])) : 0
        guard isOvertime, days > 0 else { return TimeValueBasis(ordinary: ordinary, referenceWorkdays: days, isOvertime: isOvertime) }
        var input = regional.input
        if !payroll.includeAnnualBonus { input.annualBonus = 0 }
        let policy = regional.selectedPolicy
        let ordinaryEstimate = try rawRegionalEstimate(input: input, policy: policy)
        let periods = input.frequency.periods(hoursPerWeek: input.hoursPerWeek)
        guard periods > 0 else { return TimeValueBasis(ordinary: ordinary, referenceWorkdays: days, isOvertime: true) }
        let base = ordinaryEstimate.annualGross - input.annualBonus
        let premium = overtimeBaseRate(for: dayKey) * Double(configuration.referenceMinutes(for: dayKey)) * 60 * multiplier
        let priorOvertime = overtimeIncomeByMonth(year: parts[0], excludingDay: dayKey).values.reduce(0, +)
        input.amount = max(0, base + priorOvertime) / periods
        input.includesEmployerBenefit = false
        let before = try rawRegionalEstimate(input: input, policy: policy, contributions: ordinaryEstimate.contributions)
        input.amount = max(0, base + priorOvertime + premium) / periods
        let after = try rawRegionalEstimate(input: input, policy: policy, contributions: ordinaryEstimate.contributions)
        var gross = after.annualGross - before.annualGross
        var ruleNet = after.cashNet - before.cashNet
        var tax = after.annualIncomeTax + after.annualRegionalTax - before.annualIncomeTax - before.annualRegionalTax
        if activePayrollTemplate?.program.rules.isEmpty == false {
            let beforeRules = try ruleAdjustedAmounts(gross: before.annualGross / 12, net: before.cashNet / 12, basis: before.cashNet / 12, for: dayKey, tax: (before.annualIncomeTax + before.annualRegionalTax) / 12, contributions: before.employeeContributions / 12)
            let afterRules = try ruleAdjustedAmounts(gross: after.annualGross / 12, net: after.cashNet / 12, basis: after.cashNet / 12, for: dayKey, tax: (after.annualIncomeTax + after.annualRegionalTax) / 12, contributions: after.employeeContributions / 12)
            gross = (afterRules.gross - beforeRules.gross) * 12
            ruleNet = (afterRules.cash - beforeRules.cash) * 12
            tax = gross - ruleNet
        }
        return TimeValueBasis(ordinary: ordinary, overtimeGross: gross, overtimeTax: payroll.isEnabled ? tax : 0,
            overtimeNet: payroll.isEnabled ? ruleNet : gross, referenceWorkdays: days, isOvertime: true)
    }

    func regionalExpectedIncome(for day: WorkDayTotal) -> Double {
        let c = workCalendar
        let parts = day.id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let date = c.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return 0 }
        let days = max(1, workdays(year: parts[0], month: parts[1]))
        let baseline = (try? regionalTimeValueBasis(multiplier: businessPlan.overtimeDateMultiplier(for: day.id),
            isOvertime: overtimeDates[day.id] != nil, for: day.id))?.total ?? (overtimeDates[day.id] == nil ? regionalBasis() : 0)

        let hasReferenceBudget = tracking.plan.isScheduledWorkday(date, calendar: c) || overtimeDates[day.id] != nil
        let value = hasReferenceBudget && days > 0 ? baseline / Double(days) * (activeLeave(for: day.id)?.payableFraction ?? 1) : 0
        return PayrollCalculator.money(value)
    }

    func refreshRegionalPayroll(refreshHistory: Bool, leaveChangedDays: Set<String> = [], updateCurrentDay: Bool = false) {
        do {
            let calendar = workCalendar
            let business = businessDate
            let year = calendar.component(.year, from: business), month = calendar.component(.month, from: business)
            let policy = regional.selectedPolicy

            let civilKey = WorkPlan.dayKey(business, calendar: calendar)
            guard selectedPayrollTemplate?.calculationMode == "rules" || policy.country == .custom || (civilKey >= policy.validFrom && civilKey <= policy.validThrough) else {
                throw DayPerkInputError(message: L10n.text("ui.the_selected_policy_does_not_cover.be4d7242"))
            }
            let reference = Double(max(0, configuration.workMinutesPerDay) * 60)
            var plan = tracking.plan
            plan.weekdays = Set(schedule.workdays.map { $0.calendarWeekday })
            plan.rhythm = rhythm; plan.leaveDays = leaveDays
            plan.dateOverrides = effectiveOverrides
            plan.startMinute = calendar.component(.hour, from: schedule.startTime) * 60 + calendar.component(.minute, from: schedule.startTime)
            plan.endMinute = calendar.component(.hour, from: schedule.endTime) * 60 + calendar.component(.minute, from: schedule.endTime)
            plan.referenceSeconds = reference; plan.dayStartMinute = dayStartMinute
            plan.linkCaffeine = linkCaffeine; plan.automation = automation
            plan.breakPeriods = breakMode == .timeRanges ? breakPeriods : []
            plan.overtimeDates = overtimeDates; plan.overtimeMultiplier = overtimeMultiplier
            plan.currencyCode = policy.currency
            let currentBasis = try regionalTimeValueBasis(multiplier: plan.overtimeDateMultiplier(for: civilKey),
                isOvertime: overtimeDates[civilKey] != nil, for: civilKey).total
            plan.ratesIncludeOvertime = true
            plan.registeredDailyGross = nil
            plan.ratePerSecond = dailyTimeValueRate(monthlyBasis: currentBasis, for: civilKey)
            plan.grossRatePerSecond = overtimeBaseRate(for: civilKey)
            plan.defaultDailyExpectedIncome = currentBasis / Double(max(1, workdays(year: year, month: month)))
            plan.dayRates = [:]; plan.dayGrossRates = [:]; plan.expectedIncomes = [:]
            for day in reportRecords {
                let components = day.id.split(separator: "-").compactMap { Int($0) }
                guard components.count == 3 else { continue }
                if day.id < civilKey, !refreshHistory, !leaveChangedDays.contains(day.id),
                   let savedRate = day.ratePerSecond, let savedGrossRate = day.grossRatePerSecond {
                    plan.dayRates[day.id] = savedRate; plan.dayGrossRates[day.id] = savedGrossRate
                    plan.expectedIncomes[day.id] = day.expectedIncome
                    continue
                }
                let basis = try regionalTimeValueBasis(multiplier: plan.overtimeDateMultiplier(for: day.id),
                    isOvertime: overtimeDates[day.id] != nil, for: day.id).total
                plan.dayRates[day.id] = dailyTimeValueRate(monthlyBasis: basis, for: day.id)
                plan.dayGrossRates[day.id] = overtimeBaseRate(for: day.id)
                plan.expectedIncomes[day.id] = !refreshHistory && !leaveChangedDays.contains(day.id) && day.id < civilKey ? day.expectedIncome : nil
            }
            tracking.updatePlan(plan, leaveChangedDays: leaveChangedDays, updateCurrentDay: updateCurrentDay)
            for day in reportRecords { plan.expectedIncomes[day.id] = !refreshHistory && !leaveChangedDays.contains(day.id) && day.id < civilKey ? day.expectedIncome : regionalExpectedIncome(for: day) }
            let extra = reportRecords.filter { $0.id.hasPrefix(String(civilKey.prefix(7))) }.reduce(0) { $0 + plan.registeredOvertimeGross(for: $1, rate: plan.grossRatePerSecond) }
            let deduction = unpaidLeaveDeductions(year: year, monthlyGross: regional.input.annualBase / 12)[month] ?? 0
            let result = try regionalResult(bonus: false, extraMonthly: extra, unpaidLeave: deduction)
            _ = try ruleAdjustedAmounts(gross: result.annualGross / 12, net: result.cashNet / 12, basis: currentBasis)
            regionalEstimate = result
            breakdown = PayrollBreakdown(grossMonthlyIncome: result.annualGross / 12, pensionInsurance: 0, medicalInsurance: 0,
                unemploymentInsurance: 0, employeeSocialInsurance: result.employeeContributions / 12,
                individualIncomeTax: (result.annualIncomeTax + result.annualRegionalTax) / 12,
                netMonthlyIncome: result.cashNet / 12, housingFund: 0, overtimeGross: extra)
            tracking.updatePlan(plan, leaveChangedDays: leaveChangedDays, updateCurrentDay: updateCurrentDay)
            if refreshHistory { tracking.refreshHistory() }
            actionError = nil
        } catch {
            actionError = error.localizedDescription; regionalEstimate = nil; breakdown = .zero
            var plan = tracking.plan; plan.ratePerSecond = 0; plan.defaultDailyExpectedIncome = 0
            plan.dayRates = [:]; plan.expectedIncomes = [:]; plan.currencyCode = activeCurrencyCode
            tracking.updatePlan(plan)
        }
        objectWillChange.send()
    }
}
