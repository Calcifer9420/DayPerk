import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct PreferencesWindowLayoutTests {
    @MainActor @Test func leaveSegmentsOmitBothYearsAcrossNewYearWhileTheMainPeriodKeepsThem() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let range = LeaveRange(start: try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 30))),
            end: try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 3))))
        #expect(LeaveRequestTimeline.label(range, calendar: calendar) == "2026-12-30 – 2027-01-03")
        let segment = LeaveRequestTimeline.label(range, calendar: calendar, showsYear: false)
        #expect(!segment.contains("2026") && !segment.contains("2027"))
        #expect(segment.contains("30") && segment.contains("3") && segment.contains(" – "))
    }

    @MainActor @Test func switchingPagesClearsControlFocusAfterTheNewHostIsInstalled() async throws {
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 980, height: 820),
            styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        let pages = PreferencesPageContainer(frame: CGRect(x: 0, y: 0, width: 980, height: 820))
        PreferencesWindowLayout.install(pages, in: window)
        let old = NSView(frame: pages.bounds)
        let field = NSTextField(frame: CGRect(x: 20, y: 20, width: 180, height: 24))
        old.addSubview(field); pages.show(old)
        #expect(window.makeFirstResponder(field))
        let host = NSHostingView(rootView: InitialFocusForm())
        host.sizingOptions = []; pages.show(host)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(window.firstResponder === window.contentView)
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @MainActor @Test func firstLayoutAndReopeningKeepControlsUnfocused() async throws {
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 980, height: 820),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        let host = NSHostingView(rootView: InitialFocusForm())
        host.sizingOptions = []
        PreferencesWindowLayout.install(host, in: window)
        host.layoutSubtreeIfNeeded()
        await Task.yield()
        try await Task.sleep(for: .milliseconds(30))
        let container = try #require(window.contentView as? PreferencesWindowContainer)
        #expect(window.initialFirstResponder === container && window.firstResponder === container)
        #expect(container.focusRingType == .none)
        window.close()
        PreferencesWindowLayout.resetFocus(in: window)
        host.layoutSubtreeIfNeeded()
        #expect(window.initialFirstResponder === container && window.firstResponder === container)
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @MainActor @Test func keyboardTraversalAndIntentionalEditingRemainAvailable() throws {
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 400, height: 240),
            styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        let content = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 240))
        let first = NSTextField(frame: CGRect(x: 20, y: 160, width: 160, height: 30))
        let field = NSTextField(frame: CGRect(x: 20, y: 110, width: 160, height: 30))
        field.stringValue = "未保存的内容"
        content.addSubview(first); content.addSubview(field)
        PreferencesWindowLayout.install(content, in: window)
        let container = try #require(window.contentView as? PreferencesWindowContainer)
        container.nextKeyView = first; first.nextKeyView = field; field.nextKeyView = first
        window.selectNextKeyView(nil)
        #expect(first.currentEditor() === window.firstResponder)
        #expect(window.makeFirstResponder(field))
        #expect(field.currentEditor() === window.firstResponder)
        let editor = window.firstResponder
        content.layoutSubtreeIfNeeded()
        #expect(window.firstResponder === editor && field.stringValue == "未保存的内容")
        PreferencesWindowLayout.resetFocus(in: window)
        #expect(window.firstResponder === container && field.stringValue == "未保存的内容")
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @MainActor @Test func openingALightStyleCannotResetItsNativeControlsToDark() throws {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: PreferencesWindowLayout.defaultSize),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = NSHostingView(rootView: Text("test"))
        PreferencesWindowLayout.install(view, in: window, appearance: BrewVisualStyle.ink.palette().appKitAppearance)
        #expect(window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua)
        #expect(view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .aqua)
    }

    @MainActor @Test func tallContentAndReplacementCannotResizeTheWindow() async throws {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: PreferencesWindowLayout.defaultSize),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let original = window.frame
        let tall = NSHostingView(rootView: ScrollView { Text("test").frame(height: 2500) })
        tall.sizingOptions = []
        PreferencesWindowLayout.install(tall, in: window)
        tall.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(window.frame == original)
        let replacement = NSHostingView(rootView: ScrollView { Color.clear.frame(height: 4000) })
        replacement.sizingOptions = []
        PreferencesWindowLayout.install(replacement, in: window)
        replacement.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        #expect(window.frame == original)
        #expect(replacement.frame.size == window.contentView?.bounds.size)
        #expect(window.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        #expect(replacement.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        #expect(PreferencesWindowLayout.defaultSize.width > PreferencesWindowLayout.defaultSize.height)
        #expect(PreferencesWindowLayout.defaultSize.width / PreferencesWindowLayout.defaultSize.height < 1.25)
    }
}

private struct InitialFocusForm: View {
    @State private var text = ""
    var body: some View {
        Form {
            DisclosureGroup("政策与适用规则") { Text("适用的政策内容") }
            TextField("每期税前工资", text: $text)
        }.disclosureGroupStyle(BrewDisclosureGroupStyle())
    }
}
