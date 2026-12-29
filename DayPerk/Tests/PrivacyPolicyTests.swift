import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct PrivacyPolicyTests {
    @Test func bundledManifestDeclaresTheProductionPreferenceAndMenuTimingReasons() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let uses = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let reasons = Dictionary(uniqueKeysWithValues: try uses.map { use in
            (try #require(use["NSPrivacyAccessedAPIType"] as? String), try #require(use["NSPrivacyAccessedAPITypeReasons"] as? [String]))
        })
        #expect(reasons == ["NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"], "NSPrivacyAccessedAPICategorySystemBootTime": ["35F9.1"]])
    }

    @MainActor @Test func policyHeadingsUseRomanNumerals() {
        #expect(PrivacyPolicyView.sections.first == "scope" && PrivacyPolicyView.sections.last == "changes")
        #expect(!PrivacyPolicyView.sections.contains { ["retention", "rights", "children"].contains($0) })
        #expect((1...10).map(PrivacyPolicyView.numeral) == ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"])
    }

    @Test func everySupportedLanguageContainsTheCompletePolicyWithoutFallback() throws {
        let keys = ["privacy.policy.title", "privacy.policy.done"]
            + PrivacyPolicyView.sections.flatMap { ["privacy.policy.\($0).title", "privacy.policy.\($0).body"] }
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let value = bundle.localizedString(forKey: key, value: "missing-policy", table: "Localizable")
                #expect(value != "missing-policy" && value != key && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "\(language.rawValue)缺少\(key)")
                #expect(!value.contains("https://example") && !value.contains("TODO"))
                #expect(!value.contains("Nager.Date"))
            }
        }
        #expect(!PreferencePage.display.blocksContent(dataLocked: true, salaryUnlocked: false))
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativePolicyRemainsScrollableInAllSevenLanguages() throws {
        let manager = LocalizationManager.shared
        let previous = manager.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer {
            manager.setLanguage(previous)
            if let stored { UserDataStore.shared.set(stored, forKey: "appLanguage") }
            else { UserDataStore.shared.removeObject(forKey: "appLanguage") }
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPrivacyPolicyReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        print("隐私政策原生截图：" + directory.path)
        for language in AppLanguage.allCases where language != .system {
            manager.setLanguage(language)
            let style: BrewVisualStyle = language == .english ? .cyberpunk : .ink
            let host = NSHostingView(rootView: PrivacyPolicyView().environment(\.locale, manager.currentLocale)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette()))
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 620, height: 640),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.contentView = nil; window.close() }
            host.frame = NSRect(x: 0, y: 0, width: 620, height: 640)
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            let scroll = try #require(scrollViews(in: host).first)
            let document = try #require(scroll.documentView)
            #expect(document.frame.height > scroll.contentView.bounds.height)
            try save(host, to: directory.appendingPathComponent(language.rawValue + ".png"))
            scroll.contentView.scroll(to: NSPoint(x: 0, y: document.frame.height - scroll.contentView.bounds.height))
            scroll.reflectScrolledClipView(scroll.contentView)
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            #expect(scroll.contentView.bounds.maxY >= document.frame.height - 1)
            try save(host, to: directory.appendingPathComponent(language.rawValue + "-end.png"))
            #expect(!window.isVisible)
        }
    }

    @MainActor private func scrollViews(in view: NSView) -> [NSScrollView] {
        (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap(scrollViews)
    }

    @MainActor private func save(_ view: NSView, to url: URL) throws {
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
    }
}
