import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.correction"))
struct WorkCorrectionLiveDisplayTests {
    @Test func retainedCorrectionFieldFollowsTheDashboardUntilItIsEdited() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        try UserDataStore.shared.replace(with: [:])
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: saved)
        }
        try model.tracking.correctToday(seconds: 5116)
        let host = NSHostingView(rootView: WorkDataCorrectionView(model: model))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 1000, height: 2000),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        try await settle(host)
        let input = try #require(fields(in: host).first { $0.isEditable && $0.stringValue == "01:25:16" })
        try model.tracking.correctToday(seconds: 22954)
        try await settle(host)
        #expect(model.today.seconds == 22954)
        #expect(input.stringValue == WorkDurationInput.format(model.today.seconds))
        input.stringValue = "07:10:00"
        input.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: input))
        try model.tracking.correctToday(seconds: 23014)
        try await settle(host)
        #expect(model.today.seconds == 23014)
        #expect(input.stringValue == "07:10:00")
        #expect(!window.isVisible)
    }

    private func fields(in view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap { fields(in: $0) }
    }

    private func settle(_ host: NSView) async throws {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(120))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
    }
}
