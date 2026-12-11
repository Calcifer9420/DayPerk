import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimeRatePopoverRenderingTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func realRatePopoverShowsOnlyTheDailyFormulaWithAColoredOvertimeTerm() throws {
        let language = LocalizationManager.shared.currentLanguage
        defer { LocalizationManager.shared.setLanguage(language) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkDailyRatePopoverReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for foreign in [false, true] {
            LocalizationManager.shared.setLanguage(foreign ? .english : .chinese)
            try OvertimeTimeValueTests().withIncomeModel(foreign: foreign, deduct: true, overtimeRule: nil) { model, _ in
                let key = model.businessTodayKey
                try model.saveCalendar(overrides: [key: true], overtime: [key: 2], days: [:], requests: [], changed: [key])
                let style: BrewVisualStyle = foreign ? .cyberpunk : .ink
                let palette = style.palette(custom: .cyan)
                let options = [
                    HelpOption(title: L10n.text("ui.include_annual_bonus.e30ae43d"), isOn: true, change: { _ in }),
                    HelpOption(title: L10n.text("ui.deduct_tax_employee_contributions.176b107c"), isOn: true, change: { _ in })
                ]
                let host = NSHostingView(rootView: HStack(spacing: 6) {
                    Text(L10n.text("ui.time_value_rate.7f5be965"))
                    InfoHelp(text: model.rateExplanation, highlightedText: model.rateOvertimeHighlight,
                        options: options, hours: model.workHoursExplanation)
                        .frame(width: 18, height: 18)
                }.padding(20).frame(width: 430, height: 80, alignment: .leading)
                    .background(palette.canvas)
                    .environment(\.brewVisualStyleOverride, style)
                    .environment(\.brewPaletteOverride, palette)
                    .preferredColorScheme(palette.scheme))
                host.sizingOptions = []; host.safeAreaRegions = []
                let window = NSWindow(contentRect: CGRect(x: 180, y: 260, width: 430, height: 80),
                    styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.appearance = palette.appKitAppearance
                window.contentView = host; window.orderFront(nil)
                defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.contentView = nil; window.close() }
                host.layoutSubtreeIfNeeded()
                for _ in 0 ..< 8 { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
                let help = try #require(descendants(host).compactMap { $0 as? HoverHelpButton }.first)
                help.performClick(nil)
                let popup = try #require(NSApp.windows.first { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })
                let content = try #require(popup.contentView)
                content.layoutSubtreeIfNeeded()
                let label = try #require(descendants(content).compactMap { $0 as? NSTextField }.first { $0.stringValue == model.rateExplanation })
                let highlighted = try #require(model.rateOvertimeHighlight)
                let range = (label.stringValue as NSString).range(of: highlighted)
                #expect(range.location != NSNotFound)
                let color = try #require(label.attributedStringValue.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor)
                let normal = try #require(label.attributedStringValue.attribute(.foregroundColor, at: label.attributedStringValue.length - 1, effectiveRange: nil) as? NSColor)
                #expect(!color.isEqual(normal))
                #expect(help.explanation.split(separator: "\n").count == 2)
                #expect(help.explanation.hasPrefix(highlighted))
                #expect(!highlighted.hasPrefix("+"))
                #expect(help.explanation.filter { $0 == "÷" }.count == 2)
                #expect(!help.explanation.contains(L10n.text("time_value.incremental_tax")))
                #expect(popup.frame.height < 300)
                #expect(popup.frame.width < 400)
                let image = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
                content.cacheDisplay(in: content.bounds, to: image)
                let name = foreign ? "english-dark-regional-rate-popover" : "chinese-ink-rate-popover"
                try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
                try model.rateExplanation.write(to: directory.appendingPathComponent(name + ".txt"), atomically: true, encoding: .utf8)
                print("每日公式原生浮窗 \(name)：\(popup.frame.size)，\(model.rateExplanation)")
            }
        }
        print("每日公式原生浮窗截图：" + directory.path)
    }

    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
}
