import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct BrewStylePreviewHighlightTests {
    @Test func everyStyleHasThreeDistinctHighlightsInSevenLanguages() throws {
        let keys = BrewVisualStyle.allCases.flatMap { style in
            BrewStylePreviewHighlightArea.allCases.map { style.previewHighlightKey($0) }
        }
        #expect(keys.count == 39 && Set(keys).count == keys.count)
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let value = bundle.localizedString(forKey: key, value: "missing-highlight", table: "Localizable")
                #expect(value != key && value != "missing-highlight" && !value.isEmpty,
                    Comment(rawValue: language.rawValue + ": " + key))
            }
        }
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeHighlightHeadersKeepTheOriginalFrameInLongLanguages() async throws {
        let manager = LocalizationManager.shared, savedLanguage = LocalizationManager.shared.currentLanguage
        let storedLanguage = UserDataStore.shared.object(forKey: "appLanguage")
        let savedStyle = AppearanceSettings.shared.style
        defer {
            manager.setLanguage(savedLanguage)
            UserDataStore.shared.set(storedLanguage, forKey: "appLanguage")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewHighlightsReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let samples: [(BrewVisualStyle, AppLanguage, BrewStylePreviewSurface)] = [
            (.porcelain, .chinese, .window), (.porcelain, .chinese, .panel),
            (.gothic, .german, .window), (.artDeco, .french, .panel)
        ]
        for (style, language, surface) in samples {
            manager.setLanguage(language)
            try await render(style: style, surface: surface, width: 900,
                to: directory.appendingPathComponent(style.rawValue + "-" + surface.rawValue + "-" + language.rawValue + ".png"))
        }
        #expect(AppearanceSettings.shared.style == savedStyle)
        print("关键词预览受控原生渲染4张：" + directory.path)
    }

    @MainActor private func render(style: BrewVisualStyle, surface: BrewStylePreviewSurface, width: CGFloat, to url: URL) async throws {
        let size = CGSize(width: width, height: 740)
        let host = NSHostingView(rootView: BrewStylePreviewView(style: style, surface: surface, page: .statistics))
        #expect(host.fittingSize == size)
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.close() }
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(160))
        host.layoutSubtreeIfNeeded()
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        #expect(image.pixelsWide == Int(width * window.backingScaleFactor))
        #expect(image.pixelsHigh == Int(size.height * window.backingScaleFactor))
        try #require(image.representation(using: .png, properties: [:])).write(to: url)
    }
}
