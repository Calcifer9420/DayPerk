import AppKit
import Foundation
import Testing
import SwiftUI
@testable import DayPerk

struct WorkReportPresentationTests {
    @MainActor @Test func euroAmountsFollowTheSelectedLanguage() {
        let manager = LocalizationManager.shared
        let old = manager.currentLanguage
        defer { manager.setLanguage(old) }
        let money = MoneyDisplaySettings(defaults: SignedTransferPreferences())
        for language in [AppLanguage.french, .german] {
            manager.setLanguage(language)
            #expect(money.formatAmount(12.5, currencyCode: "EUR") == "12,50\u{00a0}€")
        }
    }

    @MainActor @Test func regularRestNeedsNoCaptionButSpecialArrangementsRemainVisible() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let saturday = "2027-01-09", sunday = "2027-01-10", monday = "2027-01-11"
        var plan = WorkPlan()
        func labels(_ key: String, holidays: [String: Bool] = [:]) -> [String] {
            WorkReportPresentation.scheduleLabels(restRow(id: key), plan: plan, calendar: calendar, officialDays: holidays)
        }
        #expect(labels(saturday).isEmpty)
        #expect(labels(sunday).isEmpty)
        plan.dateOverrides[sunday] = false
        #expect(labels(sunday).isEmpty)
        plan.overtimeDates[sunday] = 2
        #expect(labels(sunday) == [CalendarDayKind.overtime.title])
        #expect(labels(sunday, holidays: [sunday: true]) == [L10n.text("report.public_holiday"), CalendarDayKind.overtime.title])
        plan.dateOverrides[saturday] = true
        #expect(labels(saturday) == [CalendarDayKind.makeup.title])
        plan.rhythm = WorkRhythm(enabled: true, anchorDay: monday, cycleDays: [false, true])
        #expect(labels(monday).isEmpty)
        plan.dateOverrides[monday] = false
        #expect(labels(monday).isEmpty)
        plan.dateOverrides["2027-01-12"] = false
        #expect(labels("2027-01-12") == [DayArrangement.rest.title])
    }

    @MainActor @Test func dateDetailsKeepOfficialAndPersonalArrangementsTogether() {
        let key = "2027-01-01"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var row = restRow(id: key)
        row.days[0].isFuture = true
        var plan = WorkPlan(dateOverrides: [key: false])
        func labels(_ days: [String: Bool]) -> [String] {
            WorkReportPresentation.scheduleLabels(row, plan: plan, calendar: calendar, officialDays: days)
        }
        let holiday = L10n.text("report.public_holiday")
        #expect(labels([key: true]) == [holiday])
        #expect(labels([:]) == [DayArrangement.rest.title])
        plan.overtimeDates[key] = 3
        #expect(labels([key: true]) == [holiday, CalendarDayKind.overtime.title])
        plan.overtimeDates = [:]
        plan.dateOverrides[key] = true
        #expect(labels([key: false]) == [CalendarDayKind.makeup.title])
        #expect(labels([key: true]) == [holiday, CalendarDayKind.makeup.title])
        plan.dateOverrides = [:]
        #expect(labels([:]).isEmpty)
        plan.leaveDays[key] = LeaveDay(morning: .paid, morningKind: .compensatory)
        row.days[0].paidLeaveDays = 0.5
        #expect(labels([:]) == [CalendarDayKind.compensatoryLeave.title])
        row.days[0].total.overtimeSeconds = 600
        #expect(labels([:]) == [CalendarDayKind.overtime.title, CalendarDayKind.compensatoryLeave.title])
    }

    @Test func futureRowsMuteEveryNumericColumnAndPreserveDateAndHistoricalColors() {
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            let colors: [Color] = [.primary, palette.success, palette.danger, .secondary]
            for color in colors {
                #expect(WorkReportPresentation.columnColor(color, index: 0, isFuture: true) == color)
                for column in 1 ... 6 {
                    #expect(WorkReportPresentation.columnColor(color, index: column, isFuture: true) == .secondary)
                    #expect(WorkReportPresentation.columnColor(color, index: column, isFuture: false) == color)
                }
            }
        }
        #expect(WorkReportPresentation.duration(8 * 3600, showcase: true, expected: true) == "08:00:00")
        #expect(WorkReportPresentation.duration(0, showcase: true) == "XX:XX:XX")
    }

    @Test func masksOnlyDigitsAndKeepsLocalizedUnitsAndSeparators() {
        let examples = [
            ("¥1,739.39", "¥X,XXX.XX"), ("−999,50 €", "−XXX,XX €"),
            ("USD 114,514.00", "USD XXX,XXX.XX"), ("08:30:30", "XX:XX:XX"),
            ("160:00:00", "XXX:XX:XX"), ("+01:21:15", "+XX:XX:XX"),
            ("1.5 天", "X.X 天"), ("١٢٣٫٤٥ د.إ", "XXX٫XX د.إ"),
        ]
        for (value, masked) in examples {
            #expect(WorkReportPresentation.maskNumbers(value) == masked)
            #expect(WorkReportPresentation.maskNumbers(value).count == value.count)
        }
    }

    @Test func showcaseRevealsOnlyAuthorizedBalancesEvenWhenGlobalAmountsAreHidden() {
        for privacy in [true, false] {
            #expect(WorkReportPresentation.money("¥1,739.39", showcase: true, unlocked: true, privacyEnabled: privacy) == "¥X,XXX.XX")
            #expect(WorkReportPresentation.money("+¥277.56", showcase: true, unlocked: true, privacyEnabled: privacy, isBalance: true) == "+¥277.56")
            #expect(WorkReportPresentation.money("+¥277.56", showcase: true, unlocked: false, privacyEnabled: privacy, isBalance: true) == "+¥XXX.XX")
        }
        #expect(WorkReportPresentation.money("¥1,739.39", showcase: false, unlocked: true, privacyEnabled: false) == "¥1,739.39")
        #expect(WorkReportPresentation.money("¥1,739.39", showcase: false, unlocked: true, privacyEnabled: true) == "•••")
        #expect(WorkReportPresentation.money("¥1,739.39", showcase: false, unlocked: false, privacyEnabled: false) == "•••")
    }

    @Test func showcaseIgnoresLegacyPreferencesAndStaysOutOfBackups() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("showcase-\(UUID())")
        let store = UserDataStore(directory: directory)
        store.set("keep-this-rule", forKey: "dayperkWorkRhythm")
        store.set(true, forKey: "statisticsShowcaseEnabled")
        store.set(true, forKey: "isPrivacyModeEnabled")
        let privacy = PrivacySettings(defaults: store)
        #expect(!privacy.isStatisticsShowcaseEnabled)
        privacy.didClockOut()
        #expect(!privacy.isStatisticsShowcaseEnabled)
        privacy.showcaseAfterClockOut = true
        privacy.didClockOut()
        #expect(privacy.isStatisticsShowcaseEnabled)
        #expect(AppDataBackup.includes("showcaseAfterClockOut"))
        let reloaded = UserDataStore(directory: directory)
        #expect(reloaded.object(forKey: "statisticsShowcaseEnabled") == nil)
        #expect(!PrivacySettings(defaults: reloaded).isStatisticsShowcaseEnabled)
        #expect(PrivacySettings(defaults: reloaded).showcaseAfterClockOut)
        #expect(privacy.isStatisticsShowcaseEnabled)
        privacy.endShowcase()
        #expect(!privacy.isStatisticsShowcaseEnabled)
        #expect(privacy.isPrivacyModeEnabled)
        #expect(reloaded.string(forKey: "dayperkWorkRhythm") == "keep-this-rule")
        #expect(!AppDataBackup.includes("statisticsShowcaseEnabled"))
    }

    @Test func showcaseKeepsExpectedHoursAndMasksActualHoursAndTimeDifference() {
        #expect(WorkReportPresentation.duration(30_600, showcase: true, expected: true) == "08:30:00")
        #expect(WorkReportPresentation.duration(27_000, showcase: true) == "XX:XX:XX")
        #expect(WorkReportPresentation.duration(-3600, showcase: true, signed: true) == "-XX:XX:XX")
        #expect(WorkReportPresentation.duration(576_000, showcase: true, expected: true) == "160:00:00")
        #expect(WorkReportPresentation.duration(27_000, showcase: false) == "07:30:00")
    }

    @Test func ordinaryRestRowsKeepTheirExactZeroFormatsAndUnits() {
        let row = restRow()
        for formatted in ["$0.00", "0,00 €", "USD 0.000", "¥0"] {
            for expected in [false, true] {
                #expect(WorkReportPresentation.money(formatted, showcase: true, unlocked: true, privacyEnabled: false,
                    row: row, expected: expected) == formatted)
                #expect(WorkReportPresentation.money(formatted, showcase: true, unlocked: false, privacyEnabled: true,
                    row: row, expected: expected) == formatted)
            }
        }
        #expect(WorkReportPresentation.duration(0, showcase: true, row: row) == "00:00:00")
        #expect(WorkReportPresentation.duration(0, showcase: true, signed: true, row: row) == "00:00:00")
        #expect(WorkReportPresentation.money("$0.00", showcase: false, unlocked: false, privacyEnabled: true, row: row) == "•••")
        #expect(WorkReportPresentation.maskNumbers("$0.00") == "$X.XX")
    }

    @Test func irregularMidweekRestUsesTheScheduleRatherThanWeekendDetection() {
        let row = restRow(id: "2026-11-25")
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(calendar.component(.weekday, from: row.interval.start) == 4)
        #expect(WorkReportPresentation.duration(0, showcase: true, row: row) == "00:00:00")
        #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false, row: row) == "$0.00")
    }

    @Test func restDayOvertimeAndNonzeroIncomeStayMasked() {
        let row = restRow(seconds: 7200, overtimeSeconds: 3600, earned: 125.5)
        #expect(WorkReportPresentation.duration(row.workSeconds, showcase: true, row: row) == "XX:XX:XX")
        #expect(WorkReportPresentation.duration(row.timeDifferenceSeconds, showcase: true, signed: true, row: row) == "+XX:XX:XX")
        #expect(WorkReportPresentation.money("$125.50", showcase: true, unlocked: true, privacyEnabled: false, row: row) == "$XXX.XX")
        #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false, row: row, expected: true) == "$0.00")
        let overtimeOnly = restRow(overtimeSeconds: 3600)
        #expect(WorkReportPresentation.duration(0, showcase: true, row: overtimeOnly) == "XX:XX:XX")
    }

    @Test func paidLeaveAndUnworkedWorkdaysDoNotAcquireTheRestZeroException() {
        var paidLeave = restRow(expectedIncome: 200)
        paidLeave.days[0].paidLeaveDays = 1
        let workday = restRow(expectedIncome: 200, expectedSeconds: 28800)
        for row in [paidLeave, workday] {
            #expect(WorkReportPresentation.duration(0, showcase: true, row: row) == "XX:XX:XX")
            #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false, row: row) == "$X.XX")
            #expect(WorkReportPresentation.money("$200.00", showcase: true, unlocked: true, privacyEnabled: false, row: row, expected: true) == "$XXX.XX")
        }
        #expect(WorkReportPresentation.duration(workday.timeDifferenceSeconds, showcase: true, signed: true, row: workday) == "-XX:XX:XX")
    }

    @Test func fractionalNonzeroValuesDoNotBecomePublicAfterRoundingOrTruncation() {
        let activeRest = restRow(seconds: 0.4, earned: 0.001)
        #expect(activeRest.workSeconds == 0)
        #expect(WorkReportPresentation.duration(0, showcase: true, row: activeRest) == "XX:XX:XX")
        #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false, row: activeRest) == "$X.XX")
        for nonRest in [restRow(expectedSeconds: 0.4), restRow(expectedIncome: 0.001)] {
            #expect(nonRest.expectedWorkSeconds == 0)
            #expect(WorkReportPresentation.duration(0, showcase: true, row: nonRest) == "XX:XX:XX")
            #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false, row: nonRest) == "$X.XX")
        }
    }

    @Test func summaryAndBalancePrivacyKeepTheirExistingRules() {
        let row = restRow()
        let summary = WorkReport(interval: DateInterval(start: row.interval.start, duration: 172800),
            days: row.days + restRow(id: "2026-11-30").days)
        for context in [WorkReport?.none, summary] {
            #expect(WorkReportPresentation.duration(0, showcase: true, row: context) == "XX:XX:XX")
            #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false, row: context) == "$X.XX")
        }
        #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: false, privacyEnabled: false, isBalance: true, row: row) == "$X.XX")
        #expect(WorkReportPresentation.money("$0.00", showcase: true, unlocked: true, privacyEnabled: false,
            isBalance: true, balanceIsIncome: true, row: row) == "$X.XX")
    }

    private func restRow(id: String = "2026-11-29", seconds: Double = 0, overtimeSeconds: Double = 0, earned: Double = 0,
                         expectedIncome: Double = 0, expectedSeconds: Double = 0) -> WorkReport {
        let date = ISO8601DateFormatter().date(from: id + "T12:00:00Z")!
        let day = WorkReportDay(date: date, total: WorkDayTotal(id: id, seconds: seconds, overtimeSeconds: overtimeSeconds, earned: earned),
            expectedIncome: expectedIncome, expectedWorkSeconds: expectedSeconds)
        return WorkReport(interval: DateInterval(start: date, duration: 86400), days: [day])
    }

    @Test func masksHaveTheSameWidthAtTheOriginalFontSizeAndWeight() {
        for size in [13.0, 15.0] {
            for weight in [NSFont.Weight.regular, .semibold] {
                let font = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
                for value in ["$114,514.00", "08:30:30", "-01:30:30", "160:00:00", "12.345,67 €"] {
                    let original = (value as NSString).size(withAttributes: [.font: font])
                    let masked = (WorkReportPresentation.maskNumbers(value) as NSString).size(withAttributes: [.font: font])
                    #expect(abs(original.width - masked.width) < 0.01)
                    #expect(original.height == masked.height)
                }
            }
        }
    }

    @Test func anUnworkedDaysBalanceCannotExposeTheEntireDailyPay() {
        #expect(!WorkReportPresentation.canShareBalance(expectedIncome: 1739.39, timeValue: 0))
        #expect(WorkReportPresentation.canShareBalance(expectedIncome: 1739.39, timeValue: 1461.83))
        #expect(WorkReportPresentation.canShareBalance(expectedIncome: 0, timeValue: 0))
        #expect(WorkReportPresentation.money("+¥1,739.39", showcase: true, unlocked: true, privacyEnabled: false,
            isBalance: true, balanceIsIncome: true) == "+¥X,XXX.XX")
        let day = WorkReportDay(date: Date(), total: WorkDayTotal(id: "2026-11-23", earned: 0), expectedIncome: 1739.39)
        let worked = WorkReportDay(date: Date(), total: WorkDayTotal(id: "2026-11-24", seconds: 3600, earned: 1000), expectedIncome: 1739.39)
        let report = WorkReport(interval: DateInterval(start: Date(), duration: 86400), days: [day, worked])
        #expect(!WorkReportPresentation.canShareBalance(report))
        #expect(WorkReportPresentation.canShareBalance(WorkReport(interval: report.interval, days: [worked])))
    }

    @Test func leaveProtectsTheDayAndEveryContainingTotalButKeepsItsCaption() {
        let currency = MoneyDisplaySettings()
        let ordinary = restRow(seconds: 21600, earned: 600, expectedIncome: 800, expectedSeconds: 28800)
        #expect(WorkReportPresentation.canShareBalance(ordinary))
        for fraction in [0.5, 1.0] {
            for earned in [0.0, 150, 900] {
                var leave = restRow(seconds: earned * 36, earned: earned, expectedIncome: 800, expectedSeconds: fraction == 1 ? 0 : 5400)
                leave.days[0].paidLeaveDays = fraction
                leave.days[0].leaveGain = max(0, (fraction == 1 ? 800 : 650) - earned)
                #expect(!WorkReportPresentation.canShareBalance(expectedIncome: 800, timeValue: earned, hasLeave: true))
                for count in [1, 7, 31] {
                    let days = leave.days + Array(repeating: ordinary.days[0], count: count - 1)
                    let report = WorkReport(interval: DateInterval(start: leave.interval.start, duration: Double(count * 86400)), days: days)
                    #expect(!WorkReportPresentation.canShareBalance(report))
                    let label = WorkReportPresentation.gainLabel(report, currency: currency, showcase: true, amountsVisible: false)
                    if earned < 800 {
                        let amount = "+" + currency.formatAmount(leave.days[0].leaveGain)
                        #expect(label == L10n.format("leave.included", WorkReportPresentation.maskNumbers(amount)))
                        #expect(WorkReportPresentation.gainLabel(report, currency: currency, showcase: false, amountsVisible: true) ==
                            L10n.format("leave.included", "+" + currency.formatAmount(leave.days[0].leaveGain)))
                    } else { #expect(label == nil) }
                    #expect(WorkReportPresentation.gainLabel(report, currency: currency, showcase: false, amountsVisible: false) == nil)
                }
            }
        }
        var unpaid = ordinary
        unpaid.days[0].unpaidLeaveDays = 0.5
        #expect(!WorkReportPresentation.canShareBalance(unpaid))
        #expect(!WorkReportPresentation.canShareBalance(expectedIncome: 0, timeValue: 250))
    }

    @Test func lowTimeValueMasksDailyAndAggregateBalancesIncludingTheTenPercentBoundary() {
        for value in [0.0, 0.01, 9.99, 10.0] {
            #expect(!WorkReportPresentation.canShareBalance(expectedIncome: 100, timeValue: value))
            let day = WorkReportDay(date: Date(), total: WorkDayTotal(id: "2026-11-23", earned: value), expectedIncome: 100)
            let worked = WorkReportDay(date: Date(), total: WorkDayTotal(id: "2026-11-24", earned: 80), expectedIncome: 100)
            let report = WorkReport(interval: DateInterval(start: Date(), duration: 172800), days: [day, worked])
            #expect(!WorkReportPresentation.canShareBalance(report))
        }
        #expect(WorkReportPresentation.canShareBalance(expectedIncome: 100, timeValue: 10.01))
        #expect(WorkReportPresentation.canShareBalance(expectedIncome: 0, timeValue: 0))
    }
}
