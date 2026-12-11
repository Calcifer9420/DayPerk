import Foundation
import UserNotifications

enum RewardGoalNotificationFailure: Error, Equatable {
    case authorizationDenied, schedulingFailed
}

protocol RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void)
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void)
    func remove(_ id: UUID)
}

extension RewardGoalNotificationService {
    func remove(_ id: UUID) {}
}

struct NativeRewardGoalNotifications: RewardGoalNotificationService {
    var authorizationStatus: (@escaping (UNAuthorizationStatus) -> Void) -> Void = { completion in
        UNUserNotificationCenter.current().getNotificationSettings { completion($0.authorizationStatus) }
    }
    var schedule: (UNNotificationRequest, @escaping (Error?) -> Void) -> Void = { request, completion in
        let center = UNUserNotificationCenter.current()
        center.delegate = RewardGoalNotificationDelegate.shared
        center.add(request, withCompletionHandler: completion)
    }
    var removeRequests: ([String]) -> Void = { identifiers in
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
    var gate = RewardGoalNotificationGate()

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().delegate = RewardGoalNotificationDelegate.shared
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) {
        let token = gate.begin(event.id)
        authorizationStatus { status in
            DispatchQueue.main.async {
                guard !token.isCancelled else {
                    gate.finish(event.id, token: token)
                    completion(nil)
                    return
                }
                guard status == .authorized || status == .provisional else {
                    gate.finish(event.id, token: token)
                    completion(.authorizationDenied)
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = L10n.text("goals.notification.title")
                content.body = String(format: L10n.text("goals.notification.body"), event.name, event.reward)
                content.sound = .default
                let request = UNNotificationRequest(identifier: "reward-goal-" + event.id.uuidString, content: content, trigger: nil)
                schedule(request) { error in
                    DispatchQueue.main.async {
                        if token.isCancelled { removeRequests([request.identifier]) }
                        gate.finish(event.id, token: token)
                        completion(token.isCancelled ? nil : error == nil ? nil : .schedulingFailed)
                    }
                }
            }
        }
    }

    func remove(_ id: UUID) {
        gate.cancel(id)
        removeRequests(["reward-goal-" + id.uuidString])
    }
}

final class RewardGoalNotificationGate {
    final class Token {
        private let lock = NSLock()
        private var cancelled = false
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
        func cancel() { lock.lock(); defer { lock.unlock() }; cancelled = true }
    }

    private let lock = NSLock()
    private var deliveries: [UUID: Token] = [:]
    func begin(_ id: UUID) -> Token {
        lock.lock(); defer { lock.unlock() }
        deliveries[id]?.cancel()
        let token = Token()
        deliveries[id] = token
        return token
    }
    func cancel(_ id: UUID) {
        lock.lock(); defer { lock.unlock() }
        deliveries.removeValue(forKey: id)?.cancel()
    }
    func finish(_ id: UUID, token: Token) {
        lock.lock(); defer { lock.unlock() }
        if deliveries[id] === token { deliveries.removeValue(forKey: id) }
    }
}

private final class RewardGoalNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = RewardGoalNotificationDelegate()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
