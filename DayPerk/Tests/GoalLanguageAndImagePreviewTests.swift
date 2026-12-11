import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
struct GoalLanguageAndImagePreviewTests {
    @Test func mountedActiveBadgeFollowsLanguageChangesWithoutReopeningThePage() async throws {
        let language = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        defer { language.setLanguage(previous) }
        language.setLanguage(.chinese)
        let host = NSHostingView(rootView: RewardGoalStatusBadge(state: .active).frame(width: 240, height: 50).background(Color.white))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 240, height: 50),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
        let chinese = try snapshot(host)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGoalLanguage")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for locale in [AppLanguage.english, .french, .german, .japanese, .korean, .traditionalChinese] {
            language.setLanguage(locale)
            try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
            let rendered = try snapshot(host)
            #expect(rendered != chinese)
            try rendered.write(to: directory.appendingPathComponent(locale.rawValue + ".png"))
        }
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @Test func imagePreviewFitsTheWholeImageAndZoomKeepsItsAspectRatioAndOriginalBytes() throws {
        for size in [CGSize(width: 1600, height: 500), CGSize(width: 1600, height: 4000)] {
            let image = NSImage(size: size)
            image.lockFocus(); NSColor.white.setFill(); NSRect(origin: .zero, size: size).fill(); image.unlockFocus()
            let tiff = try #require(image.tiffRepresentation)
            let bitmap = try #require(NSBitmapImageRep(data: tiff))
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            let preview = try ReportChartPreviewImage(data: data, filename: "report.png")
            let viewport = CGSize(width: 960, height: 600), fitted = preview.fittedSize(in: viewport)
            #expect(fitted.width <= viewport.width && fitted.height <= viewport.height)
            #expect(abs(fitted.width / fitted.height - size.width / size.height) < 0.001)
            let enlarged = preview.fittedSize(in: viewport, zoom: 2)
            #expect(enlarged.width == fitted.width * 2 && enlarged.height == fitted.height * 2)
            #expect(preview.data == data)
        }
        #expect(throws: (any Error).self) { try ReportChartPreviewImage(data: Data([1, 2]), filename: "invalid.png") }
    }

    private func snapshot<V: View>(_ host: NSHostingView<V>) throws -> Data {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

}
