import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

@MainActor @Suite(.serialized)
struct PreferencesPageLanguageTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func cachedPagesRefreshTitlesDefaultNamesAndMenuControlsWithoutSavingShortcutDrafts() async throws {
        let language = LocalizationManager.shared
        let original = language.currentLanguage
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(false) })
        defer {
            model.tracking.shutdown(); language.setLanguage(original)
            try? UserDataStore.shared.replace(with: saved)
        }
        let draft = ShortcutLanguageDraft()
        let expectedDraft = draft.values
        let settings = NSHostingView(rootView: DayPerkPreferencesView(model: model, initialPage: .workStatus))
        let shortcuts = NSHostingView(rootView: ShortcutLanguageHost(controller: model.shortcuts, draft: draft))
        let additionalPages: [(PreferencePage, String)] = [(.linking, "ui.startup_caffeine.14973437"), (.today, "correction.choose_date"), (.data, "backup.local_folder")]
        let additionalHosts = additionalPages.map { NSHostingView(rootView: ConcretePageLanguageHost(model: model, page: $0.0)) }
        let windows = [makeWindow(settings, size: CGSize(width: 980, height: 1000)),
                       makeWindow(shortcuts, size: CGSize(width: 760, height: 700))]
            + additionalHosts.map { makeWindow($0, size: CGSize(width: 900, height: 900)) }
        defer { for window in windows { window.contentView = nil; window.close() } }
        for value in [AppLanguage.english, .chinese, .french] {
            language.setLanguage(value)
            await Task.yield(); try await Task.sleep(for: .milliseconds(80))
            settings.layoutSubtreeIfNeeded(); shortcuts.layoutSubtreeIfNeeded()
            let bitmap = try #require(settings.bitmapImageRepForCachingDisplay(in: settings.bounds))
            settings.cacheDisplay(in: settings.bounds, to: bitmap)
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = value == .chinese ? ["zh-Hans"] : value == .french ? ["fr-FR"] : ["en-US"]
            try VNImageRequestHandler(cgImage: #require(bitmap.cgImage)).perform([request])
            let text = normalize((request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " "))
            for key in ["workstatus.title", "workstatus.preset.work", "workstatus.preset.rest"] {
                #expect(text.contains(normalize(L10n.text(key))), "页面未刷新：\(value.rawValue)/\(key)")
            }
            let menuBitmap = try #require(shortcuts.bitmapImageRepForCachingDisplay(in: shortcuts.bounds))
            shortcuts.cacheDisplay(in: shortcuts.bounds, to: menuBitmap)
            let menuRequest = VNRecognizeTextRequest()
            menuRequest.recognitionLevel = .accurate; menuRequest.recognitionLanguages = request.recognitionLanguages
            try VNImageRequestHandler(cgImage: #require(menuBitmap.cgImage)).perform([menuRequest])
            let menuText = normalize((menuRequest.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " "))
            #expect(menuText.contains(normalize(L10n.text("shortcut.title"))), "快捷键标题未刷新：\(value.rawValue)")
            #expect(menuText.contains(normalize(L10n.text("shortcut.no_action"))), "菜单控件未刷新：\(value.rawValue)")
            #expect(draft.values == expectedDraft && model.shortcuts.bindings != expectedDraft)
            for (index, page) in additionalPages.enumerated() {
                let host = additionalHosts[index]
                host.layoutSubtreeIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate; request.recognitionLanguages = menuRequest.recognitionLanguages
                try VNImageRequestHandler(cgImage: #require(bitmap.cgImage)).perform([request])
                let text = normalize((request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " "))
                #expect(text.contains(normalize(L10n.text(page.1))), "设置子页未刷新：\(value.rawValue)/\(page.0)")
            }
        }
    }

    private func makeWindow<V: View>(_ host: NSHostingView<V>, size: CGSize) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; host.sizingOptions = []
        window.contentView = host; host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        return window
    }

    private func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .filter { !$0.isWhitespace }
    }

}

private struct ConcretePageLanguageHost: View {
    let model: DayPerkModel
    let page: PreferencePage
    @ObservedObject private var language = LocalizationManager.shared
    @StateObject private var cache = PreferencesPageCache()
    var body: some View {
        ZStack {
            PreferencesPageLifetime(cache: cache).frame(width: 0, height: 0)
            PreferencesPageHost(page: page, cache: cache) { page in
                switch page {
                case .linking: AnyView(WorkLinkingView(config: .constant(model.configuration)))
                case .today: AnyView(WorkDataCorrectionView(model: model))
                default: AnyView(DataTransferView(model: model))
                }
            }
        }.environment(\.locale, language.currentLocale)
    }
}

@MainActor private final class ShortcutLanguageDraft: ObservableObject {
    @Published var values = [GlobalShortcutBinding(name: "未保存的快捷键草稿")]
}

private struct ShortcutLanguageHost: View {
    let controller: GlobalShortcutController
    @ObservedObject var draft: ShortcutLanguageDraft
    @ObservedObject private var language = LocalizationManager.shared
    @StateObject private var cache = PreferencesPageCache()
    var body: some View {
        ZStack {
            PreferencesPageLifetime(cache: cache).frame(width: 0, height: 0)
            PreferencesPageHost(page: .display, cache: cache) { _ in
                AnyView(GlobalShortcutSettingsView(controller: controller, draft: $draft.values))
            }
        }.environment(\.locale, language.currentLocale)
    }
}
