import Foundation

extension DayPerkModel {
    func refreshRewardGoals(at now: Date = Date(), clockOut: Bool = false, force: Bool = false) {
        let businessDay = tracking.state.workdayKey(at: now, plan: tracking.plan, calendar: workCalendar)
        guard !goals.goals.isEmpty else { return }
        guard rewardGoalRefreshPolicy.shouldRefresh(uptime: ProcessInfo.processInfo.systemUptime,
            businessDay: businessDay, currencyCode: activeCurrencyCode, force: force || clockOut) else { return }
        let observed = Dictionary(uniqueKeysWithValues: goals.data.observations.map { ($0.key, $0) })
        let samples = tracking.state.days.compactMap { day -> RewardGoalSample? in
            guard tracking.state.hasStartedWork(on: day) else { return nil }
            let key = (day.currencyCode ?? "CNY") + ":" + day.id
            return RewardGoalAccrual.sample(for: day, businessDay: businessDay, currentCurrencyCode: activeCurrencyCode,
                excludeLeave: leaveSummary(for: day.id).excludesWholeDay,
                previousObservation: observed[key], fallbackIncome: { expectedIncome(for: day) })
        }
        goals.refresh(samples: samples, businessDay: businessDay, calendar: workCalendar, at: now,
                      clockOut: clockOut, allowsPresentation: !access.isDataLocked && !privacy.isPrivacyModeEnabled)
    }
}
