import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewInkScheduleReadabilityTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func actualShiftBreakAndMultiplierFieldsKeepTheirDimensionsAndNativeEditing() async throws {
        await Task.detached { BrewStyleArtworkPreparation.prepare(.ink) }.value
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        for outer in [ColorScheme.dark, .light] {
            let state = InkScheduleFixtureState()
            let host = NSHostingView(rootView: InkScheduleFixture(state: state)
                .environment(\.colorScheme, outer).foregroundStyle(outer == .dark ? Color.white : Color.black))
            host.sizingOptions = []; host.safeAreaRegions = []
            host.appearance = NSAppearance(named: outer == .dark ? .darkAqua : .aqua)
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 980, height: 820),
                styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            host.frame = CGRect(x: 0, y: 0, width: 980, height: 820)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let fields = descendants(host).compactMap { $0 as? NSDatePicker }
            #expect(fields.count == 4)
            let before = fields.map { $0.convert($0.bounds, to: host) }
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkInkScheduleReadabilityReview")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("schedule-outer-" + (outer == .dark ? "dark" : "light") + ".png"))
            let first = try #require(fields.first)
            first.dateValue = InkScheduleFixture.calendar.date(bySettingHour: 10, minute: 15, second: 0, of: first.dateValue)!
            first.sendAction(first.action, to: first.target)
            try await Task.sleep(for: .milliseconds(60))
            #expect(state.schedule.startMinute == 615)
            #expect(state.schedule.endMinute == 1080 && state.schedule.breaks.first?.startMinute == 720)
            #expect(fields.map { $0.convert($0.bounds, to: host) } == before)
            #expect(host.frame.size == CGSize(width: 980, height: 820))
            print("水墨真实时间控件 outer=\(outer) count=\(fields.count) frames=\(before)")
        }
        LocalizationManager.shared.setLanguage(language)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: saved))
    }

    @Test func scheduleBoundariesBelongOnlyToInkAndDoNotChangeTheControlRect() throws {
        for style in BrewVisualStyle.allCases {
            for field in [false, true] {
                let renderer = ImageRenderer(content: BrewScheduleRowSurface(field: field)
                    .frame(width: 400, height: 28).padding(8).background(Color.clear)
                    .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette()))
                renderer.scale = 2
                let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
                #expect(bitmap.pixelsWide == 832 && bitmap.pixelsHigh == 88)
                var borderAlpha = 0.0
                for y in 0 ..< 22 {
                    for x in 100 ..< 700 { borderAlpha = max(borderAlpha, try #require(bitmap.colorAt(x: x, y: y)).alphaComponent) }
                }
                #expect(style == .ink ? borderAlpha > 0.25 : borderAlpha == 0)
            }
        }
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
}

@MainActor private final class InkScheduleFixtureState: ObservableObject {
    @Published var schedule = DayWorkSchedule(breakMode: .timeRanges, breaks: [WorkBreak(startMinute: 720, endMinute: 780)])
    @Published var multiplier = "2"
}

private struct InkScheduleFixture: View {
    @ObservedObject var state: InkScheduleFixtureState
    static let calendar: Calendar = { var value = Calendar(identifier: .gregorian); value.timeZone = TimeZone(secondsFromGMT: 0)!; return value }()
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.text("schedule.title")).font(.title2.weight(.semibold)).padding(24)
            Form {
                Section {
                    LabeledContent("所选日期", value: "2026年12月6日")
                    LabeledContent(L10n.text("ui.multiplier.205f1483")) {
                        OvertimeMultiplierField(text: $state.multiplier, locale: Locale(identifier: "zh_CN"))
                    }
                    DayWorkScheduleFields(schedule: $state.schedule, calendar: Self.calendar)
                } header: { Text("所选日班次与休息时段") }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
        }.frame(width: 980, height: 820)
            .background(BrewBackground(appearance: .shared))
            .environment(\.brewVisualStyleOverride, BrewVisualStyle.ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light).environment(\.locale, Locale(identifier: "zh_CN"))
            .environment(\.calendar, Self.calendar).environment(\.timeZone, Self.calendar.timeZone)
            .foregroundStyle(Color.primary).fontDesign(.serif)
            .textFieldStyle(BrewTextFieldStyle()).buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle())
    }
}
