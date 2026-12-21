import Foundation

extension DayPerkModel {
    func performShortcutActions(_ binding: GlobalShortcutBinding) {
        let actions = binding.actions
        guard Set(actions.map(\.target)).count == actions.count else { return }
        if let id = binding.statusID {
            guard let status = workStatus.data.available.first(where: { $0.id == id }),
                  !actions.contains(where: { $0.target == .working }) else {
                DispatchQueue.main.async { ActionToastCenter.shared.show("shortcut.status.unavailable", isError: true) }
                return
            }
            guard workStatus.data.enabled else {
                DispatchQueue.main.async { ActionToastCenter.shared.show("shortcut.status.recording_disabled", isError: true) }
                return
            }
            guard !status.isWorking || tracking.plan.ratePerSecond > 0 else {
                DispatchQueue.main.async { ActionToastCenter.shared.show("ui.save_valid_pay_and_working_time_set.817c0d5d", isError: true) }
                return
            }
        }
        let targets = GlobalShortcutState(working: tracking.state.isWorking, caffeine: tracking.state.caffeineEnabled,
                                          sensitive: privacy.isPrivacyModeEnabled, data: access.isDataLocked).resolving(actions)
        var errors: [String] = []
        if let enabled = targets[.caffeine] {
            tracking.setCaffeine(enabled, triggerAutomation: binding.triggersAutomation)
            if let error = tracking.errorMessage { errors.append(error) }
        }
        if let enabled = targets[.working] {
            tracking.setWorking(enabled)
            if let error = tracking.errorMessage, !errors.contains(error) { errors.append(error) }
        }
        if let id = binding.statusID { workStatus.select(id) }
        access.applyShortcutPrivacy(hidden: targets[.sensitive], locked: targets[.data], privacy: privacy,
                                    triggerAutomation: binding.triggersAutomation)
        if !errors.isEmpty {
            let message = errors.joined(separator: "\n")
            DispatchQueue.main.async { ActionToastCenter.shared.show(message, isError: true) }
        }
    }
}
