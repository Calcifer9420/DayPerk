import AppKit

enum StorageNotice {
    static func presentIfNeeded(store: UserDataStore = .shared) {
        let issues = StorageHealth.issues(in: store, lockedKeys: store.lockedKeys)
        guard !issues.isEmpty else { return }
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = L10n.text("storage.notice.title")
        alert.informativeText = L10n.format("storage.notice.detail", StorageHealth.summary(issues), store.domainsDirectory.path)
        alert.addButton(withTitle: L10n.text("storage.notice.keep"))
        alert.addButton(withTitle: L10n.text("storage.notice.show"))
        let discardable = issues.contains { $0.kind != .newerVersion }
        if discardable { alert.addButton(withTitle: L10n.text("storage.notice.discard")) }
        switch alert.runModal() {
        case .alertSecondButtonReturn:
            NSWorkspace.shared.activateFileViewerSelecting([store.domainsDirectory])
        case .alertThirdButtonReturn where discardable:
            let confirm = NSAlert()
            confirm.alertStyle = .warning
            confirm.messageText = L10n.text("storage.discard.title")
            confirm.informativeText = L10n.text("storage.discard.detail")
            confirm.addButton(withTitle: L10n.text("storage.discard.confirm"))
            confirm.addButton(withTitle: L10n.text("ui.cancel.2cd0f3be"))
            if confirm.runModal() == .alertFirstButtonReturn { StorageHealth.discardPreservedCopies(in: store) }
        default: break
        }
    }
}

extension Notification.Name {
    static let dayPerkStorageNeedsAttention = Notification.Name("DayPerkStorageNeedsAttention")
}
