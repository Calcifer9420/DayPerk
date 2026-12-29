import Foundation
import Testing
@testable import DayPerk

struct BrewDateRangePickerTests {
    private func calendar(_ zone: String = "Asia/Shanghai") -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!
        return value
    }
    private func date(_ day: Int, month: Int = 12, hour: Int = 12, calendar: Calendar) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
    }

    @Test func firstChoiceStartsTheRangeAndTheSecondChoiceCompletesIt() throws {
        let calendar = calendar()
        let initial = try date(1, calendar: calendar), previousEnd = try date(31, calendar: calendar)
        let first = BrewDatePicker.rangeSelection(start: initial, end: previousEnd, chosen: try date(10, calendar: calendar),
            choosingEnd: false, startEditable: true, calendar: calendar)
        #expect(!first.complete)
        #expect(calendar.isDate(first.start, inSameDayAs: try date(10, calendar: calendar)))
        let second = BrewDatePicker.rangeSelection(start: first.start, end: first.end, chosen: try date(20, calendar: calendar),
            choosingEnd: true, startEditable: true, calendar: calendar)
        #expect(second.complete)
        #expect(calendar.isDate(second.start, inSameDayAs: try date(10, calendar: calendar)))
        #expect(calendar.isDate(try #require(second.end), inSameDayAs: try date(20, calendar: calendar)))
    }

    @Test func choosingTheEndBeforeTheStartSortsBothEndpoints() throws {
        let calendar = calendar()
        let start = try date(20, calendar: calendar), chosen = try date(10, calendar: calendar)
        let result = BrewDatePicker.rangeSelection(start: start, end: nil, chosen: chosen,
            choosingEnd: true, startEditable: true, calendar: calendar)
        #expect(result.complete)
        #expect(calendar.isDate(result.start, inSameDayAs: chosen))
        #expect(calendar.isDate(try #require(result.end), inSameDayAs: start))
    }

    @Test func lockedStartRejectsAnEarlierEndAndKeepsTheExistingRange() throws {
        let calendar = calendar()
        let start = try date(10, calendar: calendar), end = try date(20, calendar: calendar)
        let rejected = BrewDatePicker.rangeSelection(start: start, end: end, chosen: try date(9, calendar: calendar),
            choosingEnd: true, startEditable: false, calendar: calendar)
        #expect(!rejected.complete && rejected.start == start && rejected.end == end)
        let accepted = BrewDatePicker.rangeSelection(start: start, end: end, chosen: try date(25, calendar: calendar),
            choosingEnd: false, startEditable: false, calendar: calendar)
        #expect(accepted.complete && accepted.start == start)
        #expect(calendar.isDate(try #require(accepted.end), inSameDayAs: try date(25, calendar: calendar)))
    }

    @Test func theSameDateCanBeBothStartAndEnd() throws {
        let calendar = calendar()
        let chosen = try date(8, calendar: calendar)
        let first = BrewDatePicker.rangeSelection(start: try date(1, calendar: calendar), end: nil, chosen: chosen,
            choosingEnd: false, startEditable: true, calendar: calendar)
        let second = BrewDatePicker.rangeSelection(start: first.start, end: first.end, chosen: chosen,
            choosingEnd: true, startEditable: true, calendar: calendar)
        #expect(second.complete)
        #expect(second.start == second.end)
    }

    @Test func rangeEndpointsFollowTheWorkingCalendarAcrossAMonthAndDaylightSaving() throws {
        for zone in ["Asia/Shanghai", "America/Los_Angeles", "Europe/Berlin"] {
            let calendar = calendar(zone)
            let start = try date(31, month: 10, calendar: calendar), end = try date(2, month: 11, calendar: calendar)
            let result = BrewDatePicker.rangeSelection(start: start, end: nil, chosen: end,
                choosingEnd: true, startEditable: true, calendar: calendar)
            #expect(result.complete)
            let final = try #require(result.end)
            #expect(calendar.component(.day, from: result.start) == 31 && calendar.component(.month, from: result.start) == 10)
            #expect(calendar.component(.day, from: final) == 2 && calendar.component(.month, from: final) == 11)
            #expect(BrewDatePicker.contains(try date(1, month: 11, hour: 23, calendar: calendar), in: result.start...final, calendar: calendar))
        }
    }
}
