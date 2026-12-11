import Foundation
import Testing
import UserNotifications
@testable import DayPerk

@MainActor struct RewardGoalNotificationRemovalTests {
    private func event() -> RewardGoalCompletion {
        RewardGoalCompletion(id: UUID(), goalID: UUID(), name: "已删除的目标", reward: "奖励", amount: 100, currencyCode: "CNY")
    }

    @Test func deletingBeforeAuthorizationReturnsCannotScheduleTheDeletedGoal() async throws {
        let goal = event()
        var authorization: ((UNAuthorizationStatus) -> Void)?
        var scheduled: [String] = []
        var removed: [String] = []
        var completions = 0
        let service = NativeRewardGoalNotifications(authorizationStatus: { authorization = $0 },
            schedule: { request, completion in scheduled.append(request.identifier); completion(nil) },
            removeRequests: { removed += $0 })
        service.deliver(goal) { failure in #expect(failure == nil); completions += 1 }
        service.remove(goal.id)
        authorization?(.authorized)
        try await Task.sleep(for: .milliseconds(25))
        #expect(scheduled.isEmpty && completions == 1)
        #expect(removed == ["reward-goal-" + goal.id.uuidString])
    }

    @Test func deletingWhileTheSystemSchedulesAlsoRemovesTheLateDeliveredRequest() async throws {
        let goal = event()
        var scheduled: UNNotificationRequest?
        var scheduledCompletion: ((Error?) -> Void)?
        var removed: [String] = []
        var completions = 0
        let service = NativeRewardGoalNotifications(authorizationStatus: { $0(.authorized) },
            schedule: { request, completion in scheduled = request; scheduledCompletion = completion },
            removeRequests: { removed += $0 })
        service.deliver(goal) { failure in #expect(failure == nil); completions += 1 }
        try await Task.sleep(for: .milliseconds(25))
        #expect(scheduled?.identifier == "reward-goal-" + goal.id.uuidString)
        service.remove(goal.id)
        scheduledCompletion?(CocoaError(.userCancelled))
        try await Task.sleep(for: .milliseconds(25))
        #expect(completions == 1 && removed.count == 2)
        #expect(Set(removed) == ["reward-goal-" + goal.id.uuidString])
    }

    @Test func deletingOneGoalDoesNotCancelAnotherGoalsNotification() async throws {
        let deleted = event(), kept = event()
        var authorizations: [(UNAuthorizationStatus) -> Void] = []
        var scheduled: [String] = []
        let service = NativeRewardGoalNotifications(authorizationStatus: { authorizations.append($0) },
            schedule: { request, completion in scheduled.append(request.identifier); completion(nil) },
            removeRequests: { _ in })
        service.deliver(deleted) { _ in }
        service.deliver(kept) { _ in }
        service.remove(deleted.id)
        for callback in authorizations { callback(.authorized) }
        try await Task.sleep(for: .milliseconds(25))
        #expect(scheduled == ["reward-goal-" + kept.id.uuidString])
    }
}
