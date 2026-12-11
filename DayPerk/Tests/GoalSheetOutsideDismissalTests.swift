import AppKit
import Testing
@testable import DayPerk

@MainActor struct GoalSheetOutsideDismissalTests {
    @Test func backgroundClicksOnlyCancelInsideTheOwningApplicationWindow() {
        let parent = NSRect(x: 100, y: 100, width: 980, height: 820)
        let sheet = NSRect(x: 300, y: 350, width: 560, height: 390)
        #expect(GoalSheetOutsideDismissalView.isOutside(sheet: sheet, parent: parent, point: NSPoint(x: 160, y: 500)))
        #expect(!GoalSheetOutsideDismissalView.isOutside(sheet: sheet, parent: parent, point: NSPoint(x: 400, y: 500)))
        #expect(!GoalSheetOutsideDismissalView.isOutside(sheet: sheet, parent: parent, point: NSPoint(x: 1300, y: 500)))
    }
    @Test func exportSheetKeepsControlsAndSavePanelsOpenButDismissesForOtherWindows() async throws {
        let parent = ReportOutsideTestWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1200, height: 1000), styleMask: .borderless, backing: .buffered, defer: false)
        let sheet = ReportOutsideTestWindow(contentRect: NSRect(x: -10000, y: -10000, width: 1000, height: 720), styleMask: .borderless, backing: .buffered, defer: false)
        let save = ReportOutsideTestWindow(contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
        let other = ReportOutsideTestWindow(contentRect: NSRect(x: -12000, y: -12000, width: 300, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
        for window in [parent, sheet, save, other] { window.isReleasedWhenClosed = false; window.alphaValue = 0 }
        let dismissal = GoalSheetOutsideDismissalView(frame: NSRect(x: 0, y: 0, width: 1000, height: 720))
        dismissal.closesOnOtherWindows = true
        var cancelled = 0
        dismissal.onCancel = { cancelled += 1 }
        sheet.contentView = dismissal
        parent.orderFront(nil); parent.beginSheet(sheet, completionHandler: { _ in })
        defer {
            if sheet.attachedSheet != nil { sheet.endSheet(save) }
            parent.endSheet(sheet)
            sheet.contentView = nil
            for window in [save, sheet, parent, other] { window.close() }
        }
        try await Task.sleep(for: .milliseconds(80))
        func click(_ window: NSWindow, _ point: NSPoint) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
        }
        #expect(dismissal.handle(try click(sheet, NSPoint(x: 50, y: 50))) != nil && cancelled == 0)
        sheet.beginSheet(save, completionHandler: { _ in })
        try await Task.sleep(for: .milliseconds(80))
        #expect(dismissal.handle(try click(other, .zero)) != nil && cancelled == 0)
        #expect(!dismissal.cancelFromAnotherApplication())
        sheet.endSheet(save); save.orderOut(nil)
        try await Task.sleep(for: .milliseconds(80))
        let outside = NSPoint(x: sheet.frame.width + 100, y: 50)
        #expect(dismissal.handle(try click(sheet, outside)) == nil && cancelled == 1)
        #expect(dismissal.handle(try click(sheet, outside)) != nil && cancelled == 1)
        dismissal.viewDidMoveToWindow()
        #expect(dismissal.handle(try click(other, .zero)) == nil && cancelled == 2)
        #expect(dismissal.handle(try click(other, .zero)) != nil && cancelled == 2)
        dismissal.viewDidMoveToWindow()
        #expect(dismissal.cancelFromAnotherApplication() && cancelled == 3)
        #expect([parent, sheet, save, other].allSatisfy { $0.alphaValue == 0 && !$0.isKeyWindow })
    }

}

private final class ReportOutsideTestWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
