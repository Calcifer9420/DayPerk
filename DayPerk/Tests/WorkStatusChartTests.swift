import SwiftUI
import Testing
@testable import DayPerk

struct WorkStatusChartTests {
    @Test func hoverAndKeyboardFocusTemporarilyOverrideClickedSelection() {
        let segment = UUID()
        var focus = WorkStatusChartFocus()
        focus.select(status: "focus", segment: segment)
        #expect(focus.statusID == "focus" && focus.segmentID == segment)
        focus.hoveredStatus = "rest"
        #expect(focus.statusID == "rest" && focus.segmentID == nil)
        focus.hoveredStatus = nil
        focus.keyboardStatus = "busy"
        #expect(focus.statusID == "busy" && focus.segmentID == nil)
        focus.keyboardStatus = nil
        #expect(focus.statusID == "focus" && focus.segmentID == segment)
        focus.select(status: "focus", segment: segment)
        #expect(focus.statusID == nil && focus.segmentID == nil)
        focus.select(status: "rest")
        focus.select(status: nil)
        #expect(focus.statusID == nil)
    }

    @Test func skinCatalogExplicitlyCoversEveryRegisteredChartMaterial() {
        #expect(BrewVisualStyle.custom.skin.chartTreatment == .plain)
        #expect(BrewVisualStyle.presets.allSatisfy { $0.skin.chartTreatment != .plain })
        #expect(Set(BrewVisualStyle.allCases.map(\.skin.chartTreatment)) == Set(WorkStatusChartTreatment.allCases))
        #expect(Set(BrewVisualStyle.allCases.map(\.id)).count == BrewVisualStyle.allCases.count)
    }

    @Test func themedRingGeometryKeepsTheHoleAndTheSameStatusAngles() {
        let frame = CGRect(x: 0, y: 0, width: 190, height: 190)
        for treatment in WorkStatusChartTreatment.allCases {
            let path = WorkStatusRingSlice(start: 0, end: 0.5, treatment: treatment).path(in: frame)
            #expect(path.contains(CGPoint(x: 167, y: 95)))
            #expect(!path.contains(CGPoint(x: 95, y: 95)))
            #expect(!path.contains(CGPoint(x: 23, y: 95)))
            #expect(frame.contains(path.boundingRect))
        }
        for treatment in WorkStatusChartTreatment.allCases {
            #expect(WorkStatusRingSlice(start: 0.5, end: 0.5, treatment: treatment).path(in: frame).isEmpty)
            for (start, end) in [(0.0, 0.0001), (0.4999, 0.5), (0.5, 0.5001), (0.9999, 1.0), (0.0, 1.0)] {
                let path = WorkStatusRingSlice(start: start, end: end, treatment: treatment).path(in: frame)
                #expect(!path.isEmpty)
                #expect(frame.contains(path.boundingRect))
                #expect(!path.contains(CGPoint(x: frame.midX, y: frame.midY)))
            }
        }
    }

    @Test func woodblockTimelineUsesAFlatPrintEdgeWithoutChangingSegmentWidth() {
        for width in [5.0, 22.0, 80.0, 500.0] {
            let frame = CGRect(x: 17, y: 9, width: width, height: 22)
            let path = WorkStatusTimelinePiece(treatment: .woodblock).path(in: frame)
            #expect(path.boundingRect == frame)
            for fraction in [0.2, 0.5, 0.8] {
                #expect(path.contains(CGPoint(x: frame.minX + width * fraction, y: frame.minY + 0.1)))
                #expect(path.contains(CGPoint(x: frame.minX + width * fraction, y: frame.maxY - 0.1)))
            }
        }
    }

    @Test func timelineTreatmentsKeepVeryShortSegmentsInsideTheirBounds() {
        for width in [0.5, 1.0, 5.0, 80.0, 500.0] {
            for origin in [CGPoint.zero, CGPoint(x: 17, y: 9)] {
                let frame = CGRect(origin: origin, size: CGSize(width: width, height: 22))
                for treatment in WorkStatusChartTreatment.allCases {
                    let path = WorkStatusTimelinePiece(treatment: treatment).path(in: frame)
                    #expect(frame.contains(path.boundingRect))
                    #expect(!path.isEmpty)
                }
            }
        }
    }
}
