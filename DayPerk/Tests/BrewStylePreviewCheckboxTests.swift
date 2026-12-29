import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewStylePreviewCheckboxTests {
    @Test func mockFormSavesAndDiscardsCheckboxChoicesWithoutChangingWorkState() {
        var session = BrewStylePreviewSession()
        #expect(!session.includeAnnualBonus && session.deductTax)
        #expect(session.ruleWeekdays == [2, 3, 4, 5, 6])
        session.includeAnnualBonus = true
        session.deductTax = false
        session.fieldValues["salary"] = "31000"
        session.saveForm()
        session.includeAnnualBonus = false
        session.deductTax = true
        session.fieldValues["salary"] = "34000"
        session.discardForm()
        #expect(session.includeAnnualBonus && !session.deductTax && session.fieldValues["salary"] == "31000")
        #expect(session.working && session.caffeine && !session.clockedOut)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func everyThemeAcceptsNativeCheckboxClicksOnlyInItsMockSession() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation(), savedStyle = AppearanceSettings.shared.style
        let directory = reviewDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in BrewVisualStyle.allCases {
            let model = PreviewCheckboxModel()
            let (host, window) = makeWindow(PreviewCheckboxHarness(model: model, style: style, earnings: false), size: CGSize(width: 640, height: 64))
            defer { close(host, window) }
            try await Task.sleep(for: .milliseconds(80))
            let on = try capture(host, to: directory.appendingPathComponent(style.rawValue + "-weekdays-on.png"))
            try await click(CGPoint(x: 20, y: 20), in: host, window: window)
            #expect(!model.session.ruleWeekdays.contains(2), Comment(rawValue: style.rawValue))
            let off = try capture(host, to: directory.appendingPathComponent(style.rawValue + "-weekdays-off.png"))
            #expect(on != off)
            try await click(CGPoint(x: 20, y: 20), in: host, window: window)
            #expect(model.session.ruleWeekdays.contains(2))
            #expect(!model.session.includeAnnualBonus && model.session.deductTax && model.session.working)
        }
        let model = PreviewCheckboxModel()
        let (host, window) = makeWindow(PreviewCheckboxHarness(model: model, style: .ukiyoe, earnings: true), size: CGSize(width: 640, height: 100))
        defer { close(host, window) }
        try await Task.sleep(for: .milliseconds(80))
        _ = try capture(host, to: directory.appendingPathComponent("earnings-before.png"))
        try await click(CGPoint(x: 620, y: 20), in: host, window: window)
        #expect(model.session.includeAnnualBonus && model.session.deductTax)
        try await click(CGPoint(x: 620, y: 68), in: host, window: window)
        #expect(model.session.includeAnnualBonus && !model.session.deductTax)
        _ = try capture(host, to: directory.appendingPathComponent("earnings-after.png"))
        #expect(AppearanceSettings.shared.style == savedStyle)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("13外观真实checkbox本地点击与状态截图：" + directory.path)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func hiddenPreviewBindingsChangeOnlyTheirMockFormAndRenderBothStates() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation(), savedStyle = AppearanceSettings.shared.style
        try FileManager.default.createDirectory(at: reviewDirectory, withIntermediateDirectories: true)
        for style in BrewVisualStyle.allCases {
            let model = PreviewCheckboxModel()
            let (host, window) = makeWindow(PreviewCheckboxHarness(model: model, style: style, earnings: false)
                .environment(\._accessibilityReduceMotion, true), size: CGSize(width: 640, height: 64))
            defer { close(host, window) }
            try await Task.sleep(for: .milliseconds(30))
            let on = try capture(host, to: reviewDirectory.appendingPathComponent(style.rawValue + "-binding-weekdays-on.png"))
            model.session.ruleWeekdays.remove(2)
            try await Task.sleep(for: .milliseconds(30))
            let off = try capture(host, to: reviewDirectory.appendingPathComponent(style.rawValue + "-binding-weekdays-off.png"))
            #expect(!model.session.ruleWeekdays.contains(2) && on != off)
            model.session.ruleWeekdays.insert(2)
            try await Task.sleep(for: .milliseconds(30))
            #expect(try capture(host, to: reviewDirectory.appendingPathComponent(style.rawValue + "-binding-weekdays-restored.png")) == on)
            #expect(!model.session.includeAnnualBonus && model.session.deductTax && model.session.working)
            #expect(!window.isVisible && !window.isKeyWindow)
        }
        #expect(AppearanceSettings.shared.style == savedStyle)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func defaultSalaryPreviewShowsRealEarningsBasisAtTheOriginalSize() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation(), language = LocalizationManager.shared.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { LocalizationManager.shared.setLanguage(language); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        LocalizationManager.shared.setLanguage(.chinese)
        try FileManager.default.createDirectory(at: reviewDirectory, withIntermediateDirectories: true)
        for style in [BrewVisualStyle.ukiyoe, .ink, .porcelain, .gothic, .anime, .artDeco, .cubism, .western] {
            await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(style) }.value
            let root = BrewStylePreviewView(style: style)
            let (host, window) = makeWindow(root, size: CGSize(width: 900, height: 740))
            defer { close(host, window) }
            try await Task.sleep(for: .milliseconds(350))
            host.layoutSubtreeIfNeeded()
            #expect(host.fittingSize == CGSize(width: 900, height: 740))
            _ = try capture(host, to: reviewDirectory.appendingPathComponent(style.rawValue + "-default-salary.png"))
        }
        let (host, window) = makeWindow(BrewStylePreviewView(style: .ukiyoe, page: .work), size: CGSize(width: 900, height: 740))
        defer { close(host, window) }
        try await Task.sleep(for: .milliseconds(200))
        _ = try capture(host, to: reviewDirectory.appendingPathComponent("ukiyoe-work.png"))
        LocalizationManager.shared.setLanguage(language)
        UserDataStore.shared.set(stored, forKey: "appLanguage")
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("收入依据首屏原生预览8主题与工作规则截图：" + reviewDirectory.path)
    }

    private var reviewDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewCheckboxReview")
    }

    private func makeWindow<Content: View>(_ content: Content, size: CGSize) -> (NSHostingView<Content>, NSWindow) {
        let host = NSHostingView(rootView: content)
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        #expect(!window.isVisible && !window.isKeyWindow)
        host.layoutSubtreeIfNeeded()
        return (host, window)
    }

    private func close<Content: View>(_ host: NSHostingView<Content>, _ window: NSWindow) {
        window.orderOut(nil); window.contentView = nil; window.close()
    }

    private func click<Content: View>(_ point: CGPoint, in host: NSHostingView<Content>, window: NSWindow) async throws {
        let point = CGPoint(x: point.x, y: host.isFlipped ? point.y : host.bounds.height - point.y)
        let location = host.convert(point, to: nil)
        for (type, pressure) in [(NSEvent.EventType.leftMouseDown, Float(1)), (.leftMouseUp, Float(0))] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: pressure))
            #expect(!window.isVisible && !window.isKeyWindow)
            window.sendEvent(event)
            #expect(!window.isVisible && !window.isKeyWindow)
        }
        try await Task.sleep(for: .milliseconds(420))
        host.layoutSubtreeIfNeeded()
    }

    private func capture<Content: View>(_ host: NSHostingView<Content>, to url: URL) throws -> Data {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: url)
        return data
    }
}

@MainActor private final class PreviewCheckboxModel: ObservableObject {
    @Published var session = BrewStylePreviewSession()
}

private struct PreviewCheckboxHarness: View {
    @ObservedObject var model: PreviewCheckboxModel
    let style: BrewVisualStyle
    let earnings: Bool
    var body: some View {
        Group {
            if earnings { BrewStylePreviewEarningsBasis(session: $model.session) }
            else { BrewStylePreviewWeekdays(weekdays: $model.session.ruleWeekdays, calendar: BrewStylePreviewSession.calendar) }
        }
        .padding(12).frame(width: 640, height: earnings ? 100 : 64, alignment: .topLeading)
        .background(style.palette().canvas).fontDesign(style.skin.fontDesign)
        .environment(\.brewVisualStyleOverride, style)
        .environment(\.brewPaletteOverride, style.palette())
    }
}
