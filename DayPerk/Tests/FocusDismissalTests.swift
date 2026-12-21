import AppKit
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct FocusDismissalTests {
    @Test func blankClickEndsNonFieldEditingWithoutChangingItsDraft() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.editor.string = "未完成金额 1,."
        fixture.editor.delegate = fixture.root
        #expect(!fixture.editor.isFieldEditor)
        #expect(fixture.window.makeFirstResponder(fixture.editor))
        let event = try fixture.event(at: NSPoint(x: 250, y: 140))
        #expect(event.window === fixture.window)
        #expect(fixture.scope.handleMouseDown(event) === event)
        await settle()
        #expect(fixture.window.firstResponder !== fixture.editor)
        #expect(fixture.editor.string == "未完成金额 1,.")
    }

    @Test func editingClicksAndLaterInputFocusArePreserved() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.editor.string = "选择文字"
        fixture.editor.setSelectedRange(NSRange(location: 1, length: 2))
        #expect(fixture.window.makeFirstResponder(fixture.editor))
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 40, y: 25)))
        await settle()
        #expect(fixture.window.firstResponder === fixture.editor)
        #expect(fixture.editor.selectedRange() == NSRange(location: 1, length: 2))
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        #expect(fixture.window.makeFirstResponder(fixture.other))
        await settle()
        #expect(fixture.window.firstResponder === fixture.other)
    }

    @Test func markedTextAndRefusedValidationAreNeverForcedToEnd() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        #expect(fixture.window.makeFirstResponder(fixture.editor))
        fixture.editor.setMarkedText("拼音", selectedRange: NSRange(location: 2, length: 0),
                                     replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(fixture.editor.hasMarkedText())
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        await settle()
        #expect(fixture.window.firstResponder === fixture.editor && fixture.editor.hasMarkedText())
        fixture.editor.unmarkText()
        fixture.editor.refusesResignation = true
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        await settle()
        #expect(fixture.window.firstResponder === fixture.editor)
        #expect(fixture.editor.string == "拼音")
        fixture.editor.refusesResignation = false
    }

    @Test func controlsOtherWindowsAndShortcutCaptureKeepTheirOwnEventsAndFocus() async throws {
        let fixture = Fixture(), other = Fixture()
        defer { fixture.close(); other.close() }
        #expect(fixture.window.makeFirstResponder(fixture.editor))
        let button = NSButton(frame: NSRect(x: 180, y: 10, width: 80, height: 30))
        let actions = ButtonActions()
        button.target = actions; button.action = #selector(ButtonActions.activate)
        fixture.root.addSubview(button)
        let buttonEvent = try fixture.event(at: NSPoint(x: 200, y: 25))
        #expect(fixture.scope.handleMouseDown(buttonEvent) === buttonEvent)
        button.performClick(nil)
        await settle()
        #expect(actions.count == 1 && fixture.window.firstResponder !== fixture.editor)
        #expect(fixture.window.makeFirstResponder(fixture.editor))
        fixture.scope.handleMouseDown(try other.event(at: NSPoint(x: 250, y: 140)))
        await settle()
        #expect(fixture.window.firstResponder === fixture.editor)
        let recorder = ShortcutKeyCaptureView(frame: NSRect(x: 170, y: 60, width: 60, height: 30))
        fixture.root.addSubview(recorder)
        #expect(fixture.window.makeFirstResponder(recorder))
        recorder.active = true
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        await settle()
        #expect(fixture.window.firstResponder === recorder && recorder.active)
        recorder.active = false
    }

    @Test func removingTheScopeCancelsQueuedWorkAndReleasesItsMonitor() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        #expect(fixture.window.makeFirstResponder(fixture.editor))
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        fixture.scope.removeFromSuperview()
        await settle()
        #expect(fixture.window.firstResponder === fixture.editor)
        weak var reference: FocusDismissalView?
        autoreleasepool {
            let detached = FocusDismissalView(frame: fixture.root.bounds)
            reference = detached; fixture.root.addSubview(detached); detached.removeFromSuperview()
        }
        await settle()
        #expect(reference == nil)
    }

    @Test func sharedTextClientsUseTheirEditingRectAndKeepNewInputContexts() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let client = SharedInputClientView(frame: fixture.root.bounds)
        fixture.root.addSubview(client)
        #expect(fixture.window.makeFirstResponder(client))
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        client.caret.origin.x = 170
        await settle()
        #expect(fixture.window.firstResponder === client)
        fixture.scope.handleMouseDown(try fixture.event(at: NSPoint(x: 250, y: 140)))
        await settle()
        #expect(fixture.window.firstResponder !== client)
    }

    private func settle() async {
        await Task.yield()
        pumpMainRunLoop()
        try? await Task.sleep(for: .milliseconds(10))
    }

    private func pumpMainRunLoop() { RunLoop.main.run(until: Date().addingTimeInterval(0.015)) }
}

@MainActor private final class Fixture {
    let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 300, height: 180),
                          styleMask: .borderless, backing: .buffered, defer: false)
    let root = EditingContainer(frame: NSRect(x: 0, y: 0, width: 300, height: 180))
    let scope = FocusDismissalView(frame: NSRect(x: 0, y: 0, width: 300, height: 180))
    let editor = RefusingTextView(frame: NSRect(x: 10, y: 10, width: 120, height: 32))
    let other = NSTextView(frame: NSRect(x: 10, y: 65, width: 120, height: 32))

    init() {
        window.isReleasedWhenClosed = false; window.contentView = root
        root.addSubview(scope); root.addSubview(editor); root.addSubview(other)
        editor.isEditable = true; other.isEditable = true
    }

    func event(at point: NSPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
    }

    func close() {
        editor.refusesResignation = false; window.makeFirstResponder(nil)
        window.contentView = nil; window.close()
    }
}

private final class EditingContainer: NSView, NSTextViewDelegate {}

private final class RefusingTextView: NSTextView {
    var refusesResignation = false
    override func resignFirstResponder() -> Bool { !refusesResignation && super.resignFirstResponder() }
}

private final class ButtonActions: NSObject {
    var count = 0
    @objc func activate() { count += 1 }
}

private final class SharedInputClientView: NSView, NSTextInputClient {
    var caret = NSRect(x: 15, y: 15, width: 1, height: 18)
    override var acceptsFirstResponder: Bool { true }
    func insertText(_ string: Any, replacementRange: NSRange) {}
    override func doCommand(by selector: Selector) {}
    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {}
    func unmarkText() {}
    func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    func markedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
    func hasMarkedText() -> Bool { false }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        window?.convertToScreen(caret) ?? .zero
    }
    func characterIndex(for point: NSPoint) -> Int { 0 }
}
