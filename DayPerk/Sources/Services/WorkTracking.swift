import AppKit
import Combine
import Foundation
import IOKit.pwr_mgt

struct WorkDayTotal: Codable, Identifiable, Equatable {
    var id: String
    var seconds: Double = 0
    var overtimeSeconds: Double = 0
    var earned: Double = 0
    var manualAdjustment: Double?
    var ratePerSecond: Double?
    var expectedIncome: Double?
    var overtimeMultiplier: Double?
    var grossRatePerSecond: Double?
    var referenceSeconds: Double?
    var currencyCode: String?
    var registeredDailyGross: Double?
    var settledAt: Date?
    var clockedInAt: Date?
    var scheduledStart: Date?
    var scheduledEnd: Date?
    var timeValueSeconds: Double?
    var leaveWork: [DateInterval]?
    var allocation: WorkAllocation?

    var effectiveTimeValueSeconds: Double { timeValueSeconds ?? seconds }

    func adjustedTimeValueSeconds(for duration: Double) -> Double? {
        timeValueSeconds.map { seconds > 0 ? $0 / seconds * duration : 0 }
    }

    var unpaidOvertimeSeconds: Double {
        guard let referenceSeconds, referenceSeconds.isFinite, referenceSeconds >= 0 else { return 0 }
        return max(0, seconds - referenceSeconds)
    }

    func trackingSummary(registeredOvertime: Bool) -> String {
        let title = registeredOvertime ? L10n.text("ui.overtime_tracked.3025c3ee") : L10n.text("ui.tracked.81c4bc02")
        let base = "\(title) \(WorkDurationInput.format(seconds))"
        return unpaidOvertimeSeconds > 0 ? base + L10n.format("ui.1.41fcf945", String(describing: WorkDurationInput.format(unpaidOvertimeSeconds))) : base
    }
}

enum WorkBreakMode: String, Codable, CaseIterable {
    case totalHours = "总休息时长"
    case timeRanges = "指定休息时段"
}

struct WorkBreak: Codable, Identifiable, Equatable {
    var id: UUID = .init()
    var startMinute: Int
    var endMinute: Int
}

struct WorkAutomationRules: Codable, Equatable {
    var caffeineStartsWork = false
    var caffeineStopsWork = false
    var caffeineBuffer = false
    var lockPausesWork = false
    var unlockStartsWork = false
    var discardShortSessions = true
    var bridgeShortPauses = true
    var pauseOnSystemLock = false
    var caffeineOffOnSystemLock = false
    var tapProtectionSeconds: Int?
    var protectionInterval: TimeInterval { TimeInterval(min(300, max(1, tapProtectionSeconds ?? 10))) }
    func validate() throws {
        if let seconds = tapProtectionSeconds, !(1 ... 300).contains(seconds) {
            throw DayPerkInputError(message: L10n.text("automation.invalid_seconds"))
        }
    }
}

enum DayArrangement: String, CaseIterable, Identifiable {
    case automatic = "ui.follow_weekday.da8940f4"
    case makeup = "ui.make_up_workday.07f65c10"
    case rest = "ui.day_off.384ea035"
    case overtime = "ui.overtime_day.7623c214"
    var id: Self { self }
    var title: String { L10n.text(rawValue) }
}

struct WorkPlan {
    var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    var dateOverrides: [String: Bool] = [:]
    var startMinute: Int = 510
    var endMinute: Int = 1050
    var ratePerSecond: Double = 0
    var overtimeMultiplier: Double = 2
    var breakPeriods: [WorkBreak] = []
    var linkCaffeine = false
    var overtimeDates: [String: Double] = [:]
    var dayRates: [String: Double] = [:]
    var dayStartMinute: Int = 240
    var expectedIncomes: [String: Double] = [:]
    var grossRatePerSecond: Double = 0
    var dayGrossRates: [String: Double] = [:]
    var defaultDailyExpectedIncome: Double = 0
    var referenceSeconds: Double = 8 * 3600
    var rhythm = WorkRhythm()
    var currencyCode = "CNY"
    var automation = WorkAutomationRules()
    var registeredDailyGross: Double?
    var leaveDays: [String: LeaveDay] = [:]
    var ratesIncludeOvertime = false
    var leaveGain = LeaveGainPolicy()

    func schedule(for key: String) -> DayWorkSchedule {
        rhythm.schedule(for: key, fallback: DayWorkSchedule(startMinute: startMinute, endMinute: endMinute,
            breakMode: breakPeriods.isEmpty ? .totalHours : .timeRanges,
            breakMinutes: max(0, (endMinute - startMinute + 1440) % 1440 - Int(referenceSeconds / 60)), breaks: breakPeriods))
    }

    func scheduledReferenceSeconds(for key: String) -> Double {
        if let schedule = rhythm.customSchedule(for: key) { return Double(schedule.referenceMinutes * 60) }
        return referenceSeconds
    }

    func leaveSummary(for key: String, calendar: Calendar? = nil) -> LeaveSummary {
        let full = scheduledReferenceSeconds(for: key)
        guard let day = leaveDays[key] else { return LeaveSummary(scheduledSeconds: full) }
        let shift = schedule(for: key)
        let split = day.boundaryMinute ?? 720
        let first = min(full, Double(shift.morningReferenceMinutes(boundary: split) * 60))
        let last = full - first
        let enabled = leaveGain.history[key] ?? leaveGain.enabled
        let morning = day.morning == .paid && (day.morningGain ?? enabled)
        let afternoon = day.afternoon == .paid && (day.afternoonGain ?? enabled)
        let paid = (day.morning == .paid ? first : 0) + (day.afternoon == .paid ? last : 0)
        let gain = (morning ? first : 0) + (afternoon ? last : 0)
        var boundary: Date?
        if let calendar, let start = scheduledInterval(for: key, calendar: calendar)?.start {
            boundary = calendar.date(byAdding: .minute, value: shift.offset(split), to: start)
        }
        return LeaveSummary(gainSeconds: gain, excludedSeconds: paid - gain, scheduledSeconds: full,
            morningGain: morning, afternoonGain: afternoon, boundary: boundary, paidSeconds: paid,
            unpaidSeconds: (day.morning == .unpaid ? first : 0) + (day.afternoon == .unpaid ? last : 0),
            paidDays: day.paidFraction, unpaidDays: day.unpaidFraction)
    }

    func timeValueRate(dailyIncome: Double, for key: String) -> Double {
        let seconds = leaveSummary(for: key).rateSeconds
        return seconds > 0 ? dailyIncome / seconds : 0
    }

    func referenceSeconds(for key: String) -> Double {
        guard let leave = leaveDays[key] else { return scheduledReferenceSeconds(for: key) }
        let schedule = schedule(for: key)
        let morning = Double(schedule.morningReferenceMinutes(boundary: leave.boundaryMinute ?? 720) * 60)
        let afternoon = max(0, scheduledReferenceSeconds(for: key) - morning)
        return (leave.morning == nil ? morning : 0) + (leave.afternoon == nil ? afternoon : 0)
    }

    func expectedWorkSeconds(for day: WorkDayTotal, calendar: Calendar, preservingExisting: Bool = true) -> Double {
        let parts = day.id.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return 0 }
        let hasBudget = isScheduledWorkday(date, calendar: calendar) || overtimeDates[day.id] != nil
        let planned = hasBudget ? max(0, referenceSeconds(for: day.id)) : 0

        if preservingExisting, let frozen = day.referenceSeconds, frozen.isFinite, frozen >= 0,
           hasBudget || (day.expectedIncome ?? 0) > 0 || day.overtimeSeconds > 0 || (day.overtimeMultiplier ?? 0) > 0 { return frozen }
        return planned
    }

    func isOnLeave(_ date: Date, calendar: Calendar) -> Bool {
        let key = businessDayKey(date, calendar: calendar)
        guard let leave = leaveDays[key] else { return false }
        let schedule = schedule(for: key)
        var minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if minute < dayStartMinute { minute += 1440 }
        let offset = min(schedule.spanMinutes, max(0, minute - shiftBounds(for: date, calendar: calendar).start))
        let firstHalf = offset < min(schedule.spanMinutes, schedule.offset(leave.boundaryMinute ?? 720))
        return firstHalf ? leave.morning != nil : leave.afternoon != nil
    }

    func shiftBounds(for date: Date, calendar: Calendar) -> (start: Int, end: Int, breaks: [Range<Int>]) {
        let schedule = schedule(for: businessDayKey(date, calendar: calendar))
        let start = schedule.startMinute < dayStartMinute ? schedule.startMinute + 1440 : schedule.startMinute
        return (start, start + schedule.spanMinutes, schedule.breakMode == .timeRanges ? schedule.breakRanges.map { ($0.lowerBound + start) ..< ($0.upperBound + start) } : [])
    }

    func scheduledInterval(for key: String, calendar: Calendar) -> DateInterval? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { return nil }
        let shift = schedule(for: key)
        let start = shift.startMinute < dayStartMinute ? shift.startMinute + 1440 : shift.startMinute
        func point(_ minute: Int) -> Date? {
            guard let date = calendar.date(byAdding: .day, value: minute / 1440, to: day) else { return nil }
            return calendar.date(bySettingHour: minute % 1440 / 60, minute: minute % 60, second: 0, of: date)
        }
        guard let first = point(start), let last = point(start + shift.spanMinutes), last > first else { return nil }
        return DateInterval(start: first, end: last)
    }

    func timeValueMultiplier(for key: String) -> Double {
        ratesIncludeOvertime ? 1 : overtimeDateMultiplier(for: key)
    }

    func overtimeDateMultiplier(for key: String) -> Double {
        guard let multiplier = overtimeDates[key], multiplier.isFinite, multiplier > 0, multiplier <= 99999 else { return 1 }
        return multiplier
    }

    func weightedTimeValueSeconds(_ seconds: Double, for key: String) -> Double? {
        let multiplier = timeValueMultiplier(for: key)
        return multiplier == 1 ? nil : seconds * multiplier
    }

    func amount(for day: WorkDayTotal) -> Double {
        max(0, day.effectiveTimeValueSeconds * (dayRates[day.id] ?? ratePerSecond) + (day.manualAdjustment ?? 0))
    }

    func registeredOvertimeGross(for day: WorkDayTotal, rate: Double) -> Double {
        if let multiplier = day.overtimeMultiplier {
            if let daily = day.registeredDailyGross { return day.overtimeSeconds > 0 ? daily * multiplier : 0 }
            return min(day.overtimeSeconds, day.referenceSeconds ?? day.overtimeSeconds) * multiplier * (day.grossRatePerSecond ?? rate)
        }
        guard let multiplier = overtimeDates[day.id] else { return 0 }
        if let daily = registeredDailyGross { return day.seconds > 0 ? daily * multiplier : 0 }
        return min(day.seconds, referenceSeconds(for: day.id)) * multiplier * (day.grossRatePerSecond ?? rate)
    }

    func isWorkday(_ date: Date, calendar: Calendar) -> Bool {
        if overtimeDates[businessDayKey(date, calendar: calendar)] != nil {
            return true
        }
        return isRegularWorkday(date, calendar: calendar)
    }

    func regularWorkdays(year: Int, month: Int, calendar: Calendar) -> Int {
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)),
              let range = calendar.range(of: .day, in: .month, for: start) else { return 0 }
        return range.filter { day in
            guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return false }
            return isScheduledWorkday(date, calendar: calendar)
        }.count
    }

    func monthlyReferenceSeconds(year: Int, month: Int, calendar: Calendar) -> Double {
        guard let start = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: start) else { return 0 }
        return range.reduce(0) { total, day in
            guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)),
                  isScheduledWorkday(date, calendar: calendar) else { return total }
            return total + max(0, scheduledReferenceSeconds(for: Self.dayKey(date, calendar: calendar)))
        }
    }

    func isScheduledWorkday(_ date: Date, calendar: Calendar) -> Bool {
        dateOverrides[Self.dayKey(date, calendar: calendar)] ?? (rhythm.enabled ? rhythm.isWorkday(date, calendar: calendar) : weekdays.contains(calendar.component(.weekday, from: date)))
    }

    func canMakeupWorkday(_ date: Date, calendar: Calendar) -> Bool {
        let key = Self.dayKey(date, calendar: calendar)
        return leaveDays[key]?.isEmpty == false || (overtimeDates[key] == nil && !isScheduledWorkday(date, calendar: calendar))
    }

    func isRegularWorkday(_ date: Date, calendar: Calendar) -> Bool {
        let start = businessDayStart(for: date, calendar: calendar)
        return isScheduledWorkday(start, calendar: calendar)
    }

    func isWithinWorkHours(_ date: Date, calendar: Calendar) -> Bool {
        var minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if minute < dayStartMinute { minute += 1440 }
        let bounds = shiftBounds(for: date, calendar: calendar)
        let buffer = automation.caffeineBuffer ? 30 : 0
        return isWorkday(date, calendar: calendar) && minute >= bounds.start - buffer && minute <= bounds.end + buffer
            && !bounds.breaks.contains { $0.contains(minute) } && !isOnLeave(date, calendar: calendar)
    }

    func canClockOut(_ date: Date, calendar: Calendar) -> Bool {
        isWorkday(date, calendar: calendar) && referenceSeconds(for: businessDayKey(date, calendar: calendar)) > 0
    }

    func hasReachedShiftEnd(_ date: Date, calendar: Calendar) -> Bool {
        let start = calendar.startOfDay(for: businessDayStart(for: date, calendar: calendar))
        let offset = shiftBounds(for: date, calendar: calendar).end
        guard let day = calendar.date(byAdding: .day, value: offset / 1440, to: start),
              let end = calendar.date(bySettingHour: offset / 60 % 24, minute: offset % 60, second: 0, of: day) else { return false }
        return date >= end
    }

    func isNearRestStart(_ date: Date, calendar: Calendar) -> Bool {
        let bounds = shiftBounds(for: date, calendar: calendar)
        let starts = bounds.breaks.filter { !isNearBoundary(date, minutes: [$0.upperBound], calendar: calendar) }.map(\.lowerBound)
        return isNearBoundary(date, minutes: [bounds.end] + starts, calendar: calendar)
    }

    func isNearRestEnd(_ date: Date, calendar: Calendar) -> Bool {
        let bounds = shiftBounds(for: date, calendar: calendar)
        return isNearBoundary(date, minutes: [bounds.start] + bounds.breaks.map(\.upperBound), calendar: calendar)
    }

    private func isNearBoundary(_ date: Date, minutes: [Int], calendar: Calendar) -> Bool {
        guard isWorkday(date, calendar: calendar) else { return false }
        func businessMinute(_ value: Int) -> Double { Double(value < dayStartMinute ? value + 1440 : value) }
        let minute = businessMinute(calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date))
            + Double(calendar.component(.second, from: date)) / 60
        return minutes.contains { boundary in
            let end = businessMinute(boundary)
            return abs(minute - end) <= 30
        }
    }

    func businessDayStart(for date: Date, calendar: Calendar) -> Date {
        let minute = min(1439, max(0, dayStartMinute))
        let midnight = calendar.startOfDay(for: date)
        let start = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: midnight) ?? midnight
        if date >= start {
            return start
        }
        let previous = calendar.date(byAdding: .day, value: -1, to: midnight) ?? midnight
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: previous) ?? previous
    }

    func businessDayKey(_ date: Date, calendar: Calendar) -> String {
        Self.dayKey(businessDayStart(for: date, calendar: calendar), calendar: calendar)
    }

    func expectedIncome(for key: String, calendar: Calendar) -> Double {
        if let value = expectedIncomes[key] {
            return value
        }
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let day = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) else { return 0 }
        let hasBudget = isScheduledWorkday(day, calendar: calendar) || overtimeDates[key] != nil
        return hasBudget && referenceSeconds > 0 ? defaultDailyExpectedIncome * (leaveDays[key]?.payableFraction ?? 1) * timeValueMultiplier(for: key) : 0
    }

    func stamp(_ day: inout WorkDayTotal, calendar: Calendar, preservingExisting: Bool = false) {
        let usesPlanCurrency = !preservingExisting || (day.currencyCode ?? "CNY") == currencyCode
        if !preservingExisting {
            day.referenceSeconds = referenceSeconds(for: day.id); day.currencyCode = currencyCode
            day.registeredDailyGross = registeredDailyGross
            let shift = scheduledInterval(for: day.id, calendar: calendar)
            day.scheduledStart = shift?.start; day.scheduledEnd = shift?.end
        }
        if !preservingExisting || day.ratePerSecond == nil {
            if preservingExisting && day.effectiveTimeValueSeconds > 0 {
                day.ratePerSecond = max(0, (day.earned - (day.manualAdjustment ?? 0)) / day.effectiveTimeValueSeconds)
            } else if usesPlanCurrency {
                day.ratePerSecond = dayRates[day.id] ?? ratePerSecond
            }
        }
        if usesPlanCurrency, !preservingExisting || day.expectedIncome == nil {
            day.expectedIncome = expectedIncome(for: day.id, calendar: calendar)
        }
        if usesPlanCurrency, !preservingExisting || day.overtimeMultiplier == nil {
            day.overtimeMultiplier = overtimeDates[day.id] ?? (preservingExisting && day.overtimeSeconds > 0 ? overtimeMultiplier : 0)
        }
        if usesPlanCurrency, !preservingExisting || day.grossRatePerSecond == nil {
            day.grossRatePerSecond = dayGrossRates[day.id] ?? grossRatePerSecond
        }
    }

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}

struct PaydayRule: Codable, Equatable {
    var usesLastDay = true
    var day = 10
    var advanceOnRestDay = false

    func displayDate(on date: Date, plan: WorkPlan, calendar: Calendar) -> Date? {
        var currentMonth: Date?
        for offset in 0 ... (advanceOnRestDay ? 1 : 0) {
            guard let month = calendar.date(byAdding: .month, value: offset, to: date),
                  let payday = self.date(year: calendar.component(.year, from: month),
                      month: calendar.component(.month, from: month), plan: plan, calendar: calendar) else { continue }
            if offset == 0 { currentMonth = payday }
            if calendar.isDate(date, inSameDayAs: payday) { return payday }
        }
        return currentMonth
    }

    func date(year: Int, month: Int, plan: WorkPlan, calendar: Calendar) -> Date? {
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)),
              let days = calendar.range(of: .day, in: .month, for: first),
              var result = calendar.date(from: DateComponents(year: year, month: month, day: usesLastDay ? days.count : min(days.count, max(1, day)), hour: 12)) else { return nil }
        guard advanceOnRestDay else { return result }

        for _ in 0 ..< 370 {
            if plan.isScheduledWorkday(result, calendar: calendar) {
                return result
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: result) else { return nil }
            result = previous
        }
        return nil
    }
}

struct WorkPause: Codable, Equatable {
    var at: Date
    var days: [WorkDayTotal]
    var sessionStartedAt: Date?
    var sessionBaseline: [WorkDayTotal]?
}

struct WorkTrackingState: Codable, Equatable {
    var caffeineEnabled = false
    var isWorking = false
    var lastTick: Date?
    var days: [WorkDayTotal] = []
    var sessionStartedAt: Date?
    var sessionBaseline: [WorkDayTotal]?
    var pendingPause: WorkPause?
    var pendingClockOut: WorkPause?
    var securedSurplusDay: String?
    var activeWorkday: String?
    var lastWorkday: String?
    var lastStoppedAt: Date?

    func hasStartedWork(on dayKey: String) -> Bool {
        if activeWorkday == dayKey || lastWorkday == dayKey { return true }
        return days.contains { $0.id == dayKey && hasStartedWork(on: $0) }
    }
    func hasStartedWork(on day: WorkDayTotal) -> Bool {
        activeWorkday == day.id || lastWorkday == day.id || day.clockedInAt != nil || day.seconds > 0 || day.settledAt != nil
    }
    func workdayKey(at now: Date, plan: WorkPlan, calendar: Calendar) -> String {
        if let workday = activeWorkday ?? lastWorkday, isWorking || lastStoppedAt.map({
            (0 ... plan.automation.protectionInterval).contains(now.timeIntervalSince($0))
        }) == true {
            return workday
        }
        return plan.businessDayKey(now, calendar: calendar)
    }

    mutating func checkDepartureSurplus(at now: Date, plan: WorkPlan, calendar: Calendar) {
        let key = workdayKey(at: now, plan: plan, calendar: calendar)
        guard securedSurplusDay != key, let shift = plan.scheduledInterval(for: key, calendar: calendar),
              plan.isWorkday(shift.start, calendar: calendar) else { return }
        let remaining = shift.end.timeIntervalSince(now)
        let rate = (plan.dayRates[key] ?? plan.ratePerSecond) * plan.timeValueMultiplier(for: key)
        let expected = plan.expectedIncome(for: key, calendar: calendar)
        let earned = days.first { $0.id == key }?.earned ?? 0
        guard (0 ... 1800).contains(remaining), rate.isFinite, rate > 0,
              expected.isFinite, earned.isFinite else { return }

        if expected - earned - remaining * rate > 1800 * rate {
            securedSurplusDay = key
        }
    }

    func isSettled(at date: Date, plan: WorkPlan, calendar: Calendar) -> Bool {
        days.first { $0.id == workdayKey(at: date, plan: plan, calendar: calendar) }?.settledAt != nil
    }

    mutating func finishToday(at now: Date, plan: WorkPlan, calendar: Calendar) {
        accrue(until: now, plan: plan, calendar: calendar)
        let key = workdayKey(at: now, plan: plan, calendar: calendar)
        guard !isSettled(at: now, plan: plan, calendar: calendar) else { return }
        pendingClockOut = isWorking ? WorkPause(at: now, days: days, sessionStartedAt: sessionStartedAt, sessionBaseline: sessionBaseline) : nil
        if !days.contains(where: { $0.id == key }) { days.append(WorkDayTotal(id: key)) }
        if let i = days.firstIndex(where: { $0.id == key }), days[i].settledAt == nil {
            plan.stamp(&days[i], calendar: calendar)
            days[i].timeValueSeconds = plan.weightedTimeValueSeconds(days[i].seconds, for: key)
            days[i].earned = plan.amount(for: days[i])
            days[i].settledAt = now
        }

        isWorking = false; lastTick = nil
        activeWorkday = nil; lastWorkday = key; lastStoppedAt = now
        sessionStartedAt = nil; sessionBaseline = nil; pendingPause = nil
    }

    mutating func setWorking(_ enabled: Bool, at now: Date, plan: WorkPlan, calendar: Calendar) {
        guard enabled != isWorking else { return }
        accrue(until: now, plan: plan, calendar: calendar)
        if enabled {
            let key = workdayKey(at: now, plan: plan, calendar: calendar)
            let previousKey = activeWorkday ?? lastWorkday
            activeWorkday = key; lastStoppedAt = nil
            if plan.automation.bridgeShortPauses, let pause = pendingClockOut,
               (0 ... plan.automation.protectionInterval).contains(now.timeIntervalSince(pause.at)),
               (previousKey ?? plan.businessDayKey(pause.at, calendar: calendar)) == key {
                days = pause.days; sessionStartedAt = pause.sessionStartedAt; sessionBaseline = pause.sessionBaseline
                isWorking = true; lastTick = pause.at; pendingClockOut = nil; pendingPause = nil
                reprice(using: plan, at: now, calendar: calendar)
                accrue(until: now, plan: plan, calendar: calendar)
                return
            }
            pendingClockOut = nil
            if let i = days.firstIndex(where: { $0.id == key }), days[i].settledAt != nil {
                days[i].settledAt = nil
                reprice(using: plan, at: now, calendar: calendar)
            }
            if plan.automation.bridgeShortPauses, let pause = pendingPause,
               (0 ... plan.automation.protectionInterval).contains(now.timeIntervalSince(pause.at)),
               (previousKey ?? plan.businessDayKey(pause.at, calendar: calendar)) == key {
                days = pause.days
                sessionStartedAt = pause.sessionStartedAt
                sessionBaseline = pause.sessionBaseline
                isWorking = true
                lastTick = pause.at
                accrue(until: now, plan: plan, calendar: calendar)
            } else {
                sessionStartedAt = now
                sessionBaseline = days
            }
            pendingPause = nil
            if let index = days.firstIndex(where: { $0.id == key }) {
                if days[index].clockedInAt == nil { days[index].clockedInAt = now }
            } else {
                var day = WorkDayTotal(id: key, clockedInAt: now)
                plan.stamp(&day, calendar: calendar)
                days.append(day)
            }
        } else {
            lastWorkday = activeWorkday
            lastStoppedAt = now
            pendingPause = WorkPause(at: now, days: days, sessionStartedAt: sessionStartedAt, sessionBaseline: sessionBaseline)
            if plan.automation.discardShortSessions, let start = sessionStartedAt, (0 ... plan.automation.protectionInterval).contains(now.timeIntervalSince(start)), let baseline = sessionBaseline {
                days = baseline
            }
            sessionStartedAt = nil
            sessionBaseline = nil
        }
        isWorking = enabled
        lastTick = enabled ? now : nil
    }

    mutating func setCaffeine(_ enabled: Bool, at now: Date, plan: WorkPlan, calendar: Calendar, triggerAutomation: Bool = true) {
        guard enabled != caffeineEnabled else { return }
        accrue(until: now, plan: plan, calendar: calendar)
        caffeineEnabled = enabled
        if triggerAutomation, plan.linkCaffeine, !(enabled && isSettled(at: now, plan: plan, calendar: calendar)), (enabled && plan.automation.caffeineStartsWork && plan.isWithinWorkHours(now, calendar: calendar)) || (!enabled && plan.automation.caffeineStopsWork && plan.isWorkday(now, calendar: calendar) && !plan.isWithinWorkHours(now, calendar: calendar)) {
            setWorking(enabled, at: now, plan: plan, calendar: calendar)
        }
    }

    mutating func suspend(at now: Date, plan: WorkPlan, calendar: Calendar) {
        if plan.automation.caffeineOffOnSystemLock { caffeineEnabled = false }
        if plan.automation.pauseOnSystemLock { setWorking(false, at: now, plan: plan, calendar: calendar) }
        pendingPause = nil; pendingClockOut = nil
    }

    mutating func accrue(until now: Date, plan: WorkPlan, calendar: Calendar) {
        guard isWorking, let previous = lastTick, now > previous else { return }
        let key = activeWorkday ?? plan.businessDayKey(previous, calendar: calendar)
        activeWorkday = key
        let index: Int
        if let existing = days.firstIndex(where: { $0.id == key }) {
            index = existing
        } else {
            days.append(WorkDayTotal(id: key, referenceSeconds: plan.referenceSeconds(for: key))); index = days.count - 1
        }
        plan.stamp(&days[index], calendar: calendar)
        let elapsed = now.timeIntervalSince(previous)
        if (plan.leaveDays[key]?.paidFraction ?? 0) > 0 {
            var intervals = days[index].leaveWork ?? []
            let start = intervals.last?.end == previous ? intervals.removeLast().start : previous
            intervals.append(DateInterval(start: start, end: now))
            days[index].leaveWork = intervals
        }
        days[index].seconds += elapsed
        days[index].timeValueSeconds = plan.weightedTimeValueSeconds(days[index].seconds, for: key)
        days[index].overtimeSeconds = plan.overtimeDates[key] == nil ? 0 : days[index].seconds
        days[index].earned = plan.amount(for: days[index])
        lastTick = now
    }

    mutating func reprice(using plan: WorkPlan, previousPlan: WorkPlan? = nil, at now: Date, calendar: Calendar, refreshHistory: Bool = false, leaveChangedDays: Set<String> = [], updateCurrentDay: Bool = false, correctedDays: Set<String> = []) {
        let currentKey = workdayKey(at: now, plan: plan, calendar: calendar)
        func update(_ totals: inout [WorkDayTotal]) {
            for i in totals.indices {
                let sameCurrency = (totals[i].currencyCode ?? "CNY") == plan.currencyCode
                let migratesWeightedToday = plan.ratesIncludeOvertime && sameCurrency && totals[i].id == currentKey
                    && totals[i].timeValueSeconds != nil
                let shouldReprice = ((refreshHistory || correctedDays.contains(totals[i].id)) && sameCurrency)
                    || (totals[i].id == currentKey && (totals[i].settledAt == nil || updateCurrentDay))
                    || migratesWeightedToday

                plan.stamp(&totals[i], calendar: calendar, preservingExisting: !shouldReprice)
                if leaveChangedDays.contains(totals[i].id), sameCurrency {
                    totals[i].referenceSeconds = plan.referenceSeconds(for: totals[i].id)
                    let key = totals[i].id
                    if previousPlan?.leaveDays[key] == nil || previousPlan?.leaveDays[key]?.payableFraction != plan.leaveDays[key]?.payableFraction {
                        totals[i].expectedIncome = plan.expectedIncome(for: key, calendar: calendar)
                    }
                    if !shouldReprice, let previousPlan, let rate = totals[i].ratePerSecond {
                        let before = previousPlan.leaveSummary(for: key).rateSeconds
                        let after = plan.leaveSummary(for: key).rateSeconds
                        if before != after && before > 0 && after > 0 {
                            let updated = rate * before / after
                            totals[i].ratePerSecond = updated
                            totals[i].earned = max(0, totals[i].effectiveTimeValueSeconds * updated + (totals[i].manualAdjustment ?? 0))
                        }
                    }
                }
                if shouldReprice {
                    if !correctedDays.contains(totals[i].id) && !leaveChangedDays.contains(totals[i].id) && !migratesWeightedToday { totals[i].manualAdjustment = nil }
                    if totals[i].id == currentKey || plan.ratesIncludeOvertime {
                        totals[i].timeValueSeconds = plan.weightedTimeValueSeconds(totals[i].seconds, for: currentKey)
                    }
                    totals[i].overtimeSeconds = plan.overtimeDates[totals[i].id] == nil ? 0 : totals[i].seconds
                    totals[i].earned = plan.amount(for: totals[i])
                }
            }
        }
        update(&days)
        if var pause = pendingPause {
            update(&pause.days)
            if var baseline = pause.sessionBaseline {
                update(&baseline); pause.sessionBaseline = baseline
            }
            pendingPause = pause
        }
        if var clockOut = pendingClockOut {
            update(&clockOut.days)
            if var baseline = clockOut.sessionBaseline { update(&baseline); clockOut.sessionBaseline = baseline }
            pendingClockOut = clockOut
        }
        if var baseline = sessionBaseline {
            update(&baseline)
            sessionBaseline = baseline
        }
        checkDepartureSurplus(at: now, plan: plan, calendar: calendar)
    }

    mutating func replaceCorrectedDay(_ day: WorkDayTotal, allocationOnly: Bool = false) {
        func replace(_ values: inout [WorkDayTotal]) {
            if let i = values.firstIndex(where: { $0.id == day.id }) {
                if allocationOnly { values[i].allocation = day.allocation }
                else { values[i] = day }
            } else if !allocationOnly { values.append(day); values.sort { $0.id < $1.id } }
        }
        replace(&days)
        if var baseline = sessionBaseline { replace(&baseline); sessionBaseline = baseline }
        if var pause = pendingPause {
            replace(&pause.days)
            if var baseline = pause.sessionBaseline { replace(&baseline); pause.sessionBaseline = baseline }
            pendingPause = pause
        }
        if var clockOut = pendingClockOut {
            replace(&clockOut.days)
            if var baseline = clockOut.sessionBaseline { replace(&baseline); clockOut.sessionBaseline = baseline }
            pendingClockOut = clockOut
        }
    }

    mutating func recoverAfterRelaunch(discardShortSessions: Bool = true, protectionInterval: TimeInterval = 10) {
        if isWorking { lastWorkday = activeWorkday; lastStoppedAt = lastTick }
        if discardShortSessions, let start = sessionStartedAt, let tick = lastTick,
           (0 ... protectionInterval).contains(tick.timeIntervalSince(start)), let baseline = sessionBaseline
        {
            days = baseline
        }
        sessionStartedAt = nil
        sessionBaseline = nil
        pendingPause = nil
        pendingClockOut = nil
        isWorking = false
        caffeineEnabled = false
        lastTick = nil
    }
}

enum WorkControlOrigin {
    case manual, automation, status, clockOut
}

final class WorkTrackingController: ObservableObject {
    @Published private(set) var state: WorkTrackingState { didSet { syncNapActivity() } }
    @Published private(set) var errorMessage: String?
    var plan = WorkPlan()
    var shouldBridgePause: (() -> Bool)?
    var allowsDirectWorkControl: (() -> Bool)?
    var stateDidChange: ((WorkTrackingState, Date) -> Void)?
    private let defaults: any UserDataPreferences
    private(set) var calendar: Calendar
    private var timer: Timer?
    private var assertion: IOPMAssertionID?
    private var napActivity: NSObjectProtocol?
    private var observesSystem = false
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var lastSavedAt = Date.distantPast
    private var persistedState: WorkTrackingState?
    private(set) var resumedForUpdate = false
    private var continuingUpdate = false
    private var importedCaffeine = false

    init(defaults: any UserDataPreferences = UserDataStore.shared, calendar: Calendar = .current, observeSystem: Bool = true, restoringBackup: Bool = false, continueUpdate: Bool = false) {
        self.defaults = defaults
        self.calendar = calendar
        state = defaults.stored(WorkTrackingState.self, forKey: "manualWorkTrackingV1") ?? WorkTrackingState()
        let rules = defaults.stored(WorkAutomationRules.self, forKey: "dayperkAutomationRules") ?? WorkAutomationRules()
        let recordsStatuses = defaults.stored(WorkStatusData.self, forKey: WorkStatusController.storageKey) { try $0.validate() }?.enabled == true
        if restoringBackup {
            importedCaffeine = state.caffeineEnabled
            state.caffeineEnabled = false
            state.lastTick = state.isWorking ? Date() : nil
            state.sessionStartedAt = nil; state.sessionBaseline = nil; state.pendingPause = nil; state.pendingClockOut = nil
        } else if continueUpdate, state.isWorking, let tick = state.lastTick,
                  (0 ... 600).contains(Date().timeIntervalSince(tick)) {
            resumedForUpdate = true
            continuingUpdate = true
        } else { state.recoverAfterRelaunch(discardShortSessions: rules.discardShortSessions && !recordsStatuses, protectionInterval: rules.protectionInterval) }
        persist()
        guard observeSystem else { return }
        observesSystem = true
        syncNapActivity()
        let ticker = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(ticker, forMode: .common)
        timer = ticker
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            let observer = workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.suspend() }
            observers.append((workspace, observer))
        }
        let distributed = DistributedNotificationCenter.default()
        let lock = distributed.addObserver(forName: NSNotification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.suspend() }
        observers.append((distributed, lock))
    }

    deinit {
        timer?.invalidate()
        if let napActivity { ProcessInfo.processInfo.endActivity(napActivity) }
        observers.forEach { $0.0.removeObserver($0.1) }
        if let assertion {
            IOPMAssertionRelease(assertion)
        }
    }

    func checkpoint(at now: Date = Date()) { state.accrue(until: now, plan: plan, calendar: calendar); persist(at: now) }

    func resumeImportedControls(at now: Date = Date()) {
        var working = state.isWorking
        if working, let imported = state.activeWorkday, imported != plan.businessDayKey(now, calendar: calendar) {
            state.lastWorkday = imported; state.activeWorkday = nil; state.lastStoppedAt = nil
            working = false
        }
        if importedCaffeine { setCaffeine(true, at: now, triggerAutomation: false) }
        state.isWorking = working; state.lastTick = working ? now : nil
        state.sessionStartedAt = nil; state.sessionBaseline = nil; state.pendingPause = nil
        persist(at: now)
    }

    func discardForRestore() { timer?.invalidate(); timer = nil; releaseAssertion() }

    func updateCalendar(_ value: Calendar, at now: Date = Date()) {
        guard value != calendar else { return }
        if continuingUpdate { calendar = value; return }
        state.accrue(until: now, plan: plan, calendar: calendar)
        state.pendingPause = nil; state.pendingClockOut = nil
        state.sessionStartedAt = nil; state.sessionBaseline = nil
        state.lastStoppedAt = nil
        calendar = value
        persist(at: now)
    }

    func updatePlan(_ newPlan: WorkPlan, at now: Date = Date(), leaveChangedDays: Set<String> = [], updateCurrentDay: Bool = false) {
        state.accrue(until: now, plan: continuingUpdate ? newPlan : plan, calendar: calendar)
        continuingUpdate = false
        state.reprice(using: newPlan, previousPlan: plan, at: now, calendar: calendar, leaveChangedDays: leaveChangedDays, updateCurrentDay: updateCurrentDay)
        plan = newPlan
        persist(at: now)
    }

    func refreshHistory(at now: Date = Date()) {
        state.accrue(until: now, plan: plan, calendar: calendar)
        state.reprice(using: plan, at: now, calendar: calendar, refreshHistory: true)
        persist(at: now)
    }

    func correctToday(seconds: Double, allocation: WorkAllocation? = nil, at now: Date = Date()) throws {
        guard seconds.isFinite, (0 ... Double(WorkDurationInput.maximumSeconds)).contains(seconds) else {
            throw DayPerkInputError(message: L10n.text("ui.enter_a_valid_duration_of_no_more_t.6e00b440"))
        }
        var next = state
        next.accrue(until: now, plan: plan, calendar: calendar)
        let key = next.workdayKey(at: now, plan: plan, calendar: calendar)
        next.pendingPause = nil; next.pendingClockOut = nil
        let previous = next.days.first { $0.id == key }
        var day = WorkDayTotal(id: key, seconds: seconds, overtimeSeconds: plan.overtimeDates[key] == nil ? 0 : seconds, settledAt: previous?.settledAt, clockedInAt: previous?.clockedInAt, timeValueSeconds: plan.weightedTimeValueSeconds(seconds, for: key))
        day.allocation = allocation ?? previous?.allocation
        day.earned = plan.amount(for: day)
        plan.stamp(&day, calendar: calendar)
        if let i = next.days.firstIndex(where: { $0.id == key }) {
            next.days[i] = day
        } else {
            next.days.append(day)
        }

        next.sessionStartedAt = nil
        next.sessionBaseline = nil
        next.lastTick = next.isWorking ? now : nil
        next.checkDepartureSurplus(at: now, plan: plan, calendar: calendar)
        try defaults.persist(["manualWorkTrackingV1": JSONEncoder().encode(next)])
        state = next; persistedState = next
        lastSavedAt = now
        stateDidChange?(state, now)
    }

    func previewCorrection(_ key: String, seconds: Double, using pricingPlan: WorkPlan? = nil, at now: Date = Date()) -> WorkDayTotal {
        let old = state.days.first { $0.id == key }
        var day = old ?? WorkDayTotal(id: key)
        (pricingPlan ?? plan).stamp(&day, calendar: calendar,
            preservingExisting: old != nil && key != state.workdayKey(at: now, plan: plan, calendar: calendar))
        day.timeValueSeconds = key == state.workdayKey(at: now, plan: plan, calendar: calendar)
            ? (pricingPlan ?? plan).weightedTimeValueSeconds(seconds, for: key) : day.adjustedTimeValueSeconds(for: seconds)
        if day.seconds != seconds { day.leaveWork = nil }
        day.seconds = seconds; day.manualAdjustment = nil
        day.overtimeSeconds = (day.overtimeMultiplier ?? 0) > 0 ? seconds : 0
        day.earned = day.effectiveTimeValueSeconds * (day.ratePerSecond ?? 0)
        return day
    }

    func correctDay(_ key: String, seconds: Double, using pricingPlan: WorkPlan? = nil, allocation: WorkAllocation? = nil, at now: Date = Date()) throws {
        let currentKey = plan.businessDayKey(now, calendar: calendar)
        guard key <= currentKey, ChinaHolidayCalendar.date(key) != nil,
              seconds.isFinite, (0 ... Double(WorkDurationInput.maximumSeconds)).contains(seconds) else {
            throw DayPerkInputError(message: L10n.text("correction.invalid_record"))
        }
        if let allocation, var day = state.days.first(where: { $0.id == key }), day.seconds == seconds {
            var next = state
            day.allocation = allocation
            next.replaceCorrectedDay(day, allocationOnly: true)
            try defaults.persist(["manualWorkTrackingV1": JSONEncoder().encode(next)])
            state = next; persistedState = next
            return
        }
        if key == state.workdayKey(at: now, plan: plan, calendar: calendar) { try correctToday(seconds: seconds, allocation: allocation, at: now); return }
        let old = state.days.first { $0.id == key }
        guard old == nil || (old?.currencyCode ?? "CNY") == plan.currencyCode else {
            throw DayPerkInputError(message: L10n.text("correction.currency_mismatch"))
        }
        var next = state
        next.accrue(until: now, plan: plan, calendar: calendar)
        var day = previewCorrection(key, seconds: seconds, using: pricingPlan, at: now)
        day.allocation = allocation ?? old?.allocation
        next.replaceCorrectedDay(day)
        try defaults.persist(["manualWorkTrackingV1": JSONEncoder().encode(next)])
        state = next; persistedState = next
        stateDidChange?(state, now)
    }

    func correctSchedules(_ newPlan: WorkPlan, days: Set<String>, preferences: [String: Any], at now: Date = Date()) throws {
        var next = state
        next.accrue(until: now, plan: plan, calendar: calendar)
        next.reprice(using: newPlan, at: now, calendar: calendar, correctedDays: days)
        var changes = preferences
        changes["manualWorkTrackingV1"] = try JSONEncoder().encode(next)
        try defaults.persist(changes)
        plan = newPlan; state = next; persistedState = next
        stateDidChange?(state, now)
    }

    func pauseForDataLock(at now: Date = Date()) {
        guard plan.automation.lockPausesWork, plan.isNearRestStart(now, calendar: calendar) else { return }
        state.accrue(until: now, plan: plan, calendar: calendar)
        state.isWorking = false
        state.lastStoppedAt = now
        state.lastTick = nil
        state.sessionStartedAt = nil
        state.sessionBaseline = nil

        state.pendingPause = nil; state.pendingClockOut = nil
        persist(at: now)
    }

    func startAfterDataUnlock(at now: Date = Date()) {
        guard plan.automation.unlockStartsWork, !plan.isOnLeave(now, calendar: calendar), !state.isWorking, !state.isSettled(at: now, plan: plan, calendar: calendar), plan.isNearRestEnd(now, calendar: calendar) else { return }
        state.pendingPause = nil
        setWorking(true, at: now, origin: .automation)
    }

    func finishToday(at now: Date = Date(), expectedIncome: ((WorkDayTotal) -> Double)? = nil) {
        errorMessage = nil
        let key = state.workdayKey(at: now, plan: plan, calendar: calendar)
        let wasSettled = state.isSettled(at: now, plan: plan, calendar: calendar)
        state.finishToday(at: now, plan: plan, calendar: calendar)
        if !wasSettled, let expectedIncome, let i = state.days.firstIndex(where: { $0.id == key }) {
            state.days[i].expectedIncome = expectedIncome(state.days[i])
        }
        persist(at: now)
    }

    func setWorking(_ enabled: Bool, at now: Date = Date(), origin: WorkControlOrigin = .manual) {
        errorMessage = nil
        guard origin != .manual || enabled == state.isWorking || allowsDirectWorkControl?() != false else {
            errorMessage = L10n.text("workstatus.direct_work_toggle_locked")
            return
        }
        guard !enabled || plan.ratePerSecond > 0 else {
            errorMessage = L10n.text("ui.save_valid_pay_and_working_time_set.817c0d5d")
            persist(at: now)
            return
        }
        if origin == .status || shouldBridgePause?() == false {
            state.pendingPause = nil; state.pendingClockOut = nil
            state.sessionStartedAt = nil; state.sessionBaseline = nil
        }
        state.setWorking(enabled, at: now, plan: plan, calendar: calendar)
        if origin == .status || shouldBridgePause?() == false {
            state.sessionStartedAt = nil; state.sessionBaseline = nil
            state.pendingPause = nil; state.pendingClockOut = nil
        }
        state.checkDepartureSurplus(at: now, plan: plan, calendar: calendar)
        persist(at: now)
    }

    func setWorkingForStatus(_ enabled: Bool, at now: Date = Date()) {
        setWorking(enabled, at: now, origin: .status)
    }

    func setCaffeine(_ enabled: Bool, at now: Date = Date(), triggerAutomation: Bool = true) {
        errorMessage = nil
        guard enabled != state.caffeineEnabled || (enabled && assertion == nil) else { return }
        if enabled {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                                     IOPMAssertionLevel(kIOPMAssertionLevelOn), L10n.text("ui.dayperk_work_keep_awake.00b5f32a") as CFString, &id)
            guard result == kIOReturnSuccess else {
                errorMessage = L10n.format("ui.1.4f0a0b86", String(describing: result))
                return
            }
            assertion = id
        } else {
            releaseAssertion()
        }
        if triggerAutomation, shouldBridgePause?() == false {
            state.pendingPause = nil; state.pendingClockOut = nil
            state.sessionStartedAt = nil; state.sessionBaseline = nil
        }
        state.setCaffeine(enabled, at: now, plan: plan, calendar: calendar, triggerAutomation: triggerAutomation)
        if shouldBridgePause?() == false { state.sessionStartedAt = nil; state.sessionBaseline = nil }
        if triggerAutomation, state.isWorking, plan.ratePerSecond <= 0 {
            setWorking(false, at: now, origin: .automation)
        }
        persist(at: now)
    }

    func suspend(at now: Date = Date()) {
        let cutoff = state.lastTick.flatMap { now.timeIntervalSince($0) > 5 ? $0 : nil } ?? now
        if shouldBridgePause?() == false {
            state.sessionStartedAt = nil; state.sessionBaseline = nil
            state.pendingPause = nil; state.pendingClockOut = nil
        }
        state.suspend(at: cutoff, plan: plan, calendar: calendar)
        if !state.caffeineEnabled { releaseAssertion() }
        persist(at: now)
    }

    func shutdown() {
        if shouldBridgePause?() == false { state.sessionStartedAt = nil; state.sessionBaseline = nil }
        state.setWorking(false, at: Date(), plan: plan, calendar: calendar)
        state.caffeineEnabled = false
        state.pendingPause = nil; state.pendingClockOut = nil
        releaseAssertion(); persist(); timer?.invalidate()
    }

    private func tick() {
        if state.isWorking, let last = state.lastTick, Date().timeIntervalSince(last) > 5 {
            releaseAssertion()
            state.recoverAfterRelaunch(discardShortSessions: plan.automation.discardShortSessions && shouldBridgePause?() != false,
                                       protectionInterval: plan.automation.protectionInterval)
            persist()
            errorMessage = L10n.text("ui.tracking_was_interrupted_and_paused.41bffb16")
            return
        }
        let now = Date()
        var next = state
        next.accrue(until: now, plan: plan, calendar: calendar)
        let previousSurplusDay = next.securedSurplusDay
        next.checkDepartureSurplus(at: now, plan: plan, calendar: calendar)
        if next != state { state = next }
        if state.securedSurplusDay != previousSurplusDay || now.timeIntervalSince(lastSavedAt) >= 10 {
            persist(at: now)
        } else { stateDidChange?(state, now) }
    }

    private func syncNapActivity() {
        guard observesSystem else { return }
        if state.isWorking, napActivity == nil {
            napActivity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                                reason: "DayPerk tracking")
        } else if !state.isWorking, let activity = napActivity {
            ProcessInfo.processInfo.endActivity(activity); napActivity = nil
        }
    }

    private func releaseAssertion() {
        if let assertion {
            IOPMAssertionRelease(assertion); self.assertion = nil
        }
    }

    func restorePastRecordSnapshots(_ snapshots: [WorkDayTotal], before key: String) {
        let saved = Dictionary(uniqueKeysWithValues: snapshots.filter { $0.id < key }.map { ($0.id, $0) })
        let restored = state.days.map { saved[$0.id] ?? $0 }
        guard restored != state.days else { return }
        state.days = restored
        persist()
    }

    private func persist(at now: Date = Date()) {
        if state != persistedState, let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: "manualWorkTrackingV1")
            persistedState = state
        }
        lastSavedAt = now
        stateDidChange?(state, now)
    }
}

enum WorkDurationInput {
    static let maximumSeconds = 9999 * 3600 + 3599

    static func wholeSeconds(_ seconds: Double) -> Int {
        guard seconds.isFinite, seconds > 0 else { return 0 }
        return Int(min(seconds + 0.000001, Double(Int.max / 2)))
    }

    static func formatSeconds(_ seconds: Int, signed: Bool = false) -> String {
        let sign = signed && seconds != 0 ? (seconds > 0 ? "+" : "-") : ""
        let value = seconds.magnitude
        return sign + String(format: "%02llu:%02llu:%02llu", UInt64(value / 3600), UInt64(value / 60 % 60), UInt64(value % 60))
    }

    static func format(_ seconds: Double) -> String {
        formatSeconds(wholeSeconds(seconds.rounded()))
    }

    static func parse(_ text: String) throws -> Double {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              let h = Int(parts[0]), let m = Int(parts[1]), let s = Int(parts[2]),
              (0 ... 9999).contains(h), (0 ... 59).contains(m), (0 ... 59).contains(s)
        else {
            throw DayPerkInputError(message: L10n.text("ui.enter_hours_minutes_seconds_for_exa.62260422"))
        }
        return Double(h * 3600 + m * 60 + s)
    }
}

extension WorkDayTotal {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(String.self, forKey: .id))
        seconds = try values.decodeIfPresent(Double.self, forKey: .seconds) ?? seconds
        overtimeSeconds = try values.decodeIfPresent(Double.self, forKey: .overtimeSeconds) ?? overtimeSeconds
        earned = try values.decodeIfPresent(Double.self, forKey: .earned) ?? earned
        allocation = try values.decodeIfPresent(WorkAllocation.self, forKey: .allocation)
        leaveWork = try values.decodeIfPresent([DateInterval].self, forKey: .leaveWork)
        manualAdjustment = try values.decodeIfPresent(Double.self, forKey: .manualAdjustment)
        ratePerSecond = try values.decodeIfPresent(Double.self, forKey: .ratePerSecond)
        expectedIncome = try values.decodeIfPresent(Double.self, forKey: .expectedIncome)
        overtimeMultiplier = try values.decodeIfPresent(Double.self, forKey: .overtimeMultiplier)
        grossRatePerSecond = try values.decodeIfPresent(Double.self, forKey: .grossRatePerSecond)
        referenceSeconds = try values.decodeIfPresent(Double.self, forKey: .referenceSeconds)
        currencyCode = try values.decodeIfPresent(String.self, forKey: .currencyCode)
        registeredDailyGross = try values.decodeIfPresent(Double.self, forKey: .registeredDailyGross)
        settledAt = try values.decodeIfPresent(Date.self, forKey: .settledAt)
        clockedInAt = try values.decodeIfPresent(Date.self, forKey: .clockedInAt)
        scheduledStart = try values.decodeIfPresent(Date.self, forKey: .scheduledStart)
        scheduledEnd = try values.decodeIfPresent(Date.self, forKey: .scheduledEnd)
        timeValueSeconds = try values.decodeIfPresent(Double.self, forKey: .timeValueSeconds)
    }
}

extension WorkBreak {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(startMinute: try values.decode(Int.self, forKey: .startMinute), endMinute: try values.decode(Int.self, forKey: .endMinute))
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
    }
}

extension WorkAutomationRules {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        caffeineStartsWork = try values.decodeIfPresent(Bool.self, forKey: .caffeineStartsWork) ?? caffeineStartsWork
        caffeineStopsWork = try values.decodeIfPresent(Bool.self, forKey: .caffeineStopsWork) ?? caffeineStopsWork
        caffeineBuffer = try values.decodeIfPresent(Bool.self, forKey: .caffeineBuffer) ?? caffeineBuffer
        lockPausesWork = try values.decodeIfPresent(Bool.self, forKey: .lockPausesWork) ?? lockPausesWork
        unlockStartsWork = try values.decodeIfPresent(Bool.self, forKey: .unlockStartsWork) ?? unlockStartsWork
        discardShortSessions = try values.decodeIfPresent(Bool.self, forKey: .discardShortSessions) ?? discardShortSessions
        bridgeShortPauses = try values.decodeIfPresent(Bool.self, forKey: .bridgeShortPauses) ?? bridgeShortPauses
        pauseOnSystemLock = try values.decodeIfPresent(Bool.self, forKey: .pauseOnSystemLock) ?? pauseOnSystemLock
        caffeineOffOnSystemLock = try values.decodeIfPresent(Bool.self, forKey: .caffeineOffOnSystemLock) ?? caffeineOffOnSystemLock
        tapProtectionSeconds = try values.decodeIfPresent(Int.self, forKey: .tapProtectionSeconds)
    }
}

extension WorkTrackingState {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        caffeineEnabled = try values.decodeIfPresent(Bool.self, forKey: .caffeineEnabled) ?? caffeineEnabled
        isWorking = try values.decodeIfPresent(Bool.self, forKey: .isWorking) ?? isWorking
        lastTick = try values.decodeIfPresent(Date.self, forKey: .lastTick)
        days = try values.decodeLossyIfPresent([WorkDayTotal].self, forKey: .days) ?? days
        sessionStartedAt = try values.decodeIfPresent(Date.self, forKey: .sessionStartedAt)
        sessionBaseline = try values.decodeIfPresent([WorkDayTotal].self, forKey: .sessionBaseline)
        pendingPause = try values.decodeIfPresent(WorkPause.self, forKey: .pendingPause)
        pendingClockOut = try values.decodeIfPresent(WorkPause.self, forKey: .pendingClockOut)
        securedSurplusDay = try values.decodeIfPresent(String.self, forKey: .securedSurplusDay)
        activeWorkday = try values.decodeIfPresent(String.self, forKey: .activeWorkday)
        lastWorkday = try values.decodeIfPresent(String.self, forKey: .lastWorkday)
        lastStoppedAt = try values.decodeIfPresent(Date.self, forKey: .lastStoppedAt)
    }
}

extension PaydayRule {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        usesLastDay = try values.decodeIfPresent(Bool.self, forKey: .usesLastDay) ?? usesLastDay
        day = try values.decodeIfPresent(Int.self, forKey: .day) ?? day
        advanceOnRestDay = try values.decodeIfPresent(Bool.self, forKey: .advanceOnRestDay) ?? advanceOnRestDay
    }
}
