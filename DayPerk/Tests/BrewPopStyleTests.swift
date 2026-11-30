import SwiftUI
import Testing
@testable import DayPerk

struct BrewPopStyleTests {
    @Test func decorativeContoursStayInsideControlsAndKeepTheCenterClickable() {
        for style in [BrewVisualStyle.cyberpunk, .anime, .western, .gothic, .cubism] {
            for size in [CGSize(width: 44, height: 24), CGSize(width: 150, height: 28), CGSize(width: 430, height: 600)] {
                let bounds = CGRect(origin: CGPoint(x: 11, y: 7), size: size)
                let path = BrewContour(style: style, radius: 12).path(in: bounds)
                #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
                #expect(path.contains(CGPoint(x: bounds.midX, y: bounds.midY)))
            }
        }
    }

    @Test func gothicWindowKeepsItsCenterAndCutsOutTheTowerCorners() {
        let bounds = CGRect(x: 0, y: 0, width: 430, height: 700)
        let outline = BrewPanelOutline(style: .gothic).path(in: bounds)
        #expect(bounds.contains(outline.boundingRect))
        #expect(outline.contains(CGPoint(x: 215, y: 350)))
        #expect(!outline.contains(CGPoint(x: 0, y: 0)))
        #expect(!outline.contains(CGPoint(x: 430, y: 0)))
        #expect(outline.contains(CGPoint(x: 215, y: 5)))
    }

    @Test func themedPanelOutlinesKeepContentAndStayInsideWindowBounds() {
        for style in BrewVisualStyle.allCases {
            for height in [CGFloat(420), 700] {
                let bounds = CGRect(x: 7, y: 11, width: 430, height: height)
                let outline = BrewPanelOutline(style: style).path(in: bounds)
                #expect(bounds.insetBy(dx: -0.01, dy: -0.01).contains(outline.boundingRect))
                for point in [CGPoint(x: bounds.midX, y: bounds.midY),
                    CGPoint(x: bounds.minX + 22, y: bounds.minY + 60),
                    CGPoint(x: bounds.maxX - 22, y: bounds.maxY - 30)] {
                    #expect(outline.contains(point), Comment(rawValue: style.rawValue))
                }
            }
        }
    }
}
