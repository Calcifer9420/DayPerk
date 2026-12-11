import Foundation
import Testing
@testable import DayPerk

struct RewardGoalRefreshPolicyTests {
    @Test func ordinaryTicksWaitForTheWholeMinute() {
        var policy = RewardGoalRefreshPolicy()
        #expect(policy.shouldRefresh(uptime: 100, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
        for second in 1 ..< 60 {
            #expect(policy.shouldRefresh(uptime: 100 + Double(second), businessDay: "2026-12-06", currencyCode: "CNY", force: false) == false)
        }
        #expect(policy.shouldRefresh(uptime: 159.999, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == false)
        #expect(policy.shouldRefresh(uptime: 160, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 160.1, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == false)
    }

    @Test func explicitUserEventsRefreshImmediatelyAndRestartTheAutomaticInterval() {
        var policy = RewardGoalRefreshPolicy()
        #expect(policy.shouldRefresh(uptime: 100, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 101, businessDay: "2026-12-06", currencyCode: "CNY", force: true) == true)
        #expect(policy.shouldRefresh(uptime: 160, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == false)
        #expect(policy.shouldRefresh(uptime: 161, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
    }

    @Test func businessDayAndCurrencyChangesCannotMissTheirFirstSettlement() {
        var policy = RewardGoalRefreshPolicy()
        #expect(policy.shouldRefresh(uptime: 100, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 101, businessDay: "2026-12-07", currencyCode: "CNY", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 102, businessDay: "2026-12-07", currencyCode: "USD", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 103, businessDay: "2026-12-07", currencyCode: "USD", force: false) == false)
    }

    @Test func aMonotonicTimeResetCannotLeaveTheControllerWaitingForever() {
        var policy = RewardGoalRefreshPolicy()
        #expect(policy.shouldRefresh(uptime: 10000, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 5, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
        #expect(policy.shouldRefresh(uptime: 6, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == false)
        for invalid in [Double.nan, .infinity, -.infinity, -1] {
            #expect(policy.shouldRefresh(uptime: invalid, businessDay: "2026-12-06", currencyCode: "CNY", force: true) == false)
        }
        #expect(policy.shouldRefresh(uptime: 65, businessDay: "2026-12-06", currencyCode: "CNY", force: false) == true)
    }
}
