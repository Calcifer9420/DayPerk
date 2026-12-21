import Foundation

enum RewardGoalAccrual {
    static func sample(for day: WorkDayTotal, businessDay: String, currentCurrencyCode: String,
                       excludeLeave: Bool = false, previousObservation: RewardGoalObservation? = nil, fallbackIncome: () -> Double) -> RewardGoalSample? {
        let currency = day.currencyCode ?? "CNY"
        guard day.id <= businessDay else { return nil }
        guard day.id < businessDay || day.settledAt != nil else {
            return RewardGoalSample(day: day.id, currencyCode: currency, amount: 0)
        }
        let expected = day.expectedIncome ?? (currency == currentCurrencyCode ? fallbackIncome() : nil)
        guard let expected, expected.isFinite, expected >= 0, day.earned.isFinite, day.earned >= 0 else {
            guard let previousObservation, previousObservation.day == day.id, previousObservation.currencyCode == currency else { return nil }
            return RewardGoalSample(day: day.id, currencyCode: currency, amount: Double(previousObservation.observedCents) / 100, settledAt: day.settledAt)
        }
        return RewardGoalSample(day: day.id, currencyCode: currency, amount: (excludeLeave ? 0 : expected) - day.earned, settledAt: day.settledAt)
    }

    static func expectedIncome(_ fullIncome: Double, for day: WorkDayTotal, businessDay: String, plan: WorkPlan, calendar: Calendar, at now: Date) -> Double {
        guard fullIncome.isFinite, fullIncome > 0, day.id <= businessDay,
              day.id < businessDay || day.settledAt != nil else { return 0 }
        return fullIncome
    }
}
