import Foundation
import Testing
import SwiftUI
import AppKit
@testable import DayPerk

@MainActor @Suite(.serialized)
struct WorkAllocationTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return value
    }

    private func date(_ day: Int, _ hour: Int = 9, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 5, day: day, hour: hour, minute: minute))!
    }

    private func sample() -> WorkAllocation {
        var sample = WorkAllocation(through: .distantPast)
        sample.include([WorkStatusSegment(statusID: "work", start: date(1), end: date(1, 10)),
                        WorkStatusSegment(statusID: "focus", start: date(1, 10), end: date(1, 11)),
                        WorkStatusSegment(statusID: "work", start: date(1, 11), end: date(1, 12))],
                       until: date(1, 12), seconds: 11_400)
        return sample
    }

    @Test func activityMenusKeepSwatchesAndAlignDurationsAcrossSkins() throws {
        guard #available(macOS 14.4, *) else { return }
        let options = [WorkStatusDefinition(id: "a", name: "Work", colorHex: "FA3030"),
                       WorkStatusDefinition(id: "b", name: "日常工作", colorHex: "30FA30"),
                       WorkStatusDefinition(id: "c", name: String(repeating: "M", count: 80), colorHex: "3030FA")]
        let choices = WorkAllocationChoices(options: options, totals: ["a": 2_400, "c": 360_061], selectedID: "b") { _ in }
        let menu = NSHostingMenu(rootView: choices)
        let expected = ["00:40:00", "00:00:00", "100:01:01"]
        try #require(menu.items.count == options.count)
        for style in BrewVisualStyle.presets {
            BrewNativeMenuTheme.apply(menu, style: style, palette: style.palette())
            let rows = try menu.items.map { try #require($0.view as? BrewMenuRowView) }
            #expect(Set(rows.map(\.columnWidth)).count == 1)
            let digits = BrewMenuRowView.durationFont(BrewNativeMenuTheme.font(for: rows[0].theme))
            #expect(rows[0].columnWidth == ceil((expected[2] as NSString).size(withAttributes: [.font: digits]).width))
            for (i, item) in menu.items.enumerated() {
                let fields = try #require(BrewMenuRowView.columns(item))
                #expect(fields.duration as String == expected[i])
                #expect(fields.name as String == options[i].title)
                #expect(item.image?.isTemplate == false)
                #expect(rows[i].accessibilityLabel()?.contains(options[i].title) == true)
            }
        }
        let plain = NSMenuItem(title: "Work", action: nil, keyEquivalent: "")
        plain.image = options[0].menuSwatch(selected: false)
        #expect(BrewMenuRowView.columns(plain) == nil)
    }

    @Test func previewAllocationIsLocalToOneSession() throws {
        var session = BrewStylePreviewSession()
        let original = session.allocation
        #expect(session.recorded == 19_200)
        #expect(session.today.earned == 520 && session.monthlyValue == 13_140)
        #expect(session.yuan(session.today.earned) == "¥520.00")
        let context = try #require(session.allocationContext(for: 21_000))
        var transfer = try #require(context.initialTransfer)
        #expect(transfer.from == "focus" && transfer.to == "work" && !transfer.hasChange)
        transfer.setChange(1800)
        session.correcting = true
        try session.saveCorrection(21_000, draft: transfer)
        #expect(!session.correcting)
        #expect(session.recorded == 21_000 && session.today.earned == 568.75)
        #expect(session.monthlyValue == 13_188.75)
        #expect(session.allocation.totals["focus"] == 4800 && session.allocation.totals["work"] == 4200)
        #expect(session.statusTotals.first { $0.id == "work" }?.seconds == 4200)
        #expect(session.statusTotals.first { $0.id == "rest" }?.seconds == 1200)
        #expect(session.statusTotals.filter { $0.definition.isWorking }.reduce(0) { $0 + $1.seconds } == session.recorded)
        try session.saveCorrection(19_200, draft: .init())
        #expect(session.recorded == 19_200)
        #expect(BrewStylePreviewSession().allocation == original)
        #expect(BrewStylePreviewSession().recorded == 19_200)
    }

    @Test func previewStatusPickerTracksWorkAndRestWithoutChangingTime() throws {
        var session = BrewStylePreviewSession()
        let before = session.allocation
        #expect(session.statuses.enabled && session.statuses.selectedID == "focus")
        for status in session.statuses.available {
            session.selectStatus(status.id)
            #expect(session.statuses.selectedID == status.id)
            #expect(session.working == status.isWorking)
            #expect(!session.clockedOut && session.allocation == before)
        }
        session.setWorking(true)
        #expect(session.statuses.selectedID == "work")
        session.setWorking(false)
        #expect(session.statuses.selectedID == "rest")
        session.clockOut()
        session.selectStatus("focus")
        #expect(!session.clockedOut && session.working)
        session.statuses.enabled = false
        #expect(session.allocationContext(for: session.recorded) == nil)
    }

    @Test func previewClockOpensCorrectionWithinPanel() {
        #expect(BrewStylePreviewSurface.allCases == [.window, .panel])
        var session = BrewStylePreviewSession()
        let binding = Binding(get: { session }, set: { session = $0 })
        let panel = BrewStylePreviewPanel(style: .ink, session: binding)
        #expect(!session.correcting)
        panel.toolbar.correctTime()
        #expect(session.correcting)
        #expect(panel.toolbar.status != nil)
        #expect(session.allocationContext(for: session.recorded)?.initialTransfer != nil)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func previewHidesDirectionAtZeroAndShowsEitherDirectionForTransfers() async throws {
        var session = BrewStylePreviewSession()
        let context = try #require(session.allocationContext(for: session.recorded))
        func render(_ amount: String, reverse: Bool, name: String) async throws -> Data {
            var draft = try #require(context.initialTransfer)
            draft.amount = amount
            draft.reverse = reverse
            let editor = WorkAllocationEditor(context: context, draft: .constant(draft))
                .padding(16).frame(width: 374, height: 165).background(BrewVisualStyle.cyberpunk.palette().canvas)
                .environment(\.brewVisualStyleOverride, .cyberpunk)
                .environment(\.brewPaletteOverride, BrewVisualStyle.cyberpunk.palette())
                .environment(\._accessibilityReduceMotion, true)
            return try await checkOffscreen(editor, width: 374, height: 165, name: name)
        }
        let zero = try await render("00:00:00", reverse: false, name: "zero")
        let returned = try await render("00:00:00", reverse: true, name: "returned")
        #expect(zero == returned)
        let left = try await render("00:01:00", reverse: true, name: "left")
        let right = try await render("00:01:00", reverse: false, name: "right")
        #expect(left != right && left != zero && right != zero)
        session.correcting = true
        try await checkOffscreen(BrewStylePreviewPanel(style: .ink, session: .constant(session)),
                                 width: 430, height: 620, name: "preview")
    }

    @Test func manualBeforeUnassignedBeforeMostRecentAndUndo() throws {
        var value = sample()
        #expect(value.totals == ["work": 7200, "focus": 3600, "": 600])
        value.adjust(by: 1800, defaultID: "busy")
        try value.transfer(600, from: "busy", to: "focus")
        value.adjust(by: -1200)
        #expect(value.totals == ["work": 7200, "focus": 3600, "": 600, "busy": 600])
        value.adjust(by: -1500)
        #expect(value.totals == ["work": 6900, "focus": 3600])
        value.adjust(by: -4200)
        #expect(value.totals == ["work": 3600, "focus": 2700])
        value = try JSONDecoder().decode(WorkAllocation.self, from: JSONEncoder().encode(value))
        value.adjust(by: 600)
        #expect(value.totals == ["work": 3600, "focus": 3300])
        value.adjust(by: 6300)
        #expect(value.totals == ["work": 7200, "focus": 4200, "": 600, "busy": 1200])
        value.adjust(by: -13_200)
        #expect(value.totals.isEmpty)
        value.adjust(by: 13_300, defaultID: "lowvalue")
        #expect(value.totals["lowvalue"] == 100)
    }

    @Test func transferPreservesTotalRejectsInvalidOrRestAndKeepsAddedPriority() throws {
        let context = WorkAllocationContext(original: sample(), definitions: WorkStatusDefinition.presets, delta: 3600, defaultID: "work")
        let draft = WorkAllocationDraft(from: "work", to: "focus", amount: "00:20:00")
        var result = try context.result(draft)
        #expect(result.totals == ["work": 9600, "focus": 4800, "": 600])
        #expect(result.totals.values.reduce(0, +) == 15000)
        result.adjust(by: -3600)
        #expect(result.totals == context.original.totals)
        for bad in [WorkAllocationDraft(from: "work", to: "rest", amount: "00:03:00"),
                    WorkAllocationDraft(from: "focus", to: "focus", amount: "01:00:00"),
                    WorkAllocationDraft(from: "", to: "work", amount: "00:10:01"),
                    WorkAllocationDraft(from: "focus", to: "work", amount: ""),
                    WorkAllocationDraft(from: "work", to: "busy", amount: "1:60:00")] {
            #expect(throws: DayPerkInputError.self) { try context.result(bad) }
        }
        #expect(try context.result(.init(from: "", to: "busy", amount: "00:10:00")).totals["busy"] == 600)
    }

    @Test func allocationNeedsTwoAvailableWorkingStatesAndTime() throws {
        func start(_ choices: [WorkStatusDefinition], delta: Double = 0) -> WorkAllocationDraft? {
            WorkAllocationContext(original: sample(), definitions: [.work, .rest] + choices, delta: delta, defaultID: "work").initialTransfer
        }
        let extra = WorkStatusDefinition(id: "extra", name: "工作", colorHex: "FF9900")
        #expect(start([]) == nil)
        #expect(start([extra]) == WorkAllocationDraft(from: "work", to: "extra"))
        var retired = extra
        retired.archived = true
        var pause = extra
        pause.countsAsWork = false
        #expect(start([retired]) == nil)
        #expect(start([pause]) == nil)
        #expect(start([extra], delta: -10_800) != nil)
        #expect(start([extra], delta: -11_400) == nil)
        let split = WorkAllocationSplit(left: 4200, right: 1200, canMoveBack: true)
        #expect(split.all(reverse: false) == 4200)
        #expect(split.all(reverse: true) == -1200)
        #expect(WorkAllocationSplit(left: 1800, right: 3600, canMoveBack: false).all(reverse: true) == 0)
    }

    @Test func dragBothWaysAndUndoPreserveOtherActivities() throws {
        let context = WorkAllocationContext(original: sample(), definitions: WorkStatusDefinition.presets, delta: 0, defaultID: "work")
        let pair = WorkAllocationSplit(left: 7200, right: 3600, canMoveBack: true)
        var draft = WorkAllocationDraft(from: "work", to: "focus")
        for (position, expectedLeft) in [(-1.0, 0.0), (0.25, 2700), (0.5, 5400), (0.75, 8100), (1.2, 10800)] {
            draft.setChange(pair.change(at: position))
            let result = try context.result(draft)
            #expect(result.totals["work", default: 0] == expectedLeft)
            #expect(result.totals["focus", default: 0] == 10800 - expectedLeft)
            #expect(result.totals[""] == 600)
        }
        draft.setChange(pair.change(at: pair.originalFraction))
        #expect(!draft.hasChange)
        #expect(try context.result(draft).totals == context.original.totals)
        let missing = WorkAllocationSplit(left: 600, right: 3600, canMoveBack: false)
        #expect(missing.change(at: 0.8) == 0)
        let short = WorkAllocationSplit(left: 50, right: 10, canMoveBack: true)
        #expect(short.change(at: 0.25) == 35)
        #expect(short.change(at: 1) == -10)
    }

    @Test func reportHonorsBoundaryBreaksAndLaterTicks() throws {
        let segments = [
            WorkStatusSegment(statusID: "focus", start: date(2, 3, 30), end: date(2, 4, 30)),
            WorkStatusSegment(statusID: "rest", start: date(2, 6), end: date(2, 7)),
            WorkStatusSegment(statusID: "work", start: date(2), end: date(2, 10)),
            WorkStatusSegment(statusID: "focus", start: date(3, 4), end: date(3, 5))
        ]
        let plan = WorkPlan(dayStartMinute: 240)
        let day = DateInterval(start: date(2, 4), end: date(3, 4))
        func ledger(_ interval: DateInterval) -> WorkAllocationLedger {
            WorkAllocationLedger(segments: segments, definitions: WorkStatusDefinition.presets, interval: interval, plan: plan, calendar: calendar)
        }
        var second = WorkDayTotal(id: "2026-05-02", seconds: 3600)
        var value = ledger(day).allocation(for: second, at: date(2, 9, 30))
        #expect(value.totals == ["work": 1800, "focus": 1800])
        value.adjust(by: -2100)
        second.allocation = value
        second.seconds = 3300
        let days = [WorkDayTotal(id: "2026-05-01", seconds: 1800), second, WorkDayTotal(id: "2026-05-03", seconds: 3600)]
        func totals(_ interval: DateInterval) -> [String: Double] {
            Dictionary(uniqueKeysWithValues: ledger(interval).totals(days: days, at: date(4)).map { ($0.id, $0.seconds) })
        }
        #expect(totals(day) == ["focus": 1500, "work": 1800, "rest": 3600])
        #expect(totals(DateInterval(start: date(1, 4), end: date(4, 4))) == ["focus": 6900, "work": 1800, "rest": 3600])
        #expect(segments[0].seconds == 3600)
    }

    @Test func historicalCorrectionSurvivesRelaunchAndPreservesCurrentSession() throws {
        let domain = "app.dayperk.tests.allocation." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkTrackingController(defaults: defaults, calendar: calendar, observeSystem: false)
        controller.updatePlan(WorkPlan(ratePerSecond: 2), at: date(25))
        var allocation = sample()
        try controller.correctDay("2026-05-01", seconds: 11400, allocation: allocation, at: date(25))
        controller.setWorking(true, at: date(25))
        let before = controller.state
        try allocation.transfer(3600, from: "focus", to: "busy")
        try controller.correctDay("2026-05-01", seconds: 11400, allocation: allocation, at: date(25, 9, 5))
        var expected = before
        var old = try #require(before.days.first { $0.id == "2026-05-01" })
        old.allocation = allocation
        expected.replaceCorrectedDay(old, allocationOnly: true)
        #expect(controller.state == expected)
        #expect(controller.state.isWorking)
        let saved = try #require(defaults.data(forKey: "manualWorkTrackingV1"))
        let decoded = try JSONDecoder().decode(WorkTrackingState.self, from: saved)
        #expect(decoded.days == expected.days)
        #expect(decoded.days.first?.allocation?.totals["busy"] == 3600)
        let legacy = try JSONDecoder().decode(WorkDayTotal.self, from: Data(#"{"id":"2026-05-01","seconds":900}"#.utf8))
        #expect(legacy.allocation == nil)
    }

    @Test func preferencePersistsAndFallsBackWhenUnavailable() throws {
        let domain = "app.dayperk.tests.allocation." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkStatusController(defaults: defaults)
        #expect(controller.data.addedTimeStatus.id == "work")
        controller.setAddedTimeStatus("rest")
        #expect(controller.data.addedTimeStatus.id == "work")
        let builtinName = controller.data.addedTimeStatus.title
        try controller.saveDefinition(id: "work", name: builtinName, colorHex: "112233", nameEdited: true)
        #expect(controller.data.addedTimeStatus.name == builtinName && !controller.data.addedTimeStatus.usesPresetName)
        try controller.saveDefinition(name: "方案 ABC", colorHex: "112233")
        let id = try #require(controller.data.available.last?.id)
        controller.setAddedTimeStatus(id)
        #expect(WorkStatusController(defaults: defaults).data.addedTimeStatus.id == id)
        try controller.saveDefinition(id: id, name: "设计评审", colorHex: "112233")
        #expect(controller.data.allocationHelp.contains("设计评审"))
        try controller.saveDefinition(id: id, name: "休息", colorHex: "112233", isWorking: false)
        #expect(controller.data.addedTimeStatus.id == "work")
        controller.setAddedTimeStatus("busy")
        try controller.remove("busy")
        #expect(controller.data.addedTimeStatus.id == "work")
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func localizedRulesKeepLiteralNamesAndFitQuickPanel() throws {
        let manager = LocalizationManager.shared
        let previous = manager.currentLanguage
        defer { manager.setLanguage(previous) }
        var data = WorkStatusData()
        data.definitions.append(WorkStatusDefinition(id: "custom", name: "设计 Review 20%", colorHex: "112233", isNameCustomized: true))
        for language in AppLanguage.allCases where language != .system {
            manager.setLanguage(language)
            data.addedTimeStatusID = nil
            #expect(data.allocationHelp.contains(manager.string(for: "workstatus.preset.work", language: language.rawValue)))
            data.addedTimeStatusID = "custom"
            #expect(data.allocationHelp.contains("设计 Review 20%"))
            #expect(!data.allocationHelp.contains("%@"))
            var exact = data
            for name in ["下班", "工作", "Work", "clockout.action", "A。B 20%"] {
                exact.definitions[0].name = name
                exact.addedTimeStatusID = "work"
                #expect(exact.addedTimeStatus.title == name)
                #expect(RuleHelpText.bulleted(exact.allocationHelp).contains(name))
            }
            let context = WorkAllocationContext(original: sample(), definitions: data.definitions, delta: 1200, defaultID: "custom")
            let draft = WorkAllocationDraft(from: "custom", to: "focus", amount: "00:10:00")
            for state in [draft, WorkAllocationDraft(from: "focus", to: "custom")] {
                let host = NSHostingView(rootView: WorkAllocationEditor(context: context, draft: .constant(state)).frame(width: 342))
                #expect(host.fittingSize.height > 10 && host.fittingSize.height < 230)
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.correction"))
    func correctionModelAndBothEditorsUseTheSameAllocation() async throws {
        let store = UserDataStore.shared
        let saved = store.dictionaryRepresentation()
        try store.replace(with: [:])
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        defer {
            model.tracking.discardForRestore()
            model.shortcuts.stop()
            try? store.replace(with: saved)
        }
        let today = model.businessTodayKey
        let calendar = model.workCalendar
        let old = try #require(calendar.date(byAdding: .day, value: -90, to: model.businessDate))
        let oldKey = WorkPlan.dayKey(old, calendar: calendar)
        try model.correctWorkTime(oldKey, seconds: 600)
        #expect(model.allocationContext(for: oldKey, seconds: 600) == nil)
        model.workStatus.setEnabled(true)
        model.workStatus.setAddedTimeStatus("busy")
        try model.correctWorkTime(oldKey, seconds: 2400)
        let before = try #require(model.tracking.state.days.first { $0.id == oldKey })
        #expect(before.allocation?.totals == ["": 600, "busy": 1800])
        try model.correctWorkTime(oldKey, seconds: 2400, allocation: .init(from: "busy", to: "focus", amount: "00:10:00"))
        let after = try #require(model.tracking.state.days.first { $0.id == oldKey })
        #expect(after.earned == before.earned && after.seconds == before.seconds && after.timeValueSeconds == before.timeValueSeconds)
        #expect(after.allocation?.totals == ["": 600, "busy": 1200, "focus": 600])
        try model.correctWorkTime(oldKey, seconds: 600)
        let reduced = try #require(model.tracking.state.days.first { $0.id == oldKey })
        #expect(reduced.allocation?.totals == ["": 600])
        model.workStatus.setAddedTimeStatus("work")
        try model.correctWorkTime(today, seconds: 3600)
        var quick = QuickTimeDraft()
        quick.adjust(30, recorded: model.today.seconds)
        let corrected = try #require(quick.seconds(recorded: model.today.seconds))
        try model.correctWorkTime(today, seconds: corrected, allocation: .init(from: "work", to: "focus", amount: "00:20:00"))
        #expect(model.today.allocation?.totals == ["work": 4200, "focus": 1200])
        let original = model.today
        #expect(throws: DayPerkInputError.self) {
            try model.correctWorkTime(today, seconds: corrected, allocation: .init(from: "focus", to: "work", amount: "00:20:01"))
        }
        #expect(model.today == original)
        let context = try #require(model.allocationContext(for: today, seconds: corrected))
        let editor = WorkAllocationEditor(context: context, draft: .constant(.init(from: "work", to: "focus", amount: "00:30:00")))
        let inForm = Form { BrewSection { editor } }.formStyle(.grouped).modifier(BrewFormSurface())
        try await checkOffscreen(inForm, width: 700, height: 260, name: "in-form")
        try await checkOffscreen(editor.padding(16), width: 374, height: 165, name: "move")
        let reverse = WorkAllocationDraft(from: "work", to: "focus", amount: "00:14:00", reverse: true)
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            let themed = WorkAllocationEditor(context: context, draft: .constant(reverse))
                .padding(16).frame(width: 374, height: 165).background(palette.canvas)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .environment(\.colorScheme, palette.scheme)
            try await checkOffscreen(themed, width: 374, height: 165, name: style.rawValue)
        }
        try await checkOffscreen(QuickTimeCorrection(model: model, day: today, dismiss: {}), width: 430, height: 460, name: "quick")
        try await checkOffscreen(WorkDataCorrectionView(model: model), width: 812, height: 1140, name: "day")
        try await checkOffscreen(DayPerkPreferencesView(model: model, initialPage: .display, initialSettingsCategory: .menuBar),
                                 width: 980, height: 750, name: "settings")
        #expect(model.today == original)
    }

    @discardableResult
    private func checkOffscreen<V: View>(_ view: V, width: CGFloat, height: CGFloat, name: String) async throws -> Data {
        let host = NSHostingView(rootView: view
            .background(BrewBackground(appearance: AppearanceSettings.shared, panel: true))
            .environment(\.colorScheme, AppearanceSettings.shared.palette.scheme))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: width, height: height),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(160))
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        #expect(!window.isVisible)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try png.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkAllocation-" + name + ".png"))
        #expect(png.count > 1000)
        return png
    }
}
