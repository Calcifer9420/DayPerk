import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct PreferencesSidebarLayoutTests {
    @Test func compactSidebarKeepsLocalizedTitlesWithinTwoLines() throws {
        let width = PreferencesWindowLayout.sidebarWidth - 20
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        for language in AppLanguage.allCases where language != .system {
            for page in PreferencePage.allCases {
                let title = LocalizationManager.shared.string(for: page.rawValue, language: language.rawValue)
                let textHeight = NSAttributedString(string: title, attributes: [.font: font])
                    .boundingRect(with: CGSize(width: width - 40, height: 1000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height
                let view = NSHostingView(rootView: PreferenceSidebarLabel(title: title, icon: page.icon)
                    .font(.system(size: NSFont.systemFontSize)).frame(width: width))
                let size = view.fittingSize
                #expect(size.width == width)
                #expect(size.height >= min(ceil(textHeight), lineHeight * 2) * 0.9 + 19, Comment(rawValue: language.rawValue + ": " + title))
                #expect(size.height <= lineHeight * 2 + 21, Comment(rawValue: language.rawValue + ": " + title))
            }
        }
        #expect(PreferencesWindowLayout.minimumSize.width - PreferencesWindowLayout.sidebarWidth >= 730)
    }

    @Test func actualPreviewUsesCompactSidebarInChineseEnglishAndGerman() async throws {
        let manager = LocalizationManager.shared
        let language = manager.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { manager.setLanguage(language); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSidebarReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for language in [AppLanguage.chinese, .english, .german] {
            manager.setLanguage(language)
            let host = NSHostingView(rootView: BrewStylePreviewView(style: .custom))
            host.sizingOptions = []; host.wantsLayer = true
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 900, height: 740),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.close() }
            window.contentView = host
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            #expect(host.frame.width == 900)
            let context = try #require(CGContext(data: nil, width: 1800, height: 1480, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: 0, y: 1480)
            context.scaleBy(x: 2, y: -2)
            try #require(host.layer).render(in: context)
            let image = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
            let sidebarRight = Int((24 + PreferencesWindowLayout.sidebarWidth) * 2)
            let sidebar = try #require(image.colorAt(x: sidebarRight - 3, y: 500)?.usingColorSpace(.sRGB))
            let content = try #require(image.colorAt(x: sidebarRight + 3, y: 500)?.usingColorSpace(.sRGB))
            #expect(abs(sidebar.redComponent - content.redComponent) > 0.005 || abs(sidebar.greenComponent - content.greenComponent) > 0.005)
            try #require(image.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent(language.rawValue + "-compact-preview.png"))
        }
    }
}
