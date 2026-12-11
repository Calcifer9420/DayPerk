import Foundation
import SwiftUI
import Testing
@testable import DayPerk

struct MoneyPresentationTests {
    @Test func dashboardBalanceColorsFollowTodayWorkAndDisplayedSignForEverySkin() {
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            for balance in [-100.0, 0, 100] {
                #expect(WorkBalancePresentation.dashboardColor(for: balance, visible: true, hasStartedWork: false, palette: palette) == .primary)
                #expect(WorkBalancePresentation.dashboardColor(for: balance, visible: false, hasStartedWork: true, palette: palette) == .primary)
                let expected: Color = balance > 0 ? palette.success : balance < 0 ? palette.danger : .primary
                #expect(WorkBalancePresentation.dashboardColor(for: balance, visible: true, hasStartedWork: true, palette: palette) == expected)
            }
            for places in 0...2 {
                let halfUnit = 0.5 / pow(10, Double(places))
                for balance in [-halfUnit, halfUnit] {
                    #expect(WorkBalancePresentation.dashboardColor(for: balance, visible: true, hasStartedWork: true, decimalPlaces: places, palette: palette) == .primary)
                }
            }
        }
    }

    @Test func previewPalettesPreserveBalanceSemanticsRoundingAndPrivacy() {
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            #expect(WorkBalancePresentation.timeColor(for: 3600, palette: palette) == palette.danger)
            #expect(WorkBalancePresentation.timeColor(for: -3600, palette: palette) == palette.success)
            #expect(WorkBalancePresentation.timeColor(for: 0, palette: palette) == .secondary)
            #expect(WorkBalancePresentation.color(for: 100, visible: true, palette: palette) == palette.success)
            #expect(WorkBalancePresentation.color(for: -100, visible: true, palette: palette) == palette.danger)
            #expect(WorkBalancePresentation.color(for: 0.004, visible: true, palette: palette) == .secondary)
            #expect(WorkBalancePresentation.color(for: 0.4, visible: true, decimalPlaces: 0, palette: palette) == .secondary)
            #expect(WorkBalancePresentation.color(for: 100, visible: false, palette: palette) == .secondary)
            #expect(WorkBalancePresentation.color(for: -100, visible: false, palette: palette) == .secondary)
        }
    }

    @Test func subCentBalancesAreNeutralAndDoNotCarryASign() {
        for value in [-0.0017017543864312756, -0.00000000001, -0.0, 0.0, 0.00001, 0.0049] {
            let shown = MoneyDisplaySettings.normalizedForDisplay(value, decimalPlaces: 2)
            #expect(shown == 0 && shown.sign == .plus)
            #expect(WorkBalancePresentation.color(for: value, visible: true) == .secondary)
        }
        #expect(WorkBalancePresentation.timeColor(for: 0) == .secondary)
        #expect(WorkBalancePresentation.color(for: -0.0051, visible: true) == .red)
        #expect(WorkBalancePresentation.color(for: 0.0051, visible: true) == .green)
    }

    @Test func zeroUsesTheSelectedPrecisionAndTheFormattersHalfEvenRule() {
        for places in 0...2 {
            let halfUnit = 0.5 / pow(10, Double(places))
            for value in [-halfUnit, halfUnit] {
                #expect(MoneyDisplaySettings.normalizedForDisplay(value, decimalPlaces: places) == 0)
                #expect(WorkBalancePresentation.color(for: value, visible: true, decimalPlaces: places) == .secondary)
            }
            #expect(WorkBalancePresentation.color(for: -halfUnit * 1.01, visible: true, decimalPlaces: places) == .red)
            #expect(WorkBalancePresentation.color(for: halfUnit * 1.01, visible: true, decimalPlaces: places) == .green)
        }
    }

    @Test func displayNormalizationDoesNotRoundTheReportOrLoseSubCentTotals() {
        let days = [WorkReportDay(date: Date(), total: WorkDayTotal(id: "2026-11-23", earned: 0), expectedIncome: 0.004),
                    WorkReportDay(date: Date(), total: WorkDayTotal(id: "2026-11-24", earned: 0), expectedIncome: 0.004)]
        let report = WorkReport(interval: DateInterval(start: Date(), duration: 86400), days: days)
        #expect(days.allSatisfy { MoneyDisplaySettings.normalizedForDisplay($0.balance, decimalPlaces: 2) == 0 })
        #expect(report.balance == 0.008)
        #expect(MoneyDisplaySettings.normalizedForDisplay(report.balance, decimalPlaces: 2) == 0.008)
        #expect(WorkBalancePresentation.color(for: report.balance, visible: true) == .green)
    }
}
