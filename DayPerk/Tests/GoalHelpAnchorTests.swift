import AppKit
import Testing
@testable import DayPerk

struct GoalHelpAnchorTests {
    @Test func aGoalSheetExplanationAnchorsToItsQuestionInsteadOfTheWholeWindow() {
        let source = NSRect(x: 200, y: 180, width: 630, height: 353)
        let question = NSRect(x: 330, y: 225, width: 14, height: 14)
        let placement = HelpBubbleLayout.placement(source: source, question: question, sourceIdentifier: nil,
            preview: nil, preferred: .maxY, hasParent: false, sidebarWidth: 164, anchorsToControl: true)
        #expect(placement.anchor == question.integral && placement.edge == .maxY)
        #expect(placement.obstacles.isEmpty)
        let frame = HelpBubbleLayout.frame(screen: NSRect(x: 0, y: 0, width: 1440, height: 900),
            anchor: placement.anchor, question: question, preferred: placement.edge, idealWidth: 330,
            minimumWidth: 250, obstacles: placement.obstacles, measure: { _ in 180 })
        #expect(frame?.minY == question.maxY)
        #expect(frame?.intersects(source) == true)
    }

    @Test func existingPanelPlacementIsUnchangedWithoutALocalAnchorRequest() {
        let source = NSRect(x: 200, y: 180, width: 430, height: 540)
        let question = NSRect(x: 330, y: 225, width: 14, height: 14)
        let placement = HelpBubbleLayout.placement(source: source, question: question, sourceIdentifier: nil,
            preview: nil, preferred: .maxX, hasParent: false, sidebarWidth: 164)
        #expect(placement.anchor == source && placement.obstacles == [source])
    }
}
