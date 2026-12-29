import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct CalendarAndShortcutDisclosureTests {
    @Test func calendarMonthBoundsAndLabelsUseWorkTimeZone() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 14 * 3600))
        let first = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28)))
        let last = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))
        let bounds = first ... last
        #expect(!HolidayCalendarView.canShowAdjacentMonth(-1, from: first, bounds: bounds, calendar: calendar))
        #expect(HolidayCalendarView.canShowAdjacentMonth(1, from: first, bounds: bounds, calendar: calendar))
        #expect(HolidayCalendarView.canShowAdjacentMonth(-1, from: last, bounds: bounds, calendar: calendar))
        #expect(!HolidayCalendarView.canShowAdjacentMonth(1, from: last, bounds: bounds, calendar: calendar))
        #expect(HolidayCalendarView.canShowAdjacentMonth(1, from: last, bounds: nil, calendar: calendar))
        let locale = Locale(identifier: "en_US")
        #expect(HolidayCalendarView.dateLabel(last, calendar: calendar, locale: locale, monthOnly: true).contains("January"))
        #expect(HolidayCalendarView.dateLabel(last, calendar: calendar, locale: locale).contains("2027"))
        let time = ScheduleTimeRange.time(.constant(945), calendar: calendar).wrappedValue
        #expect(calendar.component(.hour, from: time) == 15)
        #expect(calendar.component(.minute, from: time) == 45)
    }

    @Test func calendarAccessibilityAnnouncesEachStatusOnceAndKeepsShift() {
        let day = "2026-12-27"
        for kind in [CalendarDayKind.rest, .holiday, .makeup, .overtime] {
            #expect(HolidayCalendarView.dayLabel(day, kind: kind, detail: kind.title) == day + " " + kind.title)
        }
        let shift = "10:30–18:00"
        #expect(HolidayCalendarView.dayLabel(day, kind: .work, detail: shift) == day + " " + CalendarDayKind.work.title + " " + shift)
    }

    @Test func consecutiveBreaksStayWithinDayAndNightShifts() throws {
        for (start, end) in [(540, 1080), (1200, 240)] {
            var schedule = DayWorkSchedule(startMinute: start, endMinute: end, breakMode: .timeRanges)
            for _ in 0 ..< 4 {
                let next = try #require(AddBreakButton.suggestedBreak(in: schedule))
                schedule.breaks.append(next)
                try schedule.validate()
            }
            #expect(schedule.restMinutes == 120)
        }
        var short = DayWorkSchedule(startMinute: 1439, endMinute: 3, breakMode: .timeRanges)
        let next = try #require(AddBreakButton.suggestedBreak(in: short))
        short.breaks.append(next)
        try short.validate()
        #expect(short.referenceMinutes == 1)
        #expect(AddBreakButton.suggestedBreak(in: short) == nil)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func inkCalendarsKeepFutureLabelsReadableAndShareOneTheme() async throws {
        let language = LocalizationManager.shared, savedLanguage = LocalizationManager.shared.currentLanguage
        let storedLanguage = UserDataStore.shared.object(forKey: "appLanguage")
        defer { language.setLanguage(savedLanguage); UserDataStore.shared.set(storedLanguage, forKey: "appLanguage") }
        language.setLanguage(.chinese)
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let selected = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 4)))
        let lower = try #require(calendar.date(from: DateComponents(year: 1900, month: 1, day: 1)))
        let initial = AppearanceSettings.shared.style
        let overrides = ["2026-12-07": true, "2026-12-08": true]
        let leave = LeaveDay(morning: .paid, afternoon: .paid)
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        for restricted in [false, true] {
            let view = HolidayCalendarView(overrides: .constant(overrides), selectedDate: .constant(selected),
                overtimeDates: ["2026-12-07": 2], region: .custom, workCalendar: calendar,
                leaveDays: ["2026-12-08": leave], selectionBounds: restricted ? lower ... selected : nil, showsRefreshButton: false)
                .padding(20).frame(width: 680, height: 480)
                .background(BrewBackground(appearance: .shared))
                .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
                .environment(\.colorScheme, .dark).buttonStyle(BrewButtonStyle()).fontDesign(.serif)
            let (host, window) = makeWindow(view, size: CGSize(width: 680, height: 480))
            defer { close(host, window) }
            try await Task.sleep(for: .milliseconds(250))
            _ = try capture(host, name: restricted ? "ink-correction-calendar" : "ink-schedule-calendar")
        }
        for selectable in [true, false] {
            let label = HolidayCalendarDayContent(day: 7, label: "加班 2×", kind: .overtime,
                style: .ink, palette: BrewVisualStyle.ink.palette(), isSelectable: selectable)
                .frame(width: 90, height: 48).background(Color.white).environment(\.colorScheme, .dark)
            let (host, window) = makeWindow(label, size: CGSize(width: 90, height: 48))
            defer { close(host, window) }
            try await Task.sleep(for: .milliseconds(60))
            let bitmap = try capture(host, name: selectable ? "ink-day-available" : "ink-day-unavailable")
            let dark = (0 ..< bitmap.pixelsWide).reduce(0) { count, x in
                count + (0 ..< bitmap.pixelsHigh * 2 / 3).filter { y in
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                    return color.redComponent < 0.3 && color.greenComponent < 0.3 && color.blueComponent < 0.3
                }.count
            }
            #expect(dark > 25)
        }
        #expect(AppearanceSettings.shared.style == initial)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeShortcutCardsCollapseIndependentlyWithoutChangingDraftOrRegistrations() async throws {
        let language = LocalizationManager.shared, savedLanguage = LocalizationManager.shared.currentLanguage
        let storedLanguage = UserDataStore.shared.object(forKey: "appLanguage")
        defer { language.setLanguage(savedLanguage); UserDataStore.shared.set(storedLanguage, forKey: "appLanguage") }
        language.setLanguage(.chinese)
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let controller = GlobalShortcutController(defaults: defaults, registrar: DisclosureTestRegistrar())
        let registered = controller.bindings
        let model = DisclosureTestModel()
        let original = model.bindings
        let view = DisclosureTestHarness(controller: controller, model: model)
        let (host, window) = makeWindow(view, size: CGSize(width: 680, height: 820))
        defer { close(host, window) }
        try await Task.sleep(for: .milliseconds(180))
        let expanded = try capture(host, name: "ink-shortcuts-expanded")
        try await press("shortcut-record-" + original[0].id.uuidString, frames: model.frames, in: host, window: window)
        #expect(controller.isRecording)
        try await press("shortcut-disclosure-" + original[0].id.uuidString, frames: model.frames, in: host, window: window)
        #expect(!controller.isRecording)
        let collapsed = try capture(host, name: "ink-shortcuts-first-collapsed")
        #expect(expanded.representation(using: .png, properties: [:]) != collapsed.representation(using: .png, properties: [:]))
        #expect(expanded.pixelsWide == collapsed.pixelsWide && expanded.pixelsHigh == collapsed.pixelsHigh)
        try await press("shortcut-disclosure-" + original[0].id.uuidString, frames: model.frames, in: host, window: window)
        _ = try capture(host, name: "ink-shortcuts-reopened")
        print("原生日历和卡片本地点击截图：" + reviewDirectory.path)
        #expect(model.bindings == original && controller.bindings == registered && !controller.isRecording)
        for locale in AppLanguage.allCases where locale != .system {
            let path = try #require(Bundle.main.path(forResource: locale.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in ["shortcut.expand", "shortcut.collapse"] {
                #expect(bundle.localizedString(forKey: key, value: "missing", table: "Localizable") != "missing")
            }
        }
    }

    private var reviewDirectory: URL { FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCalendarDisclosureReview") }

    private func makeWindow<Content: View>(_ view: Content, size: CGSize) -> (NSHostingView<Content>, NSWindow) {
        let host = NSHostingView(rootView: view); host.sizingOptions = []; host.safeAreaRegions = []
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        return (host, window)
    }

    private func close<Content: View>(_ host: NSHostingView<Content>, _ window: NSWindow) {
        window.orderOut(nil); window.contentView = nil; window.close()
    }

    private func capture<Content: View>(_ host: NSHostingView<Content>, name: String) throws -> NSBitmapImageRep {
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try FileManager.default.createDirectory(at: reviewDirectory, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: reviewDirectory.appendingPathComponent(name + ".png"))
        return bitmap
    }

    private func press<Content: View>(_ identifier: String, frames: [String: CGRect], in host: NSHostingView<Content>, window: NSWindow) async throws {
        let frame = try #require(frames[identifier])
        let point = CGPoint(x: frame.midX, y: host.isFlipped ? frame.midY : host.bounds.height - frame.midY)
        let location = host.convert(point, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
            window.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(220))
        host.layoutSubtreeIfNeeded()
    }

}

@MainActor private final class DisclosureTestModel: ObservableObject {
    @Published var bindings = [GlobalShortcutBinding(name: "新快捷键", actions: [.workingOn]), GlobalShortcutBinding(name: "午休", actions: [.workingOff])]
    var frames: [String: CGRect] = [:]
}

private struct DisclosureTestHarness: View {
    let controller: GlobalShortcutController
    @ObservedObject var model: DisclosureTestModel
    var body: some View {
        GlobalShortcutSettingsView(controller: controller, draft: $model.bindings)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
            .scrollContentBackground(.hidden).background(BrewBackground(appearance: .shared))
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light).fontDesign(.serif)
            .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                GeometryReader { geometry in
                    let _ = { model.frames = anchors.mapValues { geometry[$0] } }()
                    Color.clear.allowsHitTesting(false)
                }
            }
    }
}

private final class DisclosureTestRegistrar: GlobalShortcutRegistering {
    func install(_ bindings: [GlobalShortcutBinding], trigger: @escaping (UUID) -> Void) -> [UUID: OSStatus] { [:] }
    func removeAll() {}
}
