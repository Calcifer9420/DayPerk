import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct SectionHeadingHelpTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func sectionHelpSharesTheHeadingRowAndOpensWithoutEditingItsFields() async throws {
        let state = SectionHelpFields()
        let host = NSHostingView(rootView: Form {
            BrewSection("每月收入", help: "工资与固定津贴相加，得到每月总收入。") {
                TextField("基本工资", text: Binding(get: { state.salary }, set: { state.salary = $0 }))
                TextField("固定津贴", text: Binding(get: { state.allowance }, set: { state.allowance = $0 }))
            }
        }.formStyle(.grouped).frame(width: 620, height: 280))
        let window = NSWindow(contentRect: CGRect(x: 120, y: 100, width: 620, height: 280), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        let help = try #require(descendants(host).compactMap { $0 as? HoverHelpButton }.first)
        let fields = descendants(host).compactMap { $0 as? NSTextField }.filter(\.isEditable)
        #expect(fields.count == 2)
        let helpFrame = help.convert(help.bounds, to: host)
        let firstField = try #require(fields.first).convert(try #require(fields.first).bounds, to: host)
        #expect(helpFrame.maxX < 220 && helpFrame.maxY < firstField.minY)
        #expect(help.anchorsToControl && help.preferredEdge == .maxY)
        help.performClick(nil)
        for _ in 0 ..< 30 {
            if NSApp.windows.contains(where: { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible }) { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(NSApp.windows.contains { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })
        #expect(state.salary == "30000" && state.allowance == "1000")
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func actualSalaryFormKeepsTheExplanationInTitleButtonsAndPreservesFinancialData() async throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true, goalNotifications: SectionHelpNotifications())
        model.access.dataDidUnlock = nil
        model.access.unlockAllData()
        model.access.unlockSettings()
        #expect(model.access.settingsUnlocked)
        try await Task.sleep(for: .milliseconds(100))
        let before = UserDataStore.shared.dictionaryRepresentation()
        let beforeSalary = model.configuration.baseSalary
        let beforeAllowance = model.configuration.housingAllowance
        let host = NSHostingView(rootView: DayPerkPreferencesView(model: model))
        host.sizingOptions = []; host.safeAreaRegions = []
        host.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 980, height: 820), styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
        host.frame = CGRect(x: 0, y: 0, width: 980, height: 820)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        let keys = ["ui.pay_changes_recalculate_today_from.28108f7e", "ui.gross_monthly_income_is_base_salary.402a8bcb"]
        var found: Set<String> = []
        let scroll = try #require(descendants(host).compactMap { $0 as? NSScrollView }.filter { $0.bounds.width > 500 }.max { ($0.documentView?.bounds.height ?? 0) < ($1.documentView?.bounds.height ?? 0) })
        let document = try #require(scroll.documentView)
        let maximum = max(0, document.bounds.height - scroll.contentView.bounds.height)
        for index in 0 ... 4 {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: min(maximum, CGFloat(index) * 240)))
            scroll.reflectScrolledClipView(scroll.contentView); host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            for help in descendants(host).compactMap({ $0 as? HoverHelpButton }) where !help.visibleRect.isEmpty {
                if let key = keys.first(where: { L10n.text($0) == help.explanation }) {
                    found.insert(key)
                    help.performClick(nil)
                    try await Task.sleep(for: .milliseconds(30))
                    #expect(NSApp.windows.contains { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })
                    if let bubble = NSApp.windows.first(where: { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })?.contentView {
                        try capture(bubble, name: "actual-salary-help-" + String(found.count))
                    }
                    HoverHelpButton.closeActive()
                }
            }
            if index == 0 || found.count == keys.count { try capture(host, name: "actual-salary-" + String(index)) }
            if found.count == keys.count { break }
        }
        #expect(found == Set(keys))
        #expect(model.configuration.baseSalary == beforeSalary && model.configuration.housingAllowance == beforeAllowance)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        #expect(host.frame.size == CGSize(width: 980, height: 820))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func shortRateHelpHighlightsTheDailyOvertimeTerm() throws {
        for term in ["¥2,608.70（今日加班费）", "US$2,608.70（Today’s overtime pay）"] {
            let help = HoverHelpButton()
            help.explanation = term + " ÷ 6.5h ÷ 60\n= " + (term.hasPrefix("US$") ? "US$" : "¥") + "6.69/min"
            help.highlightedText = term
            help.options = (0 ..< 3).map { HelpOption(title: "选项 " + String($0), isOn: true, change: { _ in }) }
            let content = help.makeContent()
            let label = try #require(descendants(content).compactMap { $0 as? NSTextField }.first { $0.stringValue == help.explanation })
            let range = (label.stringValue as NSString).range(of: term)
            let color = try #require(label.attributedStringValue.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor)
            let ordinary = try #require(label.attributedStringValue.attribute(.foregroundColor, at: label.attributedStringValue.length - 1, effectiveRange: nil) as? NSColor)
            #expect(!color.isEqual(ordinary))
            let font = try #require(label.attributedStringValue.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)
            #expect(font.fontDescriptor.symbolicTraits.contains(.bold))
            #expect(content.bounds.height < 250)
            #expect(label.stringValue.split(separator: "\n").count == 2)
        }
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
    private func capture(_ view: NSView, name: String) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSalaryHeaderHelpReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
    }
}

@MainActor private final class SectionHelpFields: ObservableObject {
    @Published var salary = "30000"
    @Published var allowance = "1000"
}

private struct SectionHelpNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}
