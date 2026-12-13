import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewSidebarMaterialTests {
    @Test func everySidebarSoftensItsBackdropWithoutHidingIt() async throws {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        var evidence: [[String: Any]] = []
        for style in BrewVisualStyle.allCases {
            let surface = BrewSidebarSurface(style: style, palette: style.palette())
            let black = try await render(surface.background(.black), size: CGSize(width: 164, height: 140))
            let white = try await render(surface.background(.white), size: CGSize(width: 164, height: 140))
            let difference = try distance(black, white)
            if reduced { #expect(difference < 1, Comment(rawValue: style.rawValue)) }
            else { #expect(difference > 12 && difference < 150, Comment(rawValue: style.rawValue)) }
            evidence.append(["style": style.rawValue, "meanRGBBackdropDifference": difference])
        }
        let custom = BrewVisualStyle.custom.palette()
        let weak = try await transmission(BrewSidebarSurface(style: .custom, palette: custom, opacity: 0.35))
        let strong = try await transmission(BrewSidebarSurface(style: .custom, palette: custom, opacity: 0.85))
        if !reduced { #expect(weak > strong * 2) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["systemReducesTransparency": reduced, "styles": evidence],
            options: [.prettyPrinted, .sortedKeys]).write(to: directory.appendingPathComponent("sidebar-transmission.json"))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func allBuiltInNativePreviewsKeepTheirSizeAndShowAQuietSidebar() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let manager = LocalizationManager.shared, savedLanguage = manager.currentLanguage
        let savedValue = UserDataStore.shared.object(forKey: "appLanguage")
        defer { manager.setLanguage(savedLanguage); UserDataStore.shared.set(savedValue, forKey: "appLanguage") }
        manager.setLanguage(.chinese)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in [BrewVisualStyle.western, .cubism, .anime, .ink, .gothic, .ukiyoe, .postImpressionism, .artDeco, .porcelain, .persian, .cyberpunk, .bauhaus] {
            await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(style) }.value
            let image = try await render(BrewStylePreviewView(style: style), size: CGSize(width: 900, height: 740))
            try #require(image.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent(style.rawValue + "-sidebar-preview.png"))
        }
        manager.setLanguage(savedLanguage); UserDataStore.shared.set(savedValue, forKey: "appLanguage")
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("主题侧栏透底与导航阅读原生图：" + directory.path)
    }

    private var directory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSidebarMaterialReview")
    }

    private func transmission<Content: View>(_ surface: Content) async throws -> Double {
        let black = try await render(surface.background(.black), size: CGSize(width: 164, height: 140))
        let white = try await render(surface.background(.white), size: CGSize(width: 164, height: 140))
        return try distance(black, white)
    }

    private func distance(_ first: NSBitmapImageRep, _ second: NSBitmapImageRep) throws -> Double {
        #expect(first.pixelsWide == second.pixelsWide && first.pixelsHigh == second.pixelsHigh)
        var total = 0.0, count = 0
        for y in stride(from: 12, to: first.pixelsHigh - 12, by: 12) {
            for x in stride(from: 12, to: first.pixelsWide - 12, by: 12) {
                let a = try #require(first.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                let b = try #require(second.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                total += abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent)
                count += 3
            }
        }
        return total * 255 / Double(count)
    }

    private func render<Content: View>(_ view: Content, size: CGSize) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.safeAreaRegions = []
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.backgroundColor = .clear; window.isOpaque = false
        window.contentView = host; window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(size.width > 200 ? 300 : 60))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        #expect(host.frame.size == size && host.bounds.size == size)
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }
}
