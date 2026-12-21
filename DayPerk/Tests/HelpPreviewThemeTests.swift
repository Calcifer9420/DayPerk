import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct HelpPreviewThemeTests {
    @Test func statusSettingsPassRightHandPlacementToAllThreeNativeHelpButtons() throws {
        let domain = "app.dayperk.tests.status-help." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let controller = WorkStatusController(defaults: defaults)
        let host = NSHostingView(rootView: WorkStatusSettingsView(controller: controller))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 780, height: 800),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.frame = NSRect(x: 0, y: 0, width: 780, height: 800)
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        let questions = HelpPopoverTests.questions(in: host)
        for key in ["workstatus.help", "workstatus.handoff_help", "workstatus.direct_work_toggle_help"] {
            let question = try #require(questions.first { $0.explanation == RuleHelpText.bulleted(L10n.text(key)) || $0.explanation == L10n.text(key) })
            #expect(question.preferredEdge == .maxX)
            #expect(!question.bounds.isEmpty)
        }
        #expect(!window.isVisible)
    }

    @Test func previewThemeReachesTheNativeHelpButtonBackdropAndNestedHelpWithoutChangingTheApp() throws {
        let previousStyle = AppearanceSettings.shared.style
        let previousTheme = AppearanceSettings.shared.theme
        for style in BrewVisualStyle.presets {
            let palette = style.palette()
            let root = InfoHelp(text: "Local preview", hours: WorkHoursExplanation(title: "Hours", detail: "Preview hours",
                rows: [HelpFormulaRow(amount: "8", label: "Hours")]))
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .frame(width: 18, height: 18)
            let host = NSHostingView(rootView: root)
            host.frame = CGRect(x: 0, y: 0, width: 18, height: 18); host.layoutSubtreeIfNeeded()
            let button = try #require(HelpPopoverTests.questions(in: host).first)
            #expect(button.theme?.style == style)
            #expect(button.theme?.palette.nsColor == palette.nsColor)
            #expect(button.appearance?.name == palette.appKitAppearance?.name)
            let content = button.makeContent()
            let backdrop = try #require(backdrops(in: content).first)
            #expect(backdrop.rootView.visualStyle == style)
            #expect(backdrop.rootView.providedPalette?.canvasNSColor == palette.canvasNSColor)
            let nested = try #require(HelpPopoverTests.questions(in: content).first)
            #expect(nested.theme?.style == style)
            #expect(nested.theme?.palette.nsColor == palette.nsColor)
            let nestedBackdrop = try #require(backdrops(in: nested.makeContent()).first)
            #expect(nestedBackdrop.rootView.visualStyle == style && nestedBackdrop.rootView.level == 2)
        }
        #expect(AppearanceSettings.shared.style == previousStyle && AppearanceSettings.shared.theme == previousTheme)
    }

    @Test func directlyCreatedHelpKeepsTheCurrentAppThemeAsItsDefault() throws {
        let button = HoverHelpButton()
        button.explanation = "Current app theme"
        let backdrop = try #require(backdrops(in: button.makeContent()).first)
        #expect(backdrop.rootView.visualStyle == AppearanceSettings.shared.style)
        #expect(backdrop.rootView.providedPalette?.nsColor == AppearanceSettings.shared.palette.nsColor)
    }

    private func backdrops(in view: NSView) -> [NSHostingView<BrewSecondarySurface>] {
        (view as? NSHostingView<BrewSecondarySurface>).map { [$0] } ?? view.subviews.flatMap { backdrops(in: $0) }
    }
}
