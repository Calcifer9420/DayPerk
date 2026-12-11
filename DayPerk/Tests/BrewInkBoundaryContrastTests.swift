import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewInkBoundaryContrastTests {
    @Test func scheduleRowsAndActiveInputAccentsDoNotAddNestedRectangles() throws {
        let palette = BrewVisualStyle.ink.palette()
        let views = [AnyView(BrewScheduleRowSurface()), AnyView(BrewScheduleRowSurface(field: true)),
            AnyView(BrewFormFieldAccent(style: .ink, palette: palette, active: true))]
        for view in views {
            let renderer = ImageRenderer(content: view.frame(width: 320, height: 32)
                .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette))
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var visible = 0
            for y in 0 ..< bitmap.pixelsHigh {
                for x in 0 ..< bitmap.pixelsWide where try #require(bitmap.colorAt(x: x, y: y)).alphaComponent > 0.01 { visible += 1 }
            }
            #expect(visible == 0)
        }
    }

    @Test func inkCardsAndIdleInputsHaveReadableContoursWithoutCoveringThePage() throws {
        let palette = BrewVisualStyle.ink.palette()
        let card = try render(BrewSurface(appearance: .shared).frame(width: 320, height: 120))
        let field = try render(BrewFieldSurface().frame(width: 180, height: 32))
        let cardContrast = try edgeContrast(card, width: 320)
        let fieldContrast = try edgeContrast(field, width: 180)
        #expect(cardContrast >= 3, Comment(rawValue: "水墨卡片轮廓对比度：\(cardContrast)"))
        #expect(fieldContrast >= 3, Comment(rawValue: "水墨输入框轮廓对比度：\(fieldContrast)"))
        let dark = try render(BrewSurface(appearance: .shared).frame(width: 320, height: 120), backdrop: .black)
        let light = try render(BrewSurface(appearance: .shared).frame(width: 320, height: 120), backdrop: .white)
        let lightPaper = try #require(light.colorAt(x: 340, y: 140)?.usingColorSpace(.sRGB))
        let darkPaper = try #require(dark.colorAt(x: 340, y: 140)?.usingColorSpace(.sRGB))
        let transmission = abs(lightPaper.redComponent - darkPaper.redComponent)
        #expect(transmission > 0.06 && transmission < 0.4)
        try save(card, "card-boundary")
        try save(field, "input-boundary")
        print("水墨边界 cardContrast=\(cardContrast) fieldContrast=\(fieldContrast) backdropTransmission=\(transmission)")
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.ink-boundary-contrast"))
    func realSalaryFormAndPreviewKeepCardsFieldsAndUncheckedOptionsReadable() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        let style = AppearanceSettings.shared.style
        LocalizationManager.shared.setLanguage(.chinese)
        AppearanceSettings.shared.selectStyle(.ink)
        UserDataStore.shared.set(Data("[]".utf8), forKey: "dayperkLeaveRequestsV1")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        var rhythm = WorkRhythm()
        rhythm.daySchedules = [WorkPlan.dayKey(Date(), calendar: calendar): DayWorkSchedule(breakMode: .timeRanges,
            breaks: [WorkBreak(startMinute: 720, endMinute: 780)])]
        UserDataStore.shared.set(try JSONEncoder().encode(rhythm), forKey: "dayperkWorkRhythm")
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true, goalNotifications: InkBoundaryNotifications())
        model.access.dataDidUnlock = nil
        model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            LocalizationManager.shared.setLanguage(language)
            AppearanceSettings.shared.selectStyle(style)
            try? UserDataStore.shared.replace(with: saved)
            AppearanceSettings.shared.reloadFromStorage()
            HoverHelpButton.closeActive()
        }
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        try await Task.sleep(for: .milliseconds(100))
        let configured = UserDataStore.shared.dictionaryRepresentation()
        let actual = try await native(DayPerkPreferencesView(model: model), size: CGSize(width: 980, height: 820), name: "actual-salary-top")
        defer { close(actual.1) }
        let scroll = try #require(descendants(actual.0).compactMap { $0 as? NSScrollView }.filter { $0.bounds.width > 500 }.max { ($0.documentView?.bounds.height ?? 0) < ($1.documentView?.bounds.height ?? 0) })
        let document = try #require(scroll.documentView)
        for offset in [220.0, 420.0] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: min(offset, max(0, document.bounds.height - scroll.contentView.bounds.height))))
            scroll.reflectScrolledClipView(scroll.contentView)
            actual.0.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            let image = try bitmap(actual.0)
            try save(image, "actual-salary-" + String(Int(offset)))
            if offset == 220 {
                var contourPixels = 0
                let scale = Double(image.pixelsWide) / 980
                for y in Int(340 * scale) ..< Int(420 * scale) {
                    for x in Int(922 * scale) ..< Int(927 * scale) where try pixelLuminance(image, x: x, y: y) < 0.32 { contourPixels += 1 }
                }
                #expect(contourPixels > Int(40 * scale), Comment(rawValue: "实际Form月收入卡片轮廓像素：\(contourPixels)"))
            }
        }
        #expect(!descendants(actual.0).compactMap { $0 as? NSTextField }.filter(\.isEditable).isEmpty)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let preview = try await native(BrewStylePreviewView(style: .ink), size: CGSize(width: 900, height: 740), name: "preview-salary-" + appearance.rawValue, appearance: appearance)
            close(preview.1)
        }
        let work = try await native(DayPerkPreferencesView(model: model, initialPage: .work), size: CGSize(width: 980, height: 820), name: "actual-work-top")
        defer { close(work.1) }
        let workScroll = try #require(descendants(work.0).compactMap { $0 as? NSScrollView }.filter { $0.bounds.width > 500 }.max { ($0.documentView?.bounds.height ?? 0) < ($1.documentView?.bounds.height ?? 0) })
        let workDocument = try #require(workScroll.documentView)
        for offset in [620.0, 1060.0] {
            workScroll.contentView.scroll(to: CGPoint(x: 0, y: min(offset, max(0, workDocument.bounds.height - workScroll.contentView.bounds.height))))
            workScroll.reflectScrolledClipView(workScroll.contentView)
            work.0.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            try save(try bitmap(work.0), "actual-work-" + String(Int(offset)))
        }
        let workPreview = try await native(BrewStylePreviewView(style: .ink, page: .work), size: CGSize(width: 900, height: 740), name: "preview-work")
        close(workPreview.1)
        #expect(actual.0.frame.size == CGSize(width: 980, height: 820))
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: configured))
    }

    private func render<V: View>(_ view: V, backdrop: Color = .white) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light).padding(12).background(backdrop))
        renderer.scale = 2
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func edgeContrast(_ bitmap: NSBitmapImageRep, width: Int) throws -> Double {
        var values: [Double] = []
        for x in stride(from: 32, to: width - 8, by: 4) {
            var edge = 1.0
            for y in 22 ... 31 { edge = min(edge, try pixelLuminance(bitmap, x: x * 2, y: y)) }
            let paper = try luminance(bitmap, x: x, y: 23)
            values.append((paper + 0.05) / (edge + 0.05))
        }
        return values.sorted()[values.count / 2]
    }

    private func luminance(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> Double {
        try pixelLuminance(bitmap, x: x * 2, y: y * 2)
    }

    private func pixelLuminance(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> Double {
        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }

    private func native<V: View>(_ view: V, size: CGSize, name: String, appearance: NSAppearance.Name = .aqua) async throws -> (NSHostingView<V>, NSWindow) {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []; host.safeAreaRegions = []; host.appearance = NSAppearance(named: appearance)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.title = "水墨边界隔离检查"; window.contentView = host
        window.appearance = NSAppearance(named: appearance); window.orderFront(nil)
        host.frame = CGRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        try save(try bitmap(host), name)
        #expect(host.frame.size == size)
        return (host, window)
    }

    private func bitmap(_ host: NSView) throws -> NSBitmapImageRep {
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let result = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: result)
        return result
    }

    private func close(_ window: NSWindow) { window.orderOut(nil); window.contentView = nil; window.close() }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
    private func save(_ bitmap: NSBitmapImageRep, _ name: String) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkInkBoundaryReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
    }
}

private struct InkBoundaryNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}
