import Foundation

struct PayrollRuleAmounts {
    var gross: Double
    var cash: Double
    var timeValue: Double
    var rows: [(PayrollAtomicRule, Decimal)]
}

extension DayPerkModel {
    var activePayrollTemplate: PayrollTemplate? { isApplyingPayrollTemplate ? nil : selectedPayrollTemplate }
    var selectedPayrollTemplate: PayrollTemplate? {
        guard let template = payrollTemplates.library.active, template.region == regional.region,
              template.policy.currency == activeCurrencyCode,
              template.region == .china ? (template.chinaCityID ?? template.chinaPolicy?.cityTemplateID) == payroll.policy.cityTemplateID : template.policy.id == regional.selectedPolicy.id else { return nil }
        return template
    }
    func payrollRuleInputs(gross: Double, net: Double, basis: Double, for key: String? = nil, tax: Double? = nil, contributions: Double? = nil, currency: String? = nil) -> [String: Decimal] {
        let key = key ?? businessTodayKey
        let p = key.split(separator: "-").compactMap { Int($0) }
        var values: [String: Decimal] = ["baseGross": Decimal(gross), "baseNet": Decimal(net), "baseTimeValue": Decimal(basis),
            "baseTax": Decimal(tax ?? breakdown.individualIncomeTax), "baseContributions": Decimal(contributions ?? (breakdown.employeeSocialInsurance + breakdown.housingFund)),
            "basicSalary": Decimal(usesChinaPayroll ? baseSalary : regional.input.annualBase / 12), "annualBonus": Decimal(usesChinaPayroll ? PayrollCalculator.annualBonusGross(for: payroll.configuration) : regional.input.annualBonus),
            "age": Decimal(regional.input.age), "resident": regional.input.isTaxResident ? 1 : 0, "deduct": payroll.isEnabled ? 1 : 0,
            "periods": Decimal(regional.input.frequency.periods(hoursPerWeek: regional.input.hoursPerWeek)),
            "dailyHours": Decimal(Double(configuration.referenceMinutes(for: key)) / 60), "overtimeMultiplier": Decimal(overtimeMultiplier),
            "year": Decimal(p.first ?? 2026), "month": Decimal(p.count > 1 ? p[1] : 1), "today": Decimal(string: key.replacingOccurrences(of: "-", with: "")) ?? 0]
        if p.count == 3 { values["workdays"] = Decimal(workdays(year: p[0], month: p[1])) }
        values["taxYear"] = Decimal(usesChinaPayroll ? payroll.taxYear : regional.selectedPolicy.taxYear)
        values["employmentStart"] = Decimal((payroll.employmentStartYear * 10000) + (payroll.employmentStartMonth * 100) + 1)
        if let date = ChinaHolidayCalendar.date(key) {
            values["weekday"] = Decimal(workCalendar.component(.weekday, from: date))
            values["isWorkday"] = businessPlan.isScheduledWorkday(date, calendar: workCalendar) ? 1 : 0
        }
        let month = String(key.prefix(7)), year = String(key.prefix(4))
        values["workedHoursMonth"] = Decimal(reportRecords.filter { $0.id.hasPrefix(month) }.reduce(0) { $0 + $1.seconds } / 3600)
        values["overtimeHoursMonth"] = Decimal(reportRecords.filter { $0.id.hasPrefix(month) }.reduce(0) { $0 + $1.overtimeSeconds } / 3600)
        let date = ChinaHolidayCalendar.date(key) ?? Date()
        let start = workCalendar.date(byAdding: .month, value: -12, to: date) ?? date
        let startKey = WorkPlan.dayKey(start, calendar: workCalendar)
        for entry in payrollTemplates.library.ledger where entry.currency == (currency ?? activeCurrencyCode) && entry.date <= key {
            let prefix = "ledger_" + entry.tag
            values[prefix + "_all", default: 0] += entry.amount
            if entry.date.hasPrefix(year) { values[prefix + "_year", default: 0] += entry.amount }
            if entry.date.hasPrefix(month) { values[prefix + "_month", default: 0] += entry.amount }
            if entry.date > startKey { values[prefix + "_last12", default: 0] += entry.amount }
        }
        return values
    }
    func ruleAdjustedAmounts(gross: Double, net: Double, basis: Double, for key: String? = nil, program: PayrollRuleProgram? = nil, tax: Double? = nil, contributions: Double? = nil, currency: String? = nil, inputOverrides: [String: Decimal] = [:]) throws -> PayrollRuleAmounts {
        let usesActiveProgram = program == nil
        let program = program ?? activePayrollTemplate?.program ?? PayrollRuleProgram()
        guard !program.rules.isEmpty else { return PayrollRuleAmounts(gross: gross, cash: net, timeValue: basis, rows: []) }
        var inputs = payrollRuleInputs(gross: gross, net: net, basis: basis, for: key, tax: tax, contributions: contributions, currency: currency)
        if usesActiveProgram, let template = activePayrollTemplate {
            inputs.merge(payrollTemplates.library.personalInputValues[template.id] ?? [:], uniquingKeysWith: { _, new in new })
        }
        inputs.merge(inputOverrides, uniquingKeysWith: { _, new in new })
        let rows = try program.evaluate(inputs: inputs)
        var grossDelta: Decimal = 0, cashDelta: Decimal = 0, basisDelta: Decimal = 0
        var grossOverride: Decimal?, cashOverride: Decimal?, basisOverride: Decimal?
        for (rule, value) in rows {
            switch rule.role {
            case .value, .employer: break
            case .income: grossDelta += value; cashDelta += value; basisDelta += value
            case .tax, .contribution: cashDelta -= value; if payroll.isEnabled { basisDelta -= value }
            case .timeValue: basisDelta += value
            case .grossTotal: grossOverride = value
            case .cashTotal: cashOverride = value
            case .timeValueTotal: basisOverride = value
            }
        }
        func number(_ value: Decimal) throws -> Double {
            guard !value.isNaN, value >= 0, value <= 1_000_000_000_000 else { throw PayrollRuleProgram.failure("negative or excessive total") }
            return NSDecimalNumber(decimal: value).doubleValue
        }
        let adjustedGross = try number(grossOverride ?? (Decimal(gross) + grossDelta))
        let adjustedCash = try number(cashOverride ?? (Decimal(net) + cashDelta))
        let adjustedBasis: Double
        if let basisOverride { adjustedBasis = try number(basisOverride) }
        else if cashOverride != nil || grossOverride != nil {
            adjustedBasis = (payroll.isEnabled ? adjustedCash : adjustedGross) + (basis - (payroll.isEnabled ? net : gross)) + NSDecimalNumber(decimal: rows.filter { $0.0.role == .timeValue }.reduce(0) { $0 + $1.1 }).doubleValue
        } else { adjustedBasis = try number(Decimal(basis) + basisDelta) }
        guard adjustedBasis.isFinite, adjustedBasis >= 0 else { throw PayrollRuleProgram.failure("time value") }
        return PayrollRuleAmounts(gross: adjustedGross, cash: adjustedCash, timeValue: adjustedBasis, rows: rows)
    }
    var configuredTakeHome: Double {
        (try? ruleAdjustedAmounts(gross: breakdown.grossMonthlyIncome, net: breakdown.netMonthlyIncome, basis: breakdown.netMonthlyIncome).cash) ?? 0
    }
    func currentPayrollTemplate(name: String, locationID: String) -> PayrollTemplate {
        var policy = regional.selectedPolicy
        if usesChinaPayroll {
            policy.currency = "CNY"; policy.timeZone = regional.timeZoneID; policy.country = .china
            policy.taxYear = payroll.taxYear
            policy.city = CityPayrollTemplates.all.first { $0.id == payroll.policy.cityTemplateID }?.name ?? policy.city
            policy.taxes = [TaxLayer(id: "incomeTax", name: "ui.income_tax.de2ae4a1", allowance: 60_000, bands: PayrollCalculator.annualIncomeTaxBands)]
            policy.inputs = []
            policy.sources = (CityPayrollTemplates.all.first { $0.id == payroll.policy.cityTemplateID }?.sources ?? [])
                .filter { URL(string: $0.url)?.scheme == "https" }.map { PolicySource(title: $0.title, url: $0.url) }
        }
        var template = PayrollTemplate(id: UUID().uuidString, name: name, locationID: locationID, region: regional.region, policy: policy,
            chinaCityID: usesChinaPayroll ? payroll.policy.cityTemplateID : nil, chinaPolicy: usesChinaPayroll ? payroll.policy : nil,
            overtime: overtimePayRule, overtimeMultiplier: overtimeMultiplier, program: activePayrollTemplate?.program ?? PayrollRuleProgram(), calculationMode: activePayrollTemplate?.calculationMode ?? "regional", basedOn: activePayrollTemplate?.id)
        if usesChinaPayroll {
            template.employeeHousingFundRate = payroll.housingFundRate
            template.socialBaseFollowsSalary = payroll.contributionBase <= 0
            template.housingBaseFollowsSalary = payroll.housingFundBase <= 0
        }
        return template
    }
    func previewPayrollTemplate(_ template: PayrollTemplate) throws -> PayrollRuleAmounts {
        var c = configuration
        if let policy = template.chinaPolicy { c.payroll.policy = policy }
        else if let city = CityPayrollTemplates.all.first(where: { $0.id == template.chinaCityID }) { c = city.applying(to: c) }
        if let rate = template.employeeHousingFundRate { c.payroll.housingFundRate = rate }
        if template.socialBaseFollowsSalary == true { c.payroll.contributionBase = 0 }
        if template.housingBaseFollowsSalary == true { c.payroll.housingFundBase = 0 }
        let gross: Double, net: Double, tax: Double, contributions: Double
        if template.calculationMode == "rules" {
            gross = template.region == .china ? c.baseSalary + c.housingAllowance : (regional.input.annualBase + regional.input.annualBonus) / 12
            net = gross; tax = 0; contributions = 0
        } else if template.region == .china {
            let result = MainlandChinaPayrollModule(configuration: c.payroll).monthly(gross: c.baseSalary + c.housingAllowance)
            gross = result.grossMonthlyIncome; net = result.netMonthlyIncome
            tax = result.individualIncomeTax; contributions = result.employeeSocialInsurance + result.housingFund
        } else {
            let result = try InternationalPayrollCalculator().estimate(input: regional.input, policy: template.policy)
            gross = result.annualGross / 12; net = result.cashNet / 12
            tax = result.annualTax / 12; contributions = (result.employeeContributions + result.employeeDeductions) / 12
        }
        let benefit = withdrawableBenefits(region: template.region, currency: template.policy.currency).filter { $0.isConfigured && $0.includeInRate }.reduce(0) { $0 + $1.monthlyAmount }
        var calendar = workCalendar; calendar.timeZone = TimeZone(identifier: template.policy.timeZone) ?? workCalendar.timeZone
        var plan = businessPlan
        if template.region == .china { plan.dateOverrides = dateOverrides }
        else {
            let manual = regional.manualCalendars[template.region.rawValue + ":" + template.policy.subdivision] ?? [:]
            plan.dateOverrides = rhythm.observesPublicHolidays != false ? RegionalHolidayCalendar.shared.overrides(country: template.region.rawValue, subdivision: template.policy.subdivision, manual: manual) : manual
        }
        let date = calendar.date(bySettingHour: c.dayStartMinute / 60, minute: c.dayStartMinute % 60, second: 0, of: Date()) ?? Date()
        let business = Date() < date ? calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date() : Date()
        let year = calendar.component(.year, from: business), month = calendar.component(.month, from: business)
        let key = WorkPlan.dayKey(business, calendar: calendar)
        let overrides: [String: Decimal] = ["basicSalary": Decimal(template.region == .china ? c.baseSalary : regional.input.annualBase / 12),
            "annualBonus": Decimal(template.region == .china ? PayrollCalculator.annualBonusGross(for: c.payroll) : regional.input.annualBonus),
            "overtimeMultiplier": Decimal(template.overtimeMultiplier), "year": Decimal(year), "month": Decimal(month),
            "today": Decimal(string: key.replacingOccurrences(of: "-", with: "")) ?? 0,
            "taxYear": Decimal(template.region == .china ? c.payroll.taxYear : template.policy.taxYear),
            "workdays": Decimal(plan.regularWorkdays(year: year, month: month, calendar: calendar)),
            "weekday": Decimal(calendar.component(.weekday, from: business)), "isWorkday": plan.isScheduledWorkday(business, calendar: calendar) ? 1 : 0]
        let required = Set(template.program.parameters.filter(\.requiresInput).map(\.id))
        let personal = (payrollTemplates.library.personalInputValues[template.id] ?? [:]).filter { required.contains($0.key) }
        return try ruleAdjustedAmounts(gross: gross, net: net, basis: (payroll.isEnabled ? net : gross) + benefit, for: key,
                                       program: template.program, tax: tax, contributions: contributions, currency: template.policy.currency,
                                       inputOverrides: personal.merging(overrides, uniquingKeysWith: { _, new in new }))
    }

    func applyPayrollTemplate(_ template: PayrollTemplate, library: PayrollTemplateLibrary) throws {
        guard access.settingsUnlocked && !access.isDataLocked && !privacy.isPrivacyModeEnabled else { throw PayrollRuleProgram.failure("locked") }
        try template.validate(); try library.validate()
        let originalBusinessDay = businessTodayKey
        let historical = tracking.state.days.filter { $0.id < originalBusinessDay }
        let previous = configuration, previousRegion = regional.region, previousInput = regional.input
        let previousPolicy = regional.selectedPolicy, previousZone = regional.timeZoneID
        var candidate = configuration
        if let policy = template.chinaPolicy { candidate.payroll.policy = policy }
        else if let city = CityPayrollTemplates.all.first(where: { $0.id == template.chinaCityID }) { candidate = city.applying(to: candidate) }
        candidate.overtimePayRule = template.overtime; candidate.overtimeMultiplier = template.overtimeMultiplier
        if template.requiresOvertimeInput {
            guard let amount = library.personalInputValues[template.id]?[PayrollTemplate.overtimeInputID] else {
                throw DayPerkInputError(message: L10n.format("templates.required_input", L10n.text("rules.overtime.amount")))
            }
            candidate.overtimePayRule.dailyAmount = NSDecimalNumber(decimal: amount).doubleValue
        }
        if let rate = template.employeeHousingFundRate { candidate.payroll.housingFundRate = rate }
        if template.socialBaseFollowsSalary == true { candidate.payroll.contributionBase = 0 }
        if template.housingBaseFollowsSalary == true { candidate.payroll.housingFundBase = 0 }
        if template.region == .china,
           (template.socialBaseFollowsSalary == false && candidate.payroll.contributionBase <= 0 || template.housingBaseFollowsSalary == false && candidate.payroll.housingFundBase <= 0) {
            throw DayPerkInputError(message: L10n.text("templates.base_required"))
        }
        let oldCalendar = workCalendar
        var targetCalendar = oldCalendar; targetCalendar.timeZone = TimeZone(identifier: template.policy.timeZone) ?? oldCalendar.timeZone
        func wallTime(_ date: Date) -> Date {
            targetCalendar.date(bySettingHour: oldCalendar.component(.hour, from: date), minute: oldCalendar.component(.minute, from: date), second: 0, of: Date()) ?? date
        }
        candidate.startTime = wallTime(candidate.startTime); candidate.endTime = wallTime(candidate.endTime)
        candidate.timeZoneID = template.policy.timeZone
        if template.region == .china { candidate.currency = .cny }
        try Self.validate(candidate, requiresChinaPayroll: template.region == .china)
        _ = try previewPayrollTemplate(template)
        let folder = UserDataStore.directory.appendingPathComponent("Backups", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let backup = try AppDataBackup.create()
        try AppDataBackup.encrypted(backup).write(to: folder.appendingPathComponent("before-template-" + UUID().uuidString + ".dayperk"), options: .atomic)
        try UserDataStore.shared.performAtomicUpdate({
            isApplyingPayrollTemplate = true
            try payrollTemplates.save(library)
            try saveRegionalSettings(region: template.region, input: regional.input, policy: template.policy, timeZoneID: template.policy.timeZone)
            try saveConfiguration(candidate)
            isApplyingPayrollTemplate = false
            refreshPayroll()
            tracking.restorePastRecordSnapshots(historical, before: originalBusinessDay)
            if let actionError { throw PayrollRuleProgram.failure(actionError) }
        }, rollback: {
            self.isApplyingPayrollTemplate = true
            self.payrollTemplates.reload(); self.regional.reloadSelectedPolicy()
            try? self.saveRegionalSettings(region: previousRegion, input: previousInput, policy: previousPolicy, timeZoneID: previousZone)
            try? self.saveConfiguration(previous)
            self.isApplyingPayrollTemplate = false
            self.refreshPayroll()
            self.tracking.restorePastRecordSnapshots(historical, before: originalBusinessDay)
        })
    }
}

extension DayPerkModel {
    func invalidatePayrollRuleCalculation(_ message: String) {
        actionError = message
        var plan = tracking.plan
        plan.ratePerSecond = 0; plan.defaultDailyExpectedIncome = 0
        plan.dayRates = [:]; plan.expectedIncomes = [:]
        tracking.updatePlan(plan)
    }
}
