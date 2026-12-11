import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewSalaryHeaderHelpTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func themedPreviewShowsBothSharedTitleHelpButtonsAtTheOriginalSize() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let storedLanguage = UserDataStore.shared.object(forKey: "appLanguage")
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer {
            LocalizationManager.shared.setLanguage(language)
            if let storedLanguage { UserDataStore.shared.set(storedLanguage, forKey: "appLanguage") }
            else { UserDataStore.shared.removeObject(forKey: "appLanguage") }
        }
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        let host = NSHostingView(rootView: BrewStylePreviewView(style: .ink))
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: 120, y: 100, width: 900, height: 740), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 900, height: 740)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        for key in ["ui.pay_changes_recalculate_today_from.28108f7e", "ui.gross_monthly_income_is_base_salary.402a8bcb"] {
            let help = try #require(descendants(host).compactMap { $0 as? HoverHelpButton }.first { $0.explanation == L10n.text(key) })
            #expect(help.convert(help.bounds, to: host).maxX < 650)
            help.performClick(nil)
            try await Task.sleep(for: .milliseconds(40))
            #expect(NSApp.windows.contains { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })
            HoverHelpButton.closeActive()
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSalaryHeaderHelpReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("ink-preview-salary.png"))
        #expect(host.frame.size == CGSize(width: 900, height: 740))
        LocalizationManager.shared.setLanguage(language)
        if let storedLanguage { UserDataStore.shared.set(storedLanguage, forKey: "appLanguage") }
        else { UserDataStore.shared.removeObject(forKey: "appLanguage") }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: saved))
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
}
