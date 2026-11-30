import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct HelpBubbleLayoutTests {
    @Test func settingsHeaderPreservesNavigationWhenRightSpaceNeedsVerticalFallback() throws {
        let source = NSRect(x: 0, y: 0, width: 980, height: 820)
        let question = NSRect(x: 750, y: 740, width: 18, height: 18)
        let obstacles = HelpBubbleLayout.preferencesHeaderObstacles(source: source, question: question,
            sidebarWidth: PreferencesWindowLayout.sidebarWidth)
        let frame = try #require(HelpBubbleLayout.frame(screen: NSRect(x: 0, y: 0, width: 980, height: 850),
            anchor: question, question: question, preferred: .maxX, idealWidth: 362,
            minimumWidth: 260, obstacles: obstacles, measure: { _ in 180 }))
        #expect(frame.maxY == question.minY)
        #expect(frame.width >= 260 && obstacles.allSatisfy { !$0.intersects(frame) })
    }

    @Test func hoverBridgesKeepOnlyTheNarrowRouteToEachPointerEdge() {
        let question = NSRect(x: 500, y: 400, width: 18, height: 18)
        let frames = [NSRect(x: 650, y: 300, width: 350, height: 240),
                      NSRect(x: 0, y: 300, width: 350, height: 240),
                      NSRect(x: 350, y: 500, width: 350, height: 240),
                      NSRect(x: 350, y: 100, width: 350, height: 240)]
        for frame in frames {
            let pointer = HelpBubblePointer.make(frame: frame, question: question)
            let path = HelpBubbleLayout.hoverBridge(question: question, frame: frame, pointer: pointer)
            let tip = pointer.tip(in: frame.size)
            let destination = CGPoint(x: frame.minX + tip.x, y: frame.maxY - tip.y)
            let start = CGPoint(x: question.midX, y: question.midY)
            let midpoint = CGPoint(x: (start.x + destination.x) / 2, y: (start.y + destination.y) / 2)
            #expect(path.contains(start) && path.contains(midpoint))
            let dx = destination.x - start.x, dy = destination.y - start.y, length = hypot(dx, dy)
            let offRoute = CGPoint(x: midpoint.x - dy / length * 40, y: midpoint.y + dx / length * 40)
            #expect(!path.contains(offRoute), "连接热区不能扩大成整个父窗")
        }
    }

    @Test func chatPointersFaceTheirQuestionAndStayAwayFromCorners() {
        let frame = NSRect(x: -500, y: 200, width: 350, height: 240)
        let cases: [(NSRect, HelpBubblePointer.Edge)] = [
            (NSRect(x: -530, y: 300, width: 18, height: 18), .left),
            (NSRect(x: -130, y: 300, width: 18, height: 18), .right),
            (NSRect(x: -330, y: 450, width: 18, height: 18), .top),
            (NSRect(x: -330, y: 170, width: 18, height: 18), .bottom),
        ]
        for (question, edge) in cases {
            let pointer = HelpBubblePointer.make(frame: frame, question: question)
            #expect(pointer.edge == edge)
            let tip = pointer.tip(in: frame.size)
            #expect(CGRect(origin: .zero, size: frame.size).contains(tip))
            #expect(pointer.offset >= 28)
        }
        let extreme = HelpBubblePointer.make(frame: frame, question: NSRect(x: -530, y: 800, width: 18, height: 18))
        #expect(extreme.offset == 28)
    }

    @Test func chatPointerAndThemedBodyHaveOneContinuousFilledOutline() {
        for style in [BrewVisualStyle.custom, .porcelain, .gothic] {
            let shape = BrewHelpBubbleShape(style: style, radius: 12, pointer: HelpBubblePointer(edge: .left, offset: 100))
            let path = shape.path(in: CGRect(x: 0, y: 0, width: 350, height: 240))
            #expect(path.contains(CGPoint(x: 2, y: 100)))
            #expect(path.contains(CGPoint(x: HelpBubblePointer.inset, y: 100)))
            #expect(path.contains(CGPoint(x: 20, y: 100)))
            #expect(!path.contains(CGPoint(x: 2, y: 50)))
        }
    }

    @Test func parentAndNestedBubbleBodiesKeepSpaceWhileTheirTipsTouch() throws {
        let source = NSRect(x: 100, y: 200, width: 430, height: 500)
        let firstQuestion = NSRect(x: 490, y: 450, width: 18, height: 18)
        let first = try #require(HelpBubbleLayout.frame(screen: screen, anchor: source, question: firstQuestion,
            idealWidth: 362, minimumWidth: 260, obstacles: [source], measure: { _ in 220 }))
        #expect(first.minX == source.maxX)
        #expect(first.insetBy(dx: HelpBubblePointer.inset, dy: HelpBubblePointer.inset).minX - source.maxX == 10)
        let secondQuestion = NSRect(x: first.maxX - 28, y: first.midY, width: 18, height: 18)
        let second = try #require(HelpBubbleLayout.frame(screen: screen, anchor: first, question: secondQuestion,
            idealWidth: 362, minimumWidth: 260, obstacles: [source, first], measure: { _ in 180 }))
        #expect(second.minX == first.maxX)
        #expect(second.insetBy(dx: HelpBubblePointer.inset, dy: HelpBubblePointer.inset).minX - first.maxX == 10)
        #expect(HelpBubblePointer.make(frame: first, question: firstQuestion).edge == .left)
        #expect(HelpBubblePointer.make(frame: second, question: secondQuestion).edge == .left)
    }
    private let screen = NSRect(x: 0, y: 0, width: 1440, height: 900)
    @Test func leftQuestionPrefersTheLeftPanelEdge() throws {
        let anchor = NSRect(x: 400, y: 180, width: 430, height: 560)
        let question = NSRect(x: 450, y: 400, width: 18, height: 18)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor, question: question,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor], measure: { _ in 160 }))
        #expect(frame.maxX == anchor.minX && frame.width == 342)
        #expect(screen.contains(frame) && !anchor.intersects(frame))
    }

    @Test func rootBubblesTryTheOppositeSideBeforeOverlayingMetrics() throws {
        for leftEdge in [true, false] {
            let anchor = NSRect(x: leftEdge ? 0 : screen.maxX - 430, y: 180, width: 430, height: 560)
            let question = NSRect(x: leftEdge ? anchor.minX + 90 : anchor.maxX - 60,
                y: 400, width: 18, height: 18)
            let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor, question: question,
                idealWidth: 342, minimumWidth: 240, obstacles: [anchor], allowsLocalFallback: true,
                measure: { _ in 160 }))
            #expect(!frame.intersects(anchor))
            #expect(leftEdge ? frame.minX == anchor.maxX : frame.maxX == anchor.minX)
        }
    }

    @Test func explicitPreferredEdgeOverridesQuestionPosition() throws {
        let anchor = NSRect(x: 400, y: 180, width: 430, height: 560)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor,
            question: NSRect(x: 450, y: 400, width: 18, height: 18), preferred: .maxX,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor], measure: { _ in 160 }))
        #expect(frame.minX == anchor.maxX)
    }

    @Test func leftScreenEdgeUsesTheOppositeOutsideEdgeBeforeCoveringThePanel() throws {
        let anchor = NSRect(x: 0, y: 180, width: 430, height: 560)
        let question = NSRect(x: 90, y: 400, width: 18, height: 18)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor, question: question,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor], allowsLocalFallback: true, measure: { _ in 160 }))
        #expect(frame.minX == anchor.maxX && frame.width == 342)
        #expect(!anchor.intersects(frame) && !question.intersects(frame) && screen.contains(frame))
    }

    @Test func localFallbackAvoidsOtherAncestorsAndUsesSpaceBelowTheQuestion() throws {
        let constrainedScreen = NSRect(x: 0, y: 0, width: 430, height: 900)
        let anchor = constrainedScreen
        let question = NSRect(x: 90, y: 400, width: 18, height: 18)
        let ancestor = NSRect(x: 0, y: question.maxY, width: 360, height: 200)
        let frame = try #require(HelpBubbleLayout.frame(screen: constrainedScreen, anchor: anchor, question: question,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor, ancestor], allowsLocalFallback: true, measure: { _ in 160 }))
        #expect(frame.minX == anchor.minX && frame.maxY == question.minY)
        #expect(!frame.intersects(ancestor) && !frame.intersects(question))
    }

    @Test func verticalOutsideSpaceWinsWhenBothHorizontalSidesAreTooNarrow() throws {
        let screen = NSRect(x: 0, y: 0, width: 630, height: 900)
        let anchor = NSRect(x: 100, y: 300, width: 430, height: 400)
        let question = NSRect(x: 490, y: 450, width: 18, height: 18)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor, question: question,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor], allowsLocalFallback: true,
            measure: { _ in 160 }))
        #expect(frame.maxY == anchor.minY)
        #expect(!frame.intersects(anchor) && screen.contains(frame))
    }

    @Test func localFallbackKeepsTheRightAlignmentAndLimitsHeightForScrolling() throws {
        let constrainedScreen = NSRect(x: 0, y: 0, width: 430, height: 900)
        let anchor = constrainedScreen
        let question = NSRect(x: 290, y: 850, width: 18, height: 18)
        let frame = try #require(HelpBubbleLayout.frame(screen: constrainedScreen, anchor: anchor, question: question,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor], allowsLocalFallback: true, measure: { _ in 2400 }))
        #expect(frame.maxX == anchor.maxX && frame.maxY == question.minY)
        #expect(frame.width == 342 && frame.height == question.minY - screen.minY)
        #expect(constrainedScreen.contains(frame) && !question.intersects(frame))
    }

    @Test func localFallbackRemainsDisabledForExistingNestedCallers() throws {
        let anchor = NSRect(x: 0, y: 180, width: 430, height: 560)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor,
            question: NSRect(x: 90, y: 400, width: 18, height: 18), idealWidth: 342,
            minimumWidth: 240, obstacles: [anchor], measure: { _ in 160 }))
        #expect(frame.minX == anchor.maxX && !anchor.intersects(frame))
    }

    @Test func prefersReadableNarrowerRightSideAndTouchesThePanel() throws {
        let anchor = NSRect(x: 710, y: 180, width: 430, height: 560)
        let question = NSRect(x: 1020, y: 400, width: 18, height: 18)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor, question: question,
            idealWidth: 342, minimumWidth: 240, obstacles: [anchor], allowsLocalFallback: true,
            measure: { 32 + 40000 / $0 }))
        #expect(frame.minX == anchor.maxX)
        #expect(frame.width == 300)
        #expect(screen.contains(frame) && !anchor.intersects(frame))
    }

    @Test func switchesSidesBeforeMakingTextUnreadablyNarrow() throws {
        let anchor = NSRect(x: 810, y: 180, width: 430, height: 560)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor,
            question: NSRect(x: 1100, y: 300, width: 18, height: 18), idealWidth: 342,
            minimumWidth: 240, obstacles: [anchor], measure: { _ in 160 }))
        #expect(frame.width == 342 && frame.maxX == anchor.minX)
    }

    @Test func negativeScreenCoordinatesAndNestedPanelsDoNotOverlap() throws {
        let screen = NSRect(x: -1920, y: -200, width: 1920, height: 1080)
        let root = NSRect(x: -1850, y: 100, width: 430, height: 600)
        let parent = NSRect(x: root.maxX, y: 220, width: 342, height: 300)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: parent,
            question: NSRect(x: parent.maxX - 30, y: 460, width: 18, height: 18),
            idealWidth: 378, minimumWidth: 340, obstacles: [root, parent], measure: { _ in 380 }))
        #expect(frame.minX == parent.maxX)
        #expect(screen.contains(frame) && !frame.intersects(root) && !frame.intersects(parent))
    }

    @Test func longExplanationsUseScreenHeightForScrolling() throws {
        let anchor = NSRect(x: 400, y: 180, width: 430, height: 560)
        let frame = try #require(HelpBubbleLayout.frame(screen: screen, anchor: anchor,
            question: NSRect(x: 700, y: 600, width: 18, height: 18), idealWidth: 342,
            minimumWidth: 240, obstacles: [anchor], measure: { _ in 2400 }))
        #expect(frame.height == screen.height && frame.minY == screen.minY)
        #expect(frame.minX == anchor.maxX)
    }
}
