import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewRewardGoalPreviewTests {
    @Test func seedContainsValidPositiveNegativeAndLayeredLossProgress() throws {
        let session = BrewRewardGoalPreviewSession()
        try session.controller.data.validate()
        #expect(session.controller.data.version == 4)
        #expect(session.controller.goals.count == 6 && session.controller.lastError == nil)
        let values = session.controller.goals.compactMap { session.controller.progress[$0.id]?.fraction }
        #expect(values.count == 6)
        #expect(abs(values[0] - 0.62) < 0.000001)
        #expect(abs(values[1] + 0.2) < 0.000001)
        #expect(abs(values[2] + 1.35) < 0.000001)
        #expect(values[3] == 1 && values[4] == 0.24 && values[5] == 80.0 / 600)
        let completed = session.controller.goals[3], expired = session.controller.goals[4]
        #expect(completed.state == .completed && completed.completedAmount == 400 && completed.completedAt != nil)
        #expect(session.controller.data.deliveredRunIDs.contains(completed.runID))
        #expect(expired.state == .failed && expired.deadlineDay == "2026-12-05")
        #expect(expired.failedAt != nil && expired.failedAmount == 120)
        let cancelled = session.controller.goals[5]
        #expect(cancelled.state == .cancelled && cancelled.isCancelled && cancelled.failedAt == BrewRewardGoalPreviewSession.referenceDate && cancelled.failedAmount == 80)
        #expect(cancelled.cancellationDisposition == .sevenDays)
        #expect(cancelled.cancellationExpiresAt == BrewStylePreviewSession.calendar.date(byAdding: .day, value: 7, to: BrewRewardGoalPreviewSession.referenceDate))
        #expect(session.controller.progress[cancelled.id]?.rawAmount == 80)
        #expect(!session.controller.hasFrozenAllocationBaseline(on: BrewRewardGoalPreviewSession.businessDay))
        #expect(session.controller.goals.prefix(3).map(\.weight) == [34, 33, 33])
        #expect(session.controller.completionCelebration == nil)
        #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
    }

    @Test func cancelledCardRendersOffscreenInEverySupportedLanguage() async throws {
        let languageManager = LocalizationManager.shared
        let previousLanguage = languageManager.currentLanguage
        defer { languageManager.setLanguage(previousLanguage) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for language in AppLanguage.allCases where language != .system {
            languageManager.setLanguage(language)
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let localize: (String) -> String = { bundle.localizedString(forKey: $0, value: nil, table: nil) }
            let session = BrewRewardGoalPreviewSession()
            session.relocalize(using: localize)
            let goal = try #require(session.controller.goals.first { $0.state == .cancelled })
            let content = themed(RewardGoalCard(goal: goal, progress: session.controller.progress[goal.id], compact: true,
                edit: {}, delete: {}, retry: {}, transfer: {}), style: .ink)
                .frame(width: 720, height: 240, alignment: .top)
            let host = NSHostingView(rootView: content)
            host.frame = CGRect(x: 0, y: 0, width: 720, height: 240)
            await settle(host)
            #expect(host.window == nil)
            #expect(goal.name == localize("goals.preview.cancelled_book"))
            #expect(goal.reward == localize("goals.preview.cancelled_book_reward"))
            #expect(goal.state.title == localize("goals.state.cancelled"))
            #expect(session.controller.progress[goal.id]?.rawAmount == 80)
            try capture(host, name: "offscreen-cancelled-card-" + language.rawValue)
        }
    }

    @Test func editsRecalculateRealProgressAndNewGoalsDoNotReceivePreviouslyAllocatedMoney() throws {
        let session = BrewRewardGoalPreviewSession()
        var goal = session.controller.goals[2]
        let originalRun = goal.runID
        goal.name = "预览中编辑的奖励"
        goal.targetAmount = 100
        try session.controller.save(goal)
        #expect(session.controller.goals[2].name == goal.name)
        #expect(session.controller.goals[2].runID == originalRun)
        #expect(session.controller.progress[goal.id]?.fraction == -2.7)
        let newGoal = RewardGoal(name: "新的奖励", reward: "一本书", targetAmount: 200,
            currencyCode: BrewRewardGoalPreviewSession.currencyCode, startDay: BrewRewardGoalPreviewSession.businessDay)
        try session.controller.save(newGoal)
        #expect(session.controller.progress[newGoal.id]?.amount == 0)
        #expect(session.controller.progress[goal.id]?.amount == -270)
        #expect(session.controller.progress[session.controller.goals[3].id]?.amount == 400)
        #expect(session.controller.progress[session.controller.goals[4].id]?.amount == 120)
        try session.controller.setAllocation(.priority, weights: [:])
        #expect(session.controller.allocationMode == .priority)
        #expect(session.controller.progress[newGoal.id]?.amount == 0)
        try session.controller.data.validate()
    }

    @Test func movingAndDeletingUseTheRealControllerAndPreserveValidAllocationHistory() throws {
        let session = BrewRewardGoalPreviewSession()
        let original = session.controller.goals.map(\.id)
        let last = original[2]
        try session.controller.move(last, offset: -2)
        #expect(session.controller.goals.map(\.id) == [last, original[0], original[1], original[3], original[4], original[5]])
        #expect(session.controller.progress[last]?.amount == -270)
        try session.controller.remove(last)
        #expect(session.controller.goals.map(\.id) == [original[0], original[1], original[3], original[4], original[5]])
        #expect(session.controller.progress[last] == nil)
        #expect(session.controller.data.observations.reduce(Int64(0)) { $0 + $1.observedCents } == 31600)
        try session.controller.data.validate()
    }

    @Test func completedAndExpiredSeedsKeepTheirBalancesWhenThePreviewRefreshes() throws {
        let session = BrewRewardGoalPreviewSession()
        let completed = session.controller.goals[3], expired = session.controller.goals[4]
        var edited = session.controller.goals[0]
        edited.name += " 2"
        try session.controller.save(edited)
        #expect(session.controller.progress[completed.id]?.amount == 400)
        #expect(session.controller.progress[expired.id]?.amount == 120)
        #expect(session.controller.goals[3].state == .completed && session.controller.goals[4].state == .failed)
        #expect(session.controller.data.observations.map(\.observedCents) == [52000, -20400])
        #expect(session.controller.completionCelebration == nil && session.notifications.simulatedDeliveries.isEmpty)
        var renamed = completed
        renamed.name = "我想要的耳机"
        renamed.reward = "给自己换一副喜欢的耳机"
        try session.controller.save(renamed)
        let saved = session.controller.goals[3]
        #expect(saved.name == renamed.name && saved.reward == renamed.reward)
        #expect(saved.completedAt == completed.completedAt && saved.completedAmount == completed.completedAmount)
        #expect(saved.state == .completed && session.controller.progress[saved.id]?.fraction == 1)
        var changedAmount = saved
        changedAmount.targetAmount = 500
        #expect(throws: Error.self) { try session.controller.save(changedAmount) }
        #expect(session.controller.goals[3] == saved)
        #expect(session.controller.completionCelebration == nil && session.notifications.simulatedDeliveries.isEmpty)
        let retry = try session.controller.restart(saved.id, startDay: BrewRewardGoalPreviewSession.businessDay)
        #expect(retry.id != saved.id && retry.runID != saved.runID && retry.originGoalID == saved.id)
        #expect(session.controller.goals.first { $0.id == saved.id } == saved)
        #expect(session.controller.progress[retry.id]?.rawAmount == 0)
        #expect(session.controller.progress[saved.id]?.rawAmount == 400)
        try session.controller.data.validate()
    }

    @Test func expiredSeedCanExtendOrRestartWithoutChangingAnotherPreviewSession() throws {
        let extended = BrewRewardGoalPreviewSession(), restarted = BrewRewardGoalPreviewSession()
        let untouched = BrewRewardGoalPreviewSession(), before = untouched.controller.data
        let expired = extended.controller.goals[4]
        let saved = try extended.controller.extend(expired.id, deadlineDay: "2026-12-13")
        #expect(saved.state == .active && saved.deadlineDay == "2026-12-13" && saved.id != expired.id && saved.runID != expired.runID)
        let historical = try #require(extended.controller.goals.first { $0.id == expired.id })
        #expect(historical.state == .failed && historical.deadlineDay == expired.deadlineDay)
        #expect(historical.failedAt == expired.failedAt && historical.failedAmount == 120)
        #expect(historical.continuedByGoalID == saved.id && saved.originGoalID == expired.id)
        #expect(extended.controller.progress[expired.id]?.rawAmount == 0)
        #expect(extended.controller.progress[saved.id]?.amount == 120)
        let afterContinuation = extended.controller.data
        #expect(throws: Error.self) { try extended.controller.extend(expired.id, deadlineDay: "2026-12-14") }
        #expect(extended.controller.data == afterContinuation)
        let restarting = restarted.controller.goals[4]
        let fresh = try restarted.controller.restart(restarting.id, startDay: BrewRewardGoalPreviewSession.businessDay)
        #expect(fresh.state == .active && fresh.deadlineDay == nil && fresh.runID != restarting.runID)
        #expect(fresh.id != restarting.id && fresh.originGoalID == restarting.id)
        #expect(restarted.controller.goals.first { $0.id == restarting.id } == restarting)
        #expect(restarted.controller.progress[fresh.id]?.amount == 0)
        #expect(restarted.controller.progress[restarted.controller.goals[3].id]?.amount == 400)
        #expect(restarted.controller.data.observations.reduce(Int64(0)) { $0 + $1.observedCents } == 31600)
        #expect(untouched.controller.data == before)
        try extended.controller.data.validate()
        try restarted.controller.data.validate()
    }

    @Test func eachNewPreviewSessionResetsAllChangesAndKeepsOtherSessionsIsolated() throws {
        let first = BrewRewardGoalPreviewSession(), second = BrewRewardGoalPreviewSession()
        let secondData = second.controller.data
        var goal = try #require(first.controller.goals.first)
        goal.name = "只在当前预览保留"
        try first.controller.save(goal)
        try first.controller.setShowsInPanel(true)
        try first.controller.remove(try #require(first.controller.goals.last?.id))
        #expect(first.controller.goals.count == 5 && first.controller.showsInPanel)
        #expect(second.controller.data == secondData)
        let reopened = BrewRewardGoalPreviewSession()
        #expect(reopened.controller.goals.count == 6 && !reopened.controller.showsInPanel)
        #expect(reopened.controller.goals.first?.name != goal.name)
        #expect(reopened.controller.goals.compactMap { reopened.controller.progress[$0.id]?.fraction } == [0.62, -0.2, -1.35, 1, 0.24, 80.0 / 600])
        #expect(reopened.controller.goals.map(\.state) == [.active, .active, .active, .completed, .failed, .cancelled])
        #expect(first.preferences !== second.preferences && second.preferences !== reopened.preferences)
        #expect(first.preferences.dictionaryRepresentation().keys.sorted() == [RewardGoalsController.storageKey])
    }

    @Test func transferringDeletedProgressCanCompleteAnotherPreviewGoalWithoutChangingANewSession() throws {
        let session = BrewRewardGoalPreviewSession(), untouched = BrewRewardGoalPreviewSession()
        let before = untouched.controller.data
        let source = try #require(session.controller.goals.first)
        var target = session.controller.goals[1]
        target.targetAmount = 66
        try session.controller.save(target)
        #expect(session.controller.transferTargets(for: source.id).contains { $0.id == target.id })
        try session.controller.remove(source.id, transferringTo: target.id)
        #expect(!session.controller.goals.contains { $0.id == source.id })
        #expect(session.controller.progress[target.id]?.amount == 66)
        #expect(session.controller.goals.first { $0.id == target.id }?.state == .completed)
        #expect(untouched.controller.data == before)
        try session.controller.data.validate()
    }

    @Test func savingTwoImportedBalancesIsAtomicAndRetainsEverySourceGoalInsideThePreview() throws {
        let session = BrewRewardGoalPreviewSession(), untouched = BrewRewardGoalPreviewSession()
        let otherData = untouched.controller.data, original = session.controller.goals
        let before = session.controller.data
        var rejected = original[0]
        rejected.name += " 2"
        #expect(throws: Error.self) { try session.controller.save(rejected, importingFrom: [original[1].id, original[3].id]) }
        #expect(session.controller.data == before)
        var target = original[0]
        target.allowsNegative = true
        target.name += " 2"
        try session.controller.save(target, importingFrom: [original[1].id, original[2].id])
        #expect(session.controller.goals.map(\.id) == original.map(\.id))
        #expect(session.controller.goals[0].name == target.name)
        #expect(session.controller.progress[target.id]?.rawAmount == -204)
        #expect(session.controller.progress[original[1].id]?.rawAmount == 0)
        #expect(session.controller.progress[original[2].id]?.rawAmount == 0)
        #expect(session.controller.progress[original[3].id]?.rawAmount == 400)
        #expect(session.controller.progress[original[4].id]?.rawAmount == 120)
        #expect(session.controller.data.observations.map(\.observedCents) == [52000, -20400])
        #expect(untouched.controller.data == otherData)
        try session.controller.data.validate()
    }

    @Test func failedBalanceCanMoveToAFuturePeriodWhileItsHistoricalResultRemainsFrozen() throws {
        let session = BrewRewardGoalPreviewSession(), untouched = BrewRewardGoalPreviewSession()
        let before = untouched.controller.data
        let failed = session.controller.goals[4]
        let receiver = RewardGoal(name: "给未来的自己一个奖励", reward: "另一段时间的心愿", targetAmount: 1000,
            currencyCode: "CNY", startDay: "2026-12-10", deadlineDay: "2026-12-20", checkMode: .daily)
        try session.controller.save(receiver)
        #expect(session.controller.importSources(for: receiver.id).contains { $0.id == failed.id })
        try session.controller.save(receiver, importingFrom: [failed.id])
        #expect(session.controller.goals.first { $0.id == failed.id } == failed)
        #expect(session.controller.progress[failed.id]?.rawAmount == 0)
        #expect(session.controller.progress[receiver.id]?.rawAmount == 120)
        #expect(session.controller.goals[4].failedAmount == 120 && session.controller.goals[4].failedAt == failed.failedAt)
        #expect(session.controller.goals[4].deadlineDay == "2026-12-05")
        let transferred = session.controller.data
        #expect(throws: Error.self) { try session.controller.save(receiver, importingFrom: [failed.id]) }
        #expect(session.controller.data == transferred && untouched.controller.data == before)
        #expect(session.controller.progress[session.controller.goals[3].id]?.rawAmount == 400)
        try session.controller.data.validate()
    }

    @Test func cancellingAnActiveGoalKeepsHistoryAndCanEitherKeepOrTransferItsBalance() throws {
        let retained = BrewRewardGoalPreviewSession(), moved = BrewRewardGoalPreviewSession()
        let untouched = BrewRewardGoalPreviewSession(), before = untouched.controller.data
        let original = retained.controller.goals[0]
        try retained.controller.cancel(original.id, disposition: .sevenDays)
        let cancelled = retained.controller.goals[0]
        #expect(retained.controller.goals.count == 6 && cancelled.id == original.id && cancelled.state == .cancelled)
        #expect(cancelled.isCancelled && cancelled.failedAmount == 186 && cancelled.failedAt != nil)
        #expect(retained.controller.progress[cancelled.id]?.rawAmount == 186)
        #expect(throws: Error.self) { try retained.controller.extend(cancelled.id, deadlineDay: "2027-01-01") }
        let retried = try retained.controller.restart(cancelled.id, startDay: BrewRewardGoalPreviewSession.businessDay)
        #expect(retained.controller.goals.first { $0.id == cancelled.id } == cancelled)
        #expect(retried.id != cancelled.id && retained.controller.progress[retried.id]?.rawAmount == 0)
        let source = moved.controller.goals[0], target = moved.controller.goals[1]
        try moved.controller.cancel(source.id, disposition: .transfer, transferringTo: target.id)
        #expect(moved.controller.goals.count == 6 && moved.controller.goals[0].state == .cancelled)
        #expect(moved.controller.goals[0].failedAmount == 186)
        #expect(moved.controller.progress[source.id]?.rawAmount == 0)
        #expect(moved.controller.progress[target.id]?.rawAmount == 66)
        #expect(untouched.controller.data == before)
        try retained.controller.data.validate()
        try moved.controller.data.validate()
    }

    @Test func deletingEveryGoalStateRemovesItsIdentityFromCurrentDataAndReloadDoesNotRestoreIt() throws {
        for state in [RewardGoalState.active, .completed, .failed, .cancelled] {
            let session = BrewRewardGoalPreviewSession()
            let id: UUID
            switch state {
            case .completed: id = session.controller.goals[3].id
            case .failed: id = session.controller.goals[4].id
            case .cancelled: id = session.controller.goals[5].id
            default: id = session.controller.goals[0].id
            }
            var goal = try #require(session.controller.goals.first { $0.id == id })
            let marker = UUID().uuidString
            goal.name = "REMOVED_GOAL_" + marker
            goal.reward = "REMOVED_REWARD_" + marker
            try session.controller.save(goal)
            let count = session.controller.goals.count
            let retainedIDs = session.controller.goals.filter { $0.id != id }.map(\.id)
            try session.controller.remove(id)
            #expect(session.controller.goals.count == count - 1 && !session.controller.goals.contains { $0.id == id })
            #expect(session.controller.goals.map(\.id) == retainedIDs)
            let encoded = try JSONEncoder().encode(session.controller.data)
            let json = try #require(String(data: encoded, encoding: .utf8)).uppercased()
            for deleted in [id.uuidString, goal.runID.uuidString, goal.name, goal.reward] {
                #expect(!json.contains(deleted.uppercased()), Comment(rawValue: state.rawValue + ":" + deleted))
            }
            let decoded = try JSONDecoder().decode(RewardGoalsData.self, from: encoded)
            try decoded.validate()
            let preferences = BrewRewardGoalPreviewPreferences(values: [RewardGoalsController.storageKey: encoded])
            let restored = RewardGoalsController(defaults: preferences, notifications: BrewRewardGoalPreviewNotifications(), now: { BrewRewardGoalPreviewSession.referenceDate })
            #expect(restored.goals.count == count - 1 && !restored.goals.contains { $0.id == id })
            #expect(restored.goals.map(\.id) == retainedIDs)
            #expect(restored.lastError == nil)
        }
    }

    @Test func currentGoalDataRoundTripPreservesAllHistoryStatesPlansTransfersAndContinuationLinks() throws {
        let session = BrewRewardGoalPreviewSession()
        let failed = session.controller.goals[4], completed = session.controller.goals[3]
        let extended = try session.controller.extend(failed.id, deadlineDay: "2026-12-13")
        let retried = try session.controller.restart(completed.id, startDay: BrewRewardGoalPreviewSession.businessDay)
        let source = session.controller.goals[0], target = session.controller.goals[1]
        try session.controller.cancel(source.id, disposition: .transfer, transferringTo: target.id)
        try session.controller.setAllocation(.priority, weights: [:], businessDay: BrewRewardGoalPreviewSession.businessDay, timing: .tomorrow)
        let before = session.controller.data
        let data = try JSONEncoder().encode(before)
        let decoded = try JSONDecoder().decode(RewardGoalsData.self, from: data)
        try decoded.validate()
        #expect(decoded == before)
        let preferences = BrewRewardGoalPreviewPreferences(values: [RewardGoalsController.storageKey: data])
        let restored = RewardGoalsController(defaults: preferences, notifications: BrewRewardGoalPreviewNotifications(), now: { BrewRewardGoalPreviewSession.referenceDate })
        #expect(restored.data == before && restored.lastError == nil)
        #expect(restored.goals.first { $0.id == source.id }?.state == .cancelled)
        #expect(restored.goals.first { $0.id == failed.id }?.continuedByGoalID == extended.id)
        #expect(restored.goals.first { $0.id == extended.id }?.originGoalID == failed.id)
        #expect(restored.goals.first { $0.id == retried.id }?.originGoalID == completed.id)
        #expect(restored.progress[extended.id]?.rawAmount == 120 && restored.progress[retried.id]?.rawAmount == 0)
        #expect(restored.goals.contains { $0.state == .active } && restored.goals.contains { $0.state == .completed })
        #expect(restored.goals.contains { $0.state == .failed } && restored.goals.contains { $0.state == .cancelled })
    }

    @Test func changingTodaysAllocationOnlyRebuildsTodayAndTomorrowLeavesTodaysPreviewBalancesAlone() throws {
        let today = BrewRewardGoalPreviewSession(), tomorrow = BrewRewardGoalPreviewSession()
        let oldDay = try #require(today.controller.data.observations.first { $0.day == "2026-12-05" })
        let originalToday = try #require(today.controller.data.observations.first { $0.day == "2026-12-06" })
        let active = Array(today.controller.goals.prefix(3))
        try today.controller.setAllocation(.weighted, weights: [active[0].id: 50, active[1].id: 25, active[2].id: 25],
            businessDay: BrewRewardGoalPreviewSession.businessDay, timing: .today)
        #expect(today.controller.data.observations.first { $0.day == "2026-12-05" } == oldDay)
        #expect(today.controller.data.observations.first { $0.day == "2026-12-06" } != originalToday)
        #expect(active.compactMap { today.controller.progress[$0.id]?.rawAmount } == [-102, -51, -51])
        #expect(today.controller.progress[today.controller.goals[3].id]?.rawAmount == 400)
        #expect(today.controller.progress[today.controller.goals[4].id]?.rawAmount == 120)
        let untouchedDays = tomorrow.controller.data.observations
        try tomorrow.controller.setAllocation(.priority, weights: [:], businessDay: BrewRewardGoalPreviewSession.businessDay, timing: .tomorrow)
        #expect(tomorrow.controller.data.observations == untouchedDays)
        #expect(tomorrow.controller.data.allocationPlans?.last?.effectiveDay == "2026-12-07")
        let settled = BrewStylePreviewSession.calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 18))!
        tomorrow.controller.refresh(samples: [
            .init(day: "2026-12-05", currencyCode: "CNY", amount: 520, settledAt: settled),
            .init(day: "2026-12-06", currencyCode: "CNY", amount: -204, settledAt: settled),
            .init(day: "2026-12-07", currencyCode: "CNY", amount: 90, settledAt: settled)
        ], businessDay: "2026-12-07", calendar: BrewStylePreviewSession.calendar, at: settled)
        #expect(tomorrow.controller.progress[tomorrow.controller.goals[0].id]?.rawAmount == 276)
        #expect(tomorrow.controller.progress[tomorrow.controller.goals[1].id]?.rawAmount == -120)
        #expect(tomorrow.controller.progress[tomorrow.controller.goals[2].id]?.rawAmount == -270)
        #expect(Array(tomorrow.controller.data.observations.prefix(2)) == untouchedDays)
        #expect(BrewRewardGoalPreviewSession().controller.goals.prefix(3).map(\.weight) == [34, 33, 33])
        try today.controller.data.validate()
        try tomorrow.controller.data.validate()
    }

    @Test func allTwelveSeedFieldsRelocalizeInEverySupportedLanguageWithoutChangingProgressOrOrder() throws {
        let session = BrewRewardGoalPreviewSession()
        let order = session.controller.goals.map(\.id)
        let progress = session.controller.progress
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let localize: (String) -> String = { bundle.localizedString(forKey: $0, value: nil, table: nil) }
            session.relocalize(using: localize)
            #expect(session.controller.goals.map(\.id) == order)
            #expect(session.controller.progress == progress)
            for (goal, keys) in zip(session.controller.goals, BrewRewardGoalPreviewSession.seedTextKeys) {
                #expect(goal.name == localize(keys.name) && goal.name != keys.name)
                #expect(goal.reward == localize(keys.reward) && goal.reward != keys.reward)
            }
            #expect(Set(session.controller.goals.map(\.name)).count == 6)
            for key in ["goals.challenge_again", "goals.challenge_again.confirm_title", "goals.error.capacity", "goals.import.capacity_help",
                "goals.cancel_balance.title", "goals.cancel_balance.forfeit", "goals.cancel_balance.transfer", "goals.cancel_balance.sevenDays",
                "goals.cancel_balance.oneMonth", "goals.cancel_balance.required", "goals.cancel_balance.help", "goals.cancel_balance.retained_until",
                "goals.cancel_balance.forfeited", "goals.cancel_balance.expired_at", "goals.cancel_balance.transfer_empty",
                "goals.error.cancel_expired", "goals.error.cancel_overlap", "goals.error.cancel_disposition"] {
                #expect(!localize(key).isEmpty && localize(key) != key)
            }
        }
        #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
    }

    @Test func relocalizationPreservesEachCustomizedFieldAndEveryUserCreatedGoal() throws {
        let session = BrewRewardGoalPreviewSession(), untouched = BrewRewardGoalPreviewSession()
        let otherData = untouched.controller.data
        var first = session.controller.goals[0], second = session.controller.goals[1]
        var completed = session.controller.goals[3], expired = session.controller.goals[4]
        first.name = "我自己取的目标名称"
        second.reward = "由我自己选择的奖励内容"
        completed.name = "我自己选的耳机"
        expired.reward = "我自己安排的聚餐"
        try session.controller.save(first)
        try session.controller.save(second)
        try session.controller.save(completed)
        try session.controller.save(expired)
        let added = RewardGoal(name: "新增的自定义目标", reward: "自定义奖励", targetAmount: 100,
            currencyCode: BrewRewardGoalPreviewSession.currencyCode, startDay: BrewRewardGoalPreviewSession.businessDay)
        try session.controller.save(added)
        try session.controller.move(second.id, offset: -1)
        let savedAdded = try #require(session.controller.goals.first { $0.id == added.id })
        let order = session.controller.goals.map(\.id)
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let localize: (String) -> String = { bundle.localizedString(forKey: $0, value: nil, table: nil) }
            session.relocalize(using: localize)
            let savedFirst = try #require(session.controller.goals.first { $0.id == first.id })
            let savedSecond = try #require(session.controller.goals.first { $0.id == second.id })
            #expect(savedFirst.name == first.name)
            #expect(savedFirst.reward == localize(BrewRewardGoalPreviewSession.seedTextKeys[0].reward))
            #expect(savedSecond.name == localize(BrewRewardGoalPreviewSession.seedTextKeys[1].name))
            #expect(savedSecond.reward == second.reward)
            #expect(session.controller.goals.first { $0.id == completed.id }?.name == completed.name)
            #expect(session.controller.goals.first { $0.id == completed.id }?.reward == localize(BrewRewardGoalPreviewSession.seedTextKeys[3].reward))
            #expect(session.controller.goals.first { $0.id == expired.id }?.name == localize(BrewRewardGoalPreviewSession.seedTextKeys[4].name))
            #expect(session.controller.goals.first { $0.id == expired.id }?.reward == expired.reward)
            #expect(session.controller.goals.first { $0.id == added.id } == savedAdded)
            #expect(session.controller.goals.map(\.id) == order)
            #expect(untouched.controller.data == otherData)
        }
    }

    @Test func notificationAndCompletionActionsOnlyUseTheInMemorySimulation() throws {
        let session = BrewRewardGoalPreviewSession()
        var granted = false
        session.controller.requestNotificationAuthorization { granted = $0 }
        #expect(granted && session.notifications.simulatedAuthorizationRequests == 1)
        var goal = try #require(session.controller.goals.first)
        goal.targetAmount = 306
        goal.systemNotification = true
        try session.controller.save(goal)
        #expect(session.controller.goals.first?.state == .active)
        #expect(session.notifications.simulatedDeliveries.isEmpty)
        let source = session.controller.goals[4]
        try session.controller.save(goal, importingFrom: [source.id])
        #expect(session.controller.progress[goal.id]?.rawAmount == goal.targetAmount)
        #expect(session.controller.progress[source.id]?.rawAmount == 0)
        #expect(session.controller.goals.first?.state == .completed)
        #expect(session.controller.progress[goal.id]?.isComplete == true)
        #expect(session.notifications.simulatedDeliveries.count == 1)
        #expect(session.notifications.simulatedDeliveries.first?.goalID == goal.id)
        #expect(session.controller.completionCelebration != nil)
        try session.controller.remove(goal.id)
        #expect(session.notifications.simulatedDeliveries.isEmpty)
        let other = BrewRewardGoalPreviewSession()
        #expect(other.notifications.simulatedAuthorizationRequests == 0 && other.notifications.simulatedDeliveries.isEmpty)
        #expect(other.controller.goals.first?.state == .active)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func nativeThemedEditorReturnUpdatesOnlyThePreviewSession() async throws {
        let session = BrewRewardGoalPreviewSession(), untouched = BrewRewardGoalPreviewSession()
        let otherData = untouched.controller.data
        var goal = session.controller.goals[2]
        goal.name = "通过编辑器保存"
        goal.targetAmount = 150
        var closed = false
        var savedAt: UInt64?
        let content = themed(RewardGoalEditor(goal: goal, controller: session.controller,
            onSave: { _ in savedAt = DispatchTime.now().uptimeNanoseconds }) { closed = true }, style: .ink)
        let (host, window) = makeWindow(content, size: CGSize(width: 630, height: 560))
        defer { close(host, window) }
        await settle(host)
        window.makeFirstResponder(host)
        let started = DispatchTime.now().uptimeNanoseconds
        try sendReturn(to: window)
        await settle(host)
        #expect(closed && session.controller.goals[2].name == goal.name)
        #expect(session.controller.progress[goal.id]?.fraction == -1.8)
        #expect(untouched.controller.data == otherData)
        #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
        let elapsed = Double(try #require(savedAt) - started) / 1_000_000
        #expect(elapsed < 250)
        print("目标内存账簿原生保存回调耗时：\(elapsed)ms")
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func nativeCompletedEditorKeepsAmountLockedAndDeadlineDecisionExtendsTheFakeGoal() async throws {
        let session = BrewRewardGoalPreviewSession()
        var completed = session.controller.goals[3]
        let original = completed
        completed.name += " 2"
        var completedClosed = false
        let (completedHost, completedWindow) = makeWindow(themed(RewardGoalEditor(goal: completed, controller: session.controller) {
            completedClosed = true
        }, style: .porcelain), size: CGSize(width: 630, height: 560))
        defer { close(completedHost, completedWindow) }
        await settle(completedHost)
        let amount = try #require(textFields(in: completedHost).first { $0.stringValue == "400" })
        #expect(!amount.isEnabled || !amount.isEditable)
        completedWindow.makeFirstResponder(completedHost)
        try sendReturn(to: completedWindow)
        await settle(completedHost)
        #expect(completedClosed && session.controller.goals[3].name == completed.name)
        #expect(session.controller.goals[3].completedAt == original.completedAt && session.controller.goals[3].completedAmount == 400)
        let expired = session.controller.goals[4]
        var decisionClosed = false
        let (deadlineHost, deadlineWindow) = makeWindow(themed(RewardGoalDeadlineDecision(goal: expired, controller: session.controller,
            calendar: BrewStylePreviewSession.calendar, businessDay: BrewRewardGoalPreviewSession.businessDay) {
            decisionClosed = true
        }, style: .gothic), size: CGSize(width: 560, height: 350))
        defer { close(deadlineHost, deadlineWindow) }
        await settle(deadlineHost)
        deadlineWindow.makeFirstResponder(deadlineHost)
        try sendReturn(to: deadlineWindow)
        await settle(deadlineHost)
        let continued = try #require(session.controller.goals.first { $0.originGoalID == expired.id })
        #expect(decisionClosed && continued.state == .active)
        #expect((continued.deadlineDay ?? "") > "2026-12-05")
        #expect(session.controller.goals[4].state == .failed && session.controller.goals[4].deadlineDay == "2026-12-05")
        #expect(session.controller.progress[expired.id]?.rawAmount == 0)
        #expect(session.controller.progress[continued.id]?.amount == 120)
        #expect(session.controller.completionCelebration == nil && session.notifications.simulatedDeliveries.isEmpty)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func nativeImportSelectionStagesOnlyAndCancellingAnEditorPreservesTheFakeLedger() async throws {
        let session = BrewRewardGoalPreviewSession()
        let before = session.controller.data, goal = session.controller.goals[0]
        let selected = Set(session.controller.goals[1 ... 2].map(\.id))
        var staged: Set<UUID> = [], selectorCancelled = false
        let selector = RewardGoalImportSelector(goal: goal, controller: session.controller, selected: selected,
            confirm: { staged = $0 }, close: { selectorCancelled = true })
        let (selectorHost, selectorWindow) = makeWindow(themed(selector, style: .ink), size: CGSize(width: 560, height: 620))
        defer { close(selectorHost, selectorWindow) }
        await settle(selectorHost)
        selectorWindow.makeFirstResponder(selectorHost)
        try sendReturn(to: selectorWindow)
        await settle(selectorHost)
        #expect(staged == selected && session.controller.data == before)
        try sendEscape(to: selectorWindow)
        await settle(selectorHost)
        #expect(selectorCancelled && session.controller.data == before)
        var draft = goal
        draft.name += " 2"
        var editorCancelled = false
        let (editorHost, editorWindow) = makeWindow(themed(RewardGoalEditor(goal: draft, controller: session.controller) {
            editorCancelled = true
        }, style: .porcelain), size: CGSize(width: 630, height: 560))
        defer { close(editorHost, editorWindow) }
        await settle(editorHost)
        editorWindow.makeFirstResponder(editorHost)
        try sendEscape(to: editorWindow)
        await settle(editorHost)
        #expect(editorCancelled && session.controller.data == before)
        #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func nativeSettledAllocationRequiresAnExplicitTimingChoiceBeforeSaving() async throws {
        let session = BrewRewardGoalPreviewSession()
        let before = session.controller.data
        let allocation = RewardGoalAllocationEditor(controller: session.controller,
            calendar: BrewStylePreviewSession.calendar, businessDay: BrewRewardGoalPreviewSession.businessDay, isTodaySettled: true)
        let (host, window) = makeWindow(themed(allocation, style: .cyberpunk), size: CGSize(width: 560, height: 620))
        defer { close(host, window) }
        await settle(host)
        window.makeFirstResponder(host)
        try sendReturn(to: window)
        await settle(host)
        #expect(session.controller.data == before)
        #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func creatingASecondGoalPresentsAllocationOnlyAfterTheEditorDismisses() async throws {
        let preferences = BrewRewardGoalPreviewPreferences(), notifications = BrewRewardGoalPreviewNotifications()
        let controller = RewardGoalsController(defaults: preferences, notifications: notifications, now: { BrewRewardGoalPreviewSession.referenceDate })
        controller.updateSettlementContext(businessDay: BrewRewardGoalPreviewSession.businessDay, isSettled: false,
            calendar: BrewStylePreviewSession.calendar)
        let first = RewardGoal(name: "给自己换件衣服", reward: "一件喜欢的新衣服", targetAmount: 100, currencyCode: "CNY",
            startDay: BrewRewardGoalPreviewSession.businessDay, checkMode: .daily)
        try controller.save(first)
        let content = themed(RewardGoalsView(controller: controller, currencyCode: "CNY", calendar: BrewStylePreviewSession.calendar,
            businessDay: BrewRewardGoalPreviewSession.businessDay, compact: true), style: .ink).frame(width: 720, height: 660)
        let (host, window) = makeWindow(content, size: CGSize(width: 720, height: 660))
        defer { close(host, window) }
        await settle(host)
        let firstTrash = try #require(trashCenters(in: host).first)
        let addPoint = CGPoint(x: 650, y: firstTrash.y - 48)
        try await click(addPoint, in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let cancelledEditor = try #require(window.attachedSheet)
        let cancelledHost = try #require(cancelledEditor.contentView)
        cancelledEditor.makeFirstResponder(cancelledHost)
        try sendEscape(to: cancelledEditor)
        await waitForSheet(in: window, presented: false)
        #expect(controller.goals.count == 1 && window.attachedSheet == nil)
        try await click(addPoint, in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let editorWindow = try #require(window.attachedSheet)
        let editorHost = try #require(editorWindow.contentView)
        await settle(editorHost)
        let name = try #require(textFields(in: editorHost).first { $0.stringValue.isEmpty && $0.isEnabled && $0.isEditable })
        try replaceText(in: name, with: "给自己买个新游戏", window: editorWindow)
        let target = try #require(textFields(in: editorHost).first { $0.stringValue == "100" })
        try replaceText(in: target, with: "200", window: editorWindow)
        await settle(editorHost)
        editorWindow.makeFirstResponder(editorHost)
        try sendReturn(to: editorWindow)
        for _ in 0 ..< 40 {
            if let sheet = window.attachedSheet, sheet !== editorWindow { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let allocation = try #require(window.attachedSheet)
        let allocationHost = try #require(allocation.contentView)
        await settle(allocationHost)
        #expect(allocation !== editorWindow && !editorWindow.isVisible)
        #expect(allocation.sheetParent === window && allocation.attachedSheet == nil)
        let percentages = textFields(in: allocationHost).filter { $0.isEnabled && $0.isEditable }.compactMap {
            LocalizedNumberInput.value($0.stringValue, locale: LocalizationManager.shared.currentLocale)
        }
        #expect(percentages.count == 2 && percentages.reduce(0, +) == 100)
        #expect(percentages.allSatisfy { $0.rounded() == $0 })
        let second = try #require(controller.goals.first { $0.id != first.id })
        #expect(second.name == "给自己买个新游戏" && second.targetAmount == 200)
        let saved = controller.data
        allocation.makeFirstResponder(allocationHost)
        try sendEscape(to: allocation)
        await waitForSheet(in: window, presented: false)
        #expect(window.attachedSheet == nil && controller.data == saved)
        let trash = try #require(trashCenters(in: host).first)
        try await click(CGPoint(x: trash.x - 80, y: trash.y), in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let existingEditor = try #require(window.attachedSheet)
        let existingHost = try #require(existingEditor.contentView)
        await settle(existingHost)
        for _ in 0 ..< 30 {
            let fields = textFields(in: existingHost)
            if fields.contains(where: { $0.stringValue == first.name }) && fields.contains(where: { $0.stringValue == "100" }) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(textFields(in: existingHost).contains { $0.stringValue == first.name })
        #expect(textFields(in: existingHost).contains { $0.stringValue == "100" })
        #expect(existingEditor.makeFirstResponder(existingHost))
        try sendReturn(to: existingEditor)
        await waitForSheet(in: window, presented: false)
        try await Task.sleep(for: .milliseconds(300))
        #expect(window.attachedSheet == nil && controller.goals.count == 2)
        #expect(notifications.simulatedAuthorizationRequests == 0 && notifications.simulatedDeliveries.isEmpty)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func realPreviewControlsOpenThemedSheetsAndKeepEditsAcrossPageAndThemeChanges() async throws {
        let session = BrewRewardGoalPreviewSession()
        let activeOrder = session.controller.goals.filter { $0.state == .active }.map(\.id)
        let history = session.controller.goals.filter { $0.state != .active }
        let (host, window) = makeWindow(BrewStylePreviewView(style: .ink, page: .goals, rewardPreview: session),
            size: CGSize(width: 900, height: 740))
        defer { close(host, window) }
        await settle(host)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try capture(host, name: "interactive-preview-before")
        #expect(host.fittingSize == CGSize(width: 900, height: 740))
        let scrolls = scrollViews(in: host)
        #expect(scrolls.count == 1)
        let scroll = try #require(scrolls.first)
        let document = try #require(scroll.documentView)
        #expect(document.bounds.height <= scroll.contentView.bounds.height + 1)
        #expect(try trashCenters(in: host).count == 3)
        try await click(CGPoint(x: 443, y: 223), in: host, window: window)
        await settle(host)
        #expect(try trashCenters(in: host).count == 1)
        try capture(host, name: "interactive-preview-completed-tab")
        try await click(CGPoint(x: 751, y: 223), in: host, window: window)
        await settle(host)
        #expect(try trashCenters(in: host, failedTab: true).count == 1)
        try capture(host, name: "interactive-preview-failed-tab")
        try await click(CGPoint(x: 597, y: 223), in: host, window: window)
        await settle(host)
        #expect(try trashCenters(in: host).count == 1)
        try capture(host, name: "interactive-preview-cancelled-seed-tab")
        try await click(CGPoint(x: 289, y: 223), in: host, window: window)
        await settle(host)
        #expect(try trashCenters(in: host).count == 3)
        let goal = try #require(session.controller.goals.first)
        let editedName = goal.name + " 2"
        let firstTrash = try #require(trashCenters(in: host).first)
        try await click(CGPoint(x: firstTrash.x - 80, y: firstTrash.y), in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let sheet = try #require(window.attachedSheet)
        let sheetHost = try #require(sheet.contentView)
        try capture(sheetHost, name: "interactive-preview-themed-editor")
        let nameField = try #require(textFields(in: sheetHost).first { $0.stringValue == goal.name })
        #expect(sheet.makeFirstResponder(nameField))
        let editor = try #require(nameField.currentEditor() as? NSTextView)
        editor.string = editedName
        editor.didChangeText()
        await settle(sheetHost)
        sheet.makeFirstResponder(sheetHost)
        try sendReturn(to: sheet)
        await settle(host)
        #expect(session.controller.goals.first?.name == editedName)
        try await click(CGPoint(x: 90, y: 250), in: host, window: window)
        await settle(host)
        try await click(CGPoint(x: 824, y: 52), in: host, window: window)
        try await Task.sleep(for: .milliseconds(500))
        await settle(host)
        try await click(CGPoint(x: 90, y: 410), in: host, window: window)
        await settle(host)
        #expect(session.controller.goals.first?.name == editedName)
        try capture(host, name: "interactive-preview-after-theme-switch")
        let trash = try trashCenters(in: host)
        try #require(trash.count >= 2)
        try await drag(CGPoint(x: trash[0].x + 40, y: trash[0].y), downward: trash[1].y - trash[0].y, in: host, window: window)
        #expect(session.controller.goals.filter { $0.state == .active }.map(\.id) == [activeOrder[1], activeOrder[0], activeOrder[2]])
        #expect(session.controller.goals.filter { $0.state != .active } == history)
        try await Task.sleep(for: .milliseconds(900))
        await settle(host)
        try capture(host, name: "interactive-preview-after-drag")
        let movedTrash = try #require(trashCenters(in: host).dropFirst().first)
        let balanceBeforeCancellation = session.controller.progress[goal.id]?.rawAmount
        try await click(CGPoint(x: movedTrash.x - 40, y: movedTrash.y), in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let cancellation = try #require(window.attachedSheet)
        let cancellationHost = try #require(cancellation.contentView)
        try capture(cancellationHost, name: "interactive-preview-cancel-confirmation")
        try await click(CGPoint(x: cancellationHost.bounds.width * 0.25, y: cancellationHost.bounds.height * 0.74),
            in: cancellationHost, window: cancellation)
        cancellation.makeFirstResponder(cancellationHost)
        try sendReturn(to: cancellation)
        await waitForSheet(in: window, presented: false)
        await settle(host)
        #expect(session.controller.goals.count == 6)
        #expect(session.controller.goals.first { $0.id == goal.id }?.state == .cancelled)
        #expect(session.controller.progress[goal.id]?.rawAmount == balanceBeforeCancellation)
        #expect(session.controller.goals.filter { history.map(\.id).contains($0.id) } == history)
        #expect(try trashCenters(in: host).count == 2)
        try capture(host, name: "interactive-preview-cancelled-tab")
        let cancelledTrash = try #require(trashCenters(in: host).first)
        try await click(cancelledTrash, in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let deletion = try #require(window.attachedSheet)
        let deletionHost = try #require(deletion.contentView)
        deletion.makeFirstResponder(deletionHost)
        try sendReturn(to: deletion)
        await settle(host)
        #expect(session.controller.goals.count == 5 && !session.controller.goals.contains { $0.id == goal.id })
        #expect(session.controller.goals.filter { $0.state != .active } == history)
        try session.controller.data.validate()
        try capture(host, name: "interactive-preview-after-delete")
        await waitForSheet(in: window, presented: false)
        #expect(window.attachedSheet == nil)
        #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func historicalCardsCanOpenAndCancelTheirDeleteConfirmations() async throws {
        let session = BrewRewardGoalPreviewSession()
        try session.controller.cancel(session.controller.goals[0].id, disposition: .sevenDays)
        let before = session.controller.data
        let (host, window) = makeWindow(BrewStylePreviewView(style: .gothic, page: .goals, rewardPreview: session),
            size: CGSize(width: 900, height: 740))
        defer { close(host, window) }
        await settle(host)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, x) in [443.0, 597.0, 751.0].enumerated() {
            try await click(CGPoint(x: x, y: 223), in: host, window: window)
            try capture(host, name: "gothic-preview-history-" + String(index))
            let trash = try #require(trashCenters(in: host, failedTab: index == 2).first)
            try await click(trash, in: host, window: window)
            await waitForSheet(in: window, presented: true)
            let sheet = try #require(window.attachedSheet)
            let sheetHost = try #require(sheet.contentView)
            sheet.makeFirstResponder(sheetHost)
            try sendEscape(to: sheet)
            await waitForSheet(in: window, presented: false)
            #expect(session.controller.data == before)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true),
          arguments: [BrewVisualStyle.cyberpunk, .ink, .gothic])
    func deleteConfirmationKeepsThePreviewOpenAndReopeningRestoresTheGoal(style: BrewVisualStyle) async throws {
        let session = BrewRewardGoalPreviewSession()
        let original = try #require(session.controller.goals.first)
        let host = NSHostingView(rootView: BrewStylePreviewView(style: style, page: .goals, rewardPreview: session)
            .environment(\.rewardGoalReducedMotionOverride, false))
        let window = GoalPreviewTestWindow(contentRect: CGRect(x: -10000, y: -10000, width: 900, height: 740),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.alphaValue = 0
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { close(host, window) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        await settle(host)
        try capture(host, name: "delete-\(style.rawValue)-before")
        let trash = try #require(trashCenters(in: host).first)
        try await click(trash, in: host, window: window)
        await waitForSheet(in: window, presented: true)
        let dialog = try #require(window.attachedSheet)
        let dialogHost = try #require(dialog.contentView)
        try capture(dialogHost, name: "delete-\(style.rawValue)-confirmation")
        #expect(!BrewStylePreviewDismissalView.isOutside(preview: host, eventWindow: dialog, location: .zero))
        dialog.makeFirstResponder(dialogHost)
        try sendReturn(to: dialog)
        try await Task.sleep(for: .milliseconds(415))
        try capture(host, name: "delete-\(style.rawValue)-during")
        await waitForSheet(in: window, presented: false)
        try await Task.sleep(for: .milliseconds(550))
        try capture(host, name: "delete-\(style.rawValue)-after")
        #expect(window.attachedSheet == nil && window.isVisible && !window.isKeyWindow)
        #expect(session.controller.goals.count == 5)
        #expect(!session.controller.goals.contains { $0.id == original.id })
        #expect(try trashCenters(in: host).count == 2)
        let reopened = BrewRewardGoalPreviewSession()
        #expect(reopened.controller.goals.count == 6)
        #expect(reopened.controller.goals.first?.name == original.name)
    }

    private var directory: URL { FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGoalsPreviewReview") }

    private func themed<V: View>(_ content: V, style: BrewVisualStyle) -> some View {
        content.modifier(BrewRewardGoalsTheme()).buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())
            .toggleStyle(BrewToggleStyle(checkbox: true)).preferredColorScheme(style.palette().scheme).tint(style.palette().color)
            .fontDesign(style.skin.fontDesign).environment(\.brewVisualStyleOverride, style)
            .environment(\.brewPaletteOverride, style.palette()).environment(\.rewardGoalReducedMotionOverride, true)
    }

    private func makeWindow<V: View>(_ view: V, size: CGSize) -> (NSHostingView<V>, NSWindow) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        window.orderFrontRegardless()
        return (host, window)
    }

    private func close(_ host: NSView, _ window: NSWindow) {
        if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
        window.orderOut(nil); window.contentView = nil; window.close()
    }

    private func settle(_ host: NSView) async {
        for _ in 0 ..< 16 {
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    private func waitForSheet(in window: NSWindow, presented: Bool) async {
        for _ in 0 ..< 30 {
            if (window.attachedSheet != nil) == presented { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func textFields(in root: NSView) -> [NSTextField] {
        ((root as? NSTextField).map { [$0] } ?? []) + root.subviews.flatMap { textFields(in: $0) }
    }

    private func replaceText(in field: NSTextField, with value: String, window: NSWindow) throws {
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.string = value
        editor.didChangeText()
    }

    private func scrollViews(in root: NSView) -> [NSScrollView] {
        ((root as? NSScrollView).map { [$0] } ?? []) + root.subviews.flatMap { scrollViews(in: $0) }
    }

    private func click(_ point: CGPoint, in host: NSView, window: NSWindow) async throws {
        let local = CGPoint(x: point.x, y: host.isFlipped ? point.y : host.bounds.height - point.y)
        let location = host.convert(local, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
            if type == .leftMouseDown { try await Task.sleep(for: .milliseconds(60)) }
        }
        try await Task.sleep(for: .milliseconds(420))
        await settle(host)
    }

    private func drag(_ point: CGPoint, downward distance: CGFloat, in host: NSView, window: NSWindow) async throws {
        let local = CGPoint(x: point.x, y: host.isFlipped ? point.y : host.bounds.height - point.y)
        let start = host.convert(local, to: nil)
        func event(_ type: NSEvent.EventType, point: CGPoint) throws {
            window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
        }
        try event(.leftMouseDown, point: start)
        try await Task.sleep(for: .milliseconds(350))
        for step in 1 ... 8 {
            try event(.leftMouseDragged, point: CGPoint(x: start.x, y: start.y - distance * CGFloat(step) / 8))
            await settle(host)
        }
        try event(.leftMouseUp, point: CGPoint(x: start.x, y: start.y - distance))
        await settle(host)
    }

    private func trashCenters(in host: NSView, failedTab: Bool = false) throws -> [CGPoint] {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let scaleX = host.bounds.width / CGFloat(bitmap.pixelsWide)
        let scaleY = host.bounds.height / CGFloat(bitmap.pixelsHigh)
        var groups: [CGRect] = []
        for y in 0 ..< bitmap.pixelsHigh {
            let red = (Int(Double(bitmap.pixelsWide) * 0.55) ..< Int(Double(bitmap.pixelsWide) * (failedTab ? 0.82 : 0.9))).filter { x in
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                return color.redComponent > 0.45 && color.redComponent > 1.6 * max(color.greenComponent, color.blueComponent)
            }
            guard let minX = red.first, let maxX = red.last else { continue }
            let row = CGRect(x: minX, y: y, width: maxX - minX + 1, height: 1)
            if let last = groups.last, row.minY <= last.maxY + 2 { groups[groups.count - 1] = last.union(row) }
            else { groups.append(row) }
        }
        return groups.filter { $0.width * scaleX >= 9 && $0.width * scaleX < 40 && $0.height * scaleY >= 10 }.map {
            CGPoint(x: $0.midX * scaleX, y: $0.midY * scaleY)
        }
    }

    private func sendReturn(to window: NSWindow) throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        window.sendEvent(event)
    }

    private func sendEscape(to window: NSWindow) throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        window.sendEvent(event)
    }

    private func capture(_ host: NSView, name: String) throws {
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        let bytes = try #require(image.representation(using: .png, properties: [:]))
        try bytes.write(to: directory.appendingPathComponent(name + ".png"))
    }
}

private final class GoalPreviewTestWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
