import Foundation

#if DAYPERK_LOCAL_PREVIEW
enum LocalPreviewWorkStatusScenarios {
    static let storageKey = "localPreviewWorkStatusSamplesV1"

    static func install(defaults: any UserDataPreferences = UserDataStore.shared,
                        bundleID: String? = Bundle.main.bundleIdentifier,
                        localTestingEnabled: Bool = LocalPreviewMode.enabled,
                        calendar: Calendar, currencyCode: String, now: Date = Date()) throws {
        guard localTestingEnabled, LocalPreviewMode.isLocalTestBundle(bundleID) else { return }
        var plan = WorkPlan()
        plan.dayStartMinute = defaults.object(forKey: "dayperkDayStartMinute") as? Int ?? 240
        let today = plan.businessDayStart(for: now, calendar: calendar)
        let todayKey = WorkPlan.dayKey(today, calendar: calendar)
        guard defaults.string(forKey: storageKey) != todayKey else { return }
        var statuses = WorkStatusData()
        if let existing = defaults.object(forKey: WorkStatusController.storageKey) {
            guard let bytes = existing as? Data else { throw WorkStatusData.invalid() }
            statuses = try JSONDecoder().decode(WorkStatusData.self, from: bytes)
        }
        try statuses.validate()
        var tracking = WorkTrackingState()
        if let existing = defaults.object(forKey: "manualWorkTrackingV1") {
            guard let bytes = existing as? Data else { throw CocoaError(.propertyListReadCorrupt) }
            tracking = try JSONDecoder().decode(WorkTrackingState.self, from: bytes)
        }
        let oldTracking = tracking
        let working = statuses.available.filter(\.isWorking)
        let latest = tracking.days.filter { $0.currencyCode == currencyCode && ($0.ratePerSecond ?? 0) > 0 }.max { $0.id < $1.id }
        let salary = max(0, defaults.double(forKey: "dayperkBaseSalary"))
        let rate = latest?.ratePerSecond ?? salary / 22 / 28_800
        let expected = latest?.expectedIncome ?? rate * 28_800
        let dayHours = [6.0, 8, 9.5, 7, 10]
        for offset in (-90...0) {
            guard let start = calendar.date(byAdding: .day, value: offset, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
            let key = WorkPlan.dayKey(start, calendar: calendar)
            let index = tracking.days.firstIndex { $0.id == key }
            let weekday = calendar.component(.weekday, from: start)
            let overtime = weekday == 7 && abs(offset) % 4 == 0
            guard index != nil || (2...6).contains(weekday) || overtime else { continue }
            if statuses.segments.contains(where: { $0.start < end && $0.end > start }) { continue }
            if offset == 0 && (tracking.isWorking || statuses.clockOutGap != nil) { continue }
            let limit = min(end, now, statuses.clockOutGap?.start ?? now)
            let available = limit.timeIntervalSince(start)
            guard available >= 600 else { continue }
            var seconds = index.map { tracking.days[$0].seconds } ?? min(dayHours[abs(offset) % dayHours.count] * 3600, available * 0.85)
            seconds = max(0, seconds)
            guard seconds > 0, seconds <= available else { continue }
            let rest = min(3600, available - seconds)
            let span = seconds + rest
            let preferred = start.addingTimeInterval(5 * 3600)
            var cursor = max(start, min(preferred, limit.addingTimeInterval(-span)))
            let totalSeconds = seconds
            let weights = Double(working.count * (working.count + 1)) / 2
            for (position, status) in working.enumerated() {
                let duration = position == working.count - 1 ? seconds : totalSeconds * Double(working.count - position) / weights
                statuses.segments.append(WorkStatusSegment(statusID: status.id, start: cursor, end: cursor.addingTimeInterval(duration)))
                seconds -= duration; cursor = cursor.addingTimeInterval(duration)
                if position == working.count / 2, rest > 0 {
                    statuses.segments.append(WorkStatusSegment(statusID: "rest", start: cursor, end: cursor.addingTimeInterval(rest)))
                    cursor = cursor.addingTimeInterval(rest)
                }
            }
            if index == nil {
                let workSeconds = span - rest
                let multiplier = overtime ? 2.0 : 1.0
                tracking.days.append(WorkDayTotal(id: key, seconds: workSeconds, overtimeSeconds: overtime ? workSeconds : 0,
                    earned: workSeconds * rate * multiplier, ratePerSecond: rate * multiplier,
                    expectedIncome: expected, overtimeMultiplier: multiplier,
                    grossRatePerSecond: latest?.grossRatePerSecond ?? rate, referenceSeconds: 28_800,
                    currencyCode: currencyCode, settledAt: offset == 0 ? nil : cursor))
            }
        }
        statuses.enabled = true
        statuses.segments.sort { $0.start < $1.start }
        try statuses.validate()
        var changes: [String: Any] = [WorkStatusController.storageKey: try JSONEncoder().encode(statuses), storageKey: todayKey]
        if tracking != oldTracking { changes["manualWorkTrackingV1"] = try JSONEncoder().encode(tracking) }
        try defaults.persist(changes)
    }
}
#endif
