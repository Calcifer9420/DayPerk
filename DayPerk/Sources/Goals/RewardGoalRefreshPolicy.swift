import Foundation

struct RewardGoalRefreshPolicy {
    static let interval: TimeInterval = 60
    private var lastUptime: TimeInterval?
    private var businessDay: String?
    private var currencyCode: String?

    mutating func shouldRefresh(uptime: TimeInterval, businessDay: String, currencyCode: String, force: Bool) -> Bool {
        guard uptime.isFinite, uptime >= 0 else { return false }
        let changedContext = self.businessDay != businessDay || self.currencyCode != currencyCode
        if !force && !changedContext, let lastUptime, uptime >= lastUptime, uptime - lastUptime < Self.interval { return false }
        lastUptime = uptime
        self.businessDay = businessDay
        self.currencyCode = currencyCode
        return true
    }
}
