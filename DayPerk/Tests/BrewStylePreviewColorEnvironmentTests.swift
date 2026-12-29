import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewStylePreviewColorEnvironmentTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func lightPreviewsKeepReadableTextInsideAnInheritedDarkForeground() async throws {
        for style in [BrewVisualStyle.ink, .ukiyoe, .bauhaus, .porcelain] {
            try await verify(style, outer: .dark, appearance: .darkAqua)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func darkPreviewsKeepReadableTextInsideAnInheritedLightForeground() async throws {
        for style in [BrewVisualStyle.gothic, .cyberpunk] {
            try await verify(style, outer: .light, appearance: .aqua)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func systemAppearanceDoesNotReplaceTheSelectedPreviewPalette() async throws {
        try await verify(.ink, outer: .light, appearance: .darkAqua)
        try await verify(.gothic, outer: .dark, appearance: .aqua)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativePreviewBackAndForwardSwitchingKeepsIndependentTextColors() async throws {
        let policy = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        defer { NSApp.setActivationPolicy(policy) }
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.english)
        defer { LocalizationManager.shared.setLanguage(language) }
        let content = BrewStylePreviewView(style: .ink)
            .foregroundStyle(Color.white).environment(\.colorScheme, .dark).preferredColorScheme(.dark)
        let host = NSHostingView(rootView: content)
        host.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(contentRect: CGRect(x: 120, y: 100, width: 900, height: 740),
            styleMask: .titled, backing: .buffered, defer: false)
        window.title = "预览颜色隔离检查（临时窗口）"
        window.isReleasedWhenClosed = false; window.contentView = host
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        defer {
            if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
            window.orderOut(nil); window.contentView = nil; window.close()
        }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        let sequence: [BrewVisualStyle] = [.ink, .gothic, .ukiyoe, .anime, .artDeco, .bauhaus, .porcelain,
            .bauhaus, .artDeco, .anime, .ukiyoe, .gothic, .ink]
        for (index, style) in sequence.enumerated() {
            if index > 0 {
                try await click(CGPoint(x: index <= 6 ? 809 : 761, y: 52), in: host, window: window)
            }
            for _ in 0 ..< 30 {
                let current = host
                current.layoutSubtreeIfNeeded(); current.displayIfNeeded()
                let candidate = try #require(current.bitmapImageRepForCachingDisplay(in: current.bounds))
                current.cacheDisplay(in: current.bounds, to: candidate)
                if try recognizedTitle(candidate).contains(style.title) { break }
                try await Task.sleep(for: .milliseconds(100))
            }
            try await Task.sleep(for: .milliseconds(300))
            let view = host
            view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
            let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: image)
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewColorEnvironmentReview")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try #require(image.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent("native-\(index)-" + style.rawValue + ".png"))
            let title = try recognizedTitle(image)
            #expect(title.contains(style.title), Comment(rawValue: "Expected " + style.title + "; got " + title))
            let textPixels = readablePixels(image, in: CGRect(x: 24, y: 24, width: 430, height: 38), light: style.palette().isDark)
            let regionPixels = 430 * 38 * image.pixelsWide * image.pixelsWide / (900 * 900)
            #expect(textPixels > 100 && textPixels < regionPixels / 2, Comment(rawValue: "native " + String(index) + " " + style.rawValue))
            #expect(window.contentLayoutRect.size == CGSize(width: 900, height: 740))
            print("原生预览颜色切换 \(index) \(style.rawValue) titlePixels=\(textPixels)")
        }
        LocalizationManager.shared.setLanguage(language)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: saved))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func pageHelpStaysBesideTheRealPageTitleAndUsesAnInteractiveThemedButton() async throws {
        #expect(PreferencePage.salary.helpKey == nil)
        #expect(PreferencePage.work.helpKey == nil)
        #expect(PreferencePage.linking.helpKey == nil)
        let host = NSHostingView(rootView: BrewStylePreviewView(style: .ink, page: .statistics))
        let window = NSWindow(contentRect: CGRect(x: 120, y: 100, width: 900, height: 740),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        let question = try #require(descendants(host).compactMap { $0 as? HoverHelpButton }.first {
            $0.explanation == L10n.text("ui.totals_use_daily_records_authentica.9faba690")
        })
        let frame = question.convert(question.bounds, to: host)
        #expect(frame.minX > 212 && frame.maxX < 620)
        #expect(question.anchorsToControl && question.preferredEdge == .maxX)
        question.performClick(nil)
        for _ in 0 ..< 30 {
            if NSApp.windows.contains(where: { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible }) { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        let help = try #require(NSApp.windows.first { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })
        #expect(help.appearance?.name == BrewVisualStyle.ink.palette().appKitAppearance?.name)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func originalGoalViewportStillContainsTheThreeActiveProgressBars() async throws {
        for style in [BrewVisualStyle.ink, .gothic, .porcelain] {
            let host = NSHostingView(rootView: BrewStylePreviewView(style: style, page: .goals))
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 900, height: 740),
                styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let scrolls = descendants(host).compactMap { $0 as? NSScrollView }
            #expect(scrolls.count == 1)
            let scroll = try #require(scrolls.first)
            let document = try #require(scroll.documentView)
            #expect(document.bounds.height <= scroll.contentView.bounds.height + 1)
            #expect(window.frame.size == CGSize(width: 900, height: 740))
        }
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }

    private func verify(_ style: BrewVisualStyle, outer: ColorScheme, appearance: NSAppearance.Name) async throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.english)
        defer { LocalizationManager.shared.setLanguage(language) }
        await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(style) }.value
        let view = BrewStylePreviewView(style: style)
            .environment(\.colorScheme, outer)
            .foregroundStyle(outer == .dark ? Color.white : Color.black)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.safeAreaRegions = []
        host.appearance = NSAppearance(named: appearance)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 900, height: 740),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 900, height: 740)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(120))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewColorEnvironmentReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(image.representation(using: .png, properties: [:]))
            .write(to: directory.appendingPathComponent(style.rawValue + "-outer-" + (outer == .dark ? "dark" : "light") + "-" + appearance.rawValue + ".png"))
        let regions: [(String, CGRect)] = [
            ("title", CGRect(x: 24, y: 24, width: 430, height: 38)),
            ("sidebar", CGRect(x: 80, y: 232, width: 95, height: 35)),
            ("body", CGRect(x: 224, y: 435, width: 140, height: 30)),
            ("checkbox-label", CGRect(x: 224, y: 284, width: 145, height: 25)),
            ("input-value", CGRect(x: 730, y: 437, width: 90, height: 25))
        ]
        for (name, rect) in regions {
            let pixels = readablePixels(image, in: rect, light: style.palette().isDark)
            print("预览颜色隔离 \(style.rawValue) outer=\(outer) \(name)Pixels=\(pixels)")
            #expect(pixels > 100, Comment(rawValue: style.rawValue + "/" + name + " must contrast with its own background"))
        }
        #expect(host.frame.size == CGSize(width: 900, height: 740))
    }

    private func readablePixels(_ image: NSBitmapImageRep, in rect: CGRect, light: Bool) -> Int {
        let scale = CGFloat(image.pixelsWide) / 900
        let bounds = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale).integral
        var result = 0
        for y in Int(bounds.minY) ..< min(image.pixelsHigh, Int(bounds.maxY)) {
            for x in Int(bounds.minX) ..< min(image.pixelsWide, Int(bounds.maxX)) {
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let luminance = color.redComponent * 0.2126 + color.greenComponent * 0.7152 + color.blueComponent * 0.0722
                if light ? luminance > 0.72 : luminance < 0.36 { result += 1 }
            }
        }
        return result
    }

    private func recognizedTitle(_ image: NSBitmapImageRep) throws -> String {
        let cgImage = try #require(image.cgImage)
        let scale = CGFloat(image.pixelsWide) / 900
        let cropped = try #require(cgImage.cropping(to: CGRect(x: 24 * scale, y: 24 * scale, width: 430 * scale, height: 38 * scale)))
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: cropped, options: [:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    private func click(_ point: CGPoint, in view: NSView, window: NSWindow) async throws {
        window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
        for _ in 0 ..< 30 {
            if NSApp.isActive && window.isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(NSApp.isActive && window.isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier, "隔离测试窗口需要成为前台后才能发送鼠标事件")
        let local = CGPoint(x: point.x, y: view.isFlipped ? point.y : view.bounds.height - point.y)
        let location = view.convert(local, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            NSApp.postEvent(event, atStart: false)
            if type == .leftMouseDown { try await Task.sleep(for: .milliseconds(60)) }
        }
        try await Task.sleep(for: .milliseconds(100))
    }
}
