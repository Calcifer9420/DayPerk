import AppKit
import Testing
@testable import DayPerk

@MainActor struct BrewMenuPointerExitTests {
    private func expectDecision(_ actual: Bool, expected: Bool = false) { #expect(actual == expected) }

    private let parent = NSRect(x: 100, y: 100, width: 180, height: 130)
    private let child = NSRect(x: 284, y: 140, width: 150, height: 100)

    @Test func leavingTheMenuClosesAfterAGraceAndReturningCancelsDismissal() {
        var state = BrewMenuPointerExit(openingPoint: NSPoint(x: 120, y: 150))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 130, y: 155), frames: [parent], now: 1))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 150), frames: [parent], now: 2))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 150), frames: [parent], now: 2.12))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 130, y: 155), frames: [parent], now: 2.15))
        #expect(state.outsideSince == nil)
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 150), frames: [parent], now: 3))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 150), frames: [parent], now: 3.19), expected: true)
    }

    @Test func crossingRowsPaddingAndSubmenusDoesNotDismissTheMenuTree() {
        var state = BrewMenuPointerExit(openingPoint: NSPoint(x: 120, y: 150))
        for (index, point) in [NSPoint(x: 130, y: 110), NSPoint(x: 130, y: 205), NSPoint(x: 282, y: 170), NSPoint(x: 350, y: 170)].enumerated() {
            expectDecision(state.shouldDismiss(location: point, frames: [parent, child], now: Double(index)))
            #expect(state.outsideSince == nil)
        }
    }

    @Test func keyboardOpeningWaitsForRealPointerMovementAndMissingWindowsDoNotCloseAnything() {
        let opening = NSPoint(x: 70, y: 250)
        var state = BrewMenuPointerExit(openingPoint: opening)
        for time in [0.0, 1, 10] { expectDecision(state.shouldDismiss(location: opening, frames: [parent], now: time)) }
        #expect(!state.isArmed)
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 250), frames: [], now: 11))
        expectDecision(state.shouldDismiss(location: NSPoint(x: CGFloat.nan, y: 250), frames: [parent], now: 12))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 250), frames: [parent], now: 13))
        expectDecision(state.shouldDismiss(location: NSPoint(x: 60, y: 250), frames: [parent], now: 13.19), expected: true)
    }

    @Test func keyboardSubmenuOpeningAndClosingUnderAStationaryPointerNeverArmsDismissal() {
        let pointer = NSPoint(x: 350, y: 170)
        var state = BrewMenuPointerExit(openingPoint: pointer)
        expectDecision(state.shouldDismiss(location: pointer, frames: [parent, child], now: 1))
        #expect(!state.isArmed)
        expectDecision(state.shouldDismiss(location: pointer, frames: [parent], now: 2))
        expectDecision(state.shouldDismiss(location: pointer, frames: [parent], now: 3))
        #expect(!state.isArmed)
    }

    @Test func visibleFramesIncludeCustomRowsAndDescendantsWithoutSeparateTrackingNotifications() {
        let root = NSMenu(), submenu = NSMenu()
        let branch = NSMenuItem(title: "Branch", action: nil, keyEquivalent: "")
        branch.submenu = submenu; root.addItem(branch)
        let first = NSMenuItem(title: "First", action: nil, keyEquivalent: "")
        let second = NSMenuItem(title: "Second", action: nil, keyEquivalent: "")
        let firstView = NSView(), secondView = NSView()
        first.view = firstView; second.view = secondView
        root.addItem(first); submenu.addItem(second)
        let a = MenuPointerTestWindow(contentRect: parent, styleMask: .borderless, backing: .buffered, defer: false)
        let b = MenuPointerTestWindow(contentRect: child, styleMask: .borderless, backing: .buffered, defer: false)
        a.isReleasedWhenClosed = false; b.isReleasedWhenClosed = false
        a.contentView = firstView; b.contentView = secondView
        defer { a.contentView = nil; b.contentView = nil; a.close(); b.close() }
        let frames = BrewMenuThemeCoordinator.visibleMenuFrames(from: [root])
        #expect(frames.count == 2)
        #expect(frames.contains(parent) && frames.contains(child))
    }
}

private final class MenuPointerTestWindow: NSWindow {
    override var isVisible: Bool { true }
}
