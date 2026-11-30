import AppKit
import SwiftUI

struct HelpBubblePointer: Equatable {
    enum Edge { case left, right, top, bottom }
    static let inset: CGFloat = 10
    var edge: Edge
    var offset: CGFloat

    static func make(frame: NSRect, question: NSRect) -> HelpBubblePointer {
        let edge: Edge
        if question.maxX <= frame.minX + 0.5 { edge = .left }
        else if question.minX >= frame.maxX - 0.5 { edge = .right }
        else if question.maxY <= frame.minY + 0.5 { edge = .bottom }
        else { edge = .top }
        let vertical = edge == .left || edge == .right
        let length = vertical ? frame.height : frame.width
        let desired = vertical ? frame.maxY - question.midY : question.midX - frame.minX
        return HelpBubblePointer(edge: edge, offset: min(max(28, desired), max(28, length - 28)))
    }

    func tip(in size: CGSize) -> CGPoint {
        switch edge {
        case .left: CGPoint(x: 0.5, y: offset)
        case .right: CGPoint(x: size.width - 0.5, y: offset)
        case .top: CGPoint(x: offset, y: 0.5)
        case .bottom: CGPoint(x: offset, y: size.height - 0.5)
        }
    }
}

struct BrewHelpBubbleShape: Shape {
    var style: BrewVisualStyle
    var radius: CGFloat
    var pointer: HelpBubblePointer?
    func path(in rect: CGRect) -> Path {
        guard let pointer else { return BrewContour(style: style, radius: radius).path(in: rect) }
        let body = rect.insetBy(dx: HelpBubblePointer.inset, dy: HelpBubblePointer.inset)
        let tip = pointer.tip(in: rect.size)
        let half: CGFloat = 7
        var triangle = Path()
        triangle.move(to: tip)
        switch pointer.edge {
        case .left:
            triangle.addLine(to: CGPoint(x: body.minX + 1, y: pointer.offset - half))
            triangle.addLine(to: CGPoint(x: body.minX + 1, y: pointer.offset + half))
        case .right:
            triangle.addLine(to: CGPoint(x: body.maxX - 1, y: pointer.offset - half))
            triangle.addLine(to: CGPoint(x: body.maxX - 1, y: pointer.offset + half))
        case .top:
            triangle.addLine(to: CGPoint(x: pointer.offset - half, y: body.minY + 1))
            triangle.addLine(to: CGPoint(x: pointer.offset + half, y: body.minY + 1))
        case .bottom:
            triangle.addLine(to: CGPoint(x: pointer.offset - half, y: body.maxY - 1))
            triangle.addLine(to: CGPoint(x: pointer.offset + half, y: body.maxY - 1))
        }
        triangle.closeSubpath()
        return BrewContour(style: style, radius: radius).path(in: body).union(triangle)
    }
}

enum HelpBubbleLayout {
    static func preferencesHeaderObstacles(source: NSRect, question: NSRect, sidebarWidth: CGFloat) -> [NSRect] {
        let sidebar = NSRect(x: source.minX, y: source.minY, width: min(sidebarWidth, source.width), height: source.height)
        let heading = NSRect(x: sidebar.maxX, y: question.minY,
            width: max(0, question.minX - sidebar.maxX), height: question.height)
        return [sidebar, heading]
    }

    static func hoverBridge(question: NSRect, frame: NSRect, pointer: HelpBubblePointer) -> Path {
        let tip = pointer.tip(in: frame.size)
        var end = CGPoint(x: frame.minX + tip.x, y: frame.maxY - tip.y)
        let reach = HelpBubblePointer.inset + 4
        switch pointer.edge {
        case .left: end.x += reach
        case .right: end.x -= reach
        case .top: end.y -= reach
        case .bottom: end.y += reach
        }
        var line = Path()
        line.move(to: CGPoint(x: question.midX, y: question.midY)); line.addLine(to: end)
        return line.strokedPath(StrokeStyle(lineWidth: max(24, min(32, max(question.width, question.height) + 8)), lineCap: .round))
    }

    static func frame(screen: NSRect, anchor: NSRect, question: NSRect, preferred: NSRectEdge? = nil,
                      idealWidth: CGFloat, minimumWidth: CGFloat, obstacles: [NSRect],
                      allowsLocalFallback: Bool = false,
                      measure: (CGFloat) -> CGFloat) -> NSRect? {
        guard screen.width > 0, screen.height > 0 else { return nil }
        let preferred = preferred ?? (question.midX < anchor.midX ? .minX : .maxX)
        let opposite: NSRectEdge = preferred == .maxX ? .minX : preferred == .minX ? .maxX : preferred == .maxY ? .minY : .maxY
        var edges = [preferred, opposite, .maxX, .minX, .minY, .maxY]
        var visited: Set<UInt> = []
        edges = edges.filter { visited.insert($0.rawValue).inserted }
        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { min(max(low, value), max(low, high)) }
        func localFrame() -> NSRect? {
            let width = min(idealWidth, screen.width)
            guard width >= minimumWidth else { return nil }
            let naturalHeight = measure(width)
            let above = screen.maxY - question.maxY, below = question.minY - screen.minY
            let verticalEdges: [NSRectEdge] = above >= naturalHeight || above >= below ? [.maxY, .minY] : [.minY, .maxY]
            let x = clamp(preferred == .minX ? anchor.minX : anchor.maxX - width, screen.minX, screen.maxX - width)

            let otherObstacles = obstacles.filter { $0 != anchor }
            for edge in verticalEdges {
                let available = edge == .maxY ? above : below
                guard available >= min(96, naturalHeight) else { continue }
                let height = min(naturalHeight, available)
                let y = edge == .maxY ? question.maxY : question.minY - height
                let frame = NSRect(x: x, y: y, width: width, height: height)
                if screen.contains(frame), !question.intersects(frame), otherObstacles.allSatisfy({ !$0.intersects(frame) }) {
                    return frame
                }
            }
            return nil
        }
        for edge in edges {
            let horizontal = edge == .minX || edge == .maxX
            let available = horizontal ? (edge == .maxX ? screen.maxX - anchor.maxX : anchor.minX - screen.minX) : screen.width
            let width = min(idealWidth, available)
            guard width >= minimumWidth else { continue }
            let naturalHeight = measure(width)
            let verticalSpace = horizontal ? screen.height : edge == .maxY ? screen.maxY - anchor.maxY : anchor.minY - screen.minY
            guard verticalSpace >= min(96, naturalHeight) else { continue }
            let height = min(naturalHeight, verticalSpace)
            let xValues: [CGFloat] = horizontal ? [edge == .maxX ? anchor.maxX : anchor.minX - width] :
                [clamp(question.midX - width / 2, screen.minX, screen.maxX - width),
                 clamp(anchor.minX, screen.minX, screen.maxX - width), clamp(anchor.maxX - width, screen.minX, screen.maxX - width)]
            let y = horizontal ? clamp(question.midY - height / 2, screen.minY, screen.maxY - height) :
                edge == .maxY ? anchor.maxY : anchor.minY - height
            for x in xValues {
                let frame = NSRect(x: x, y: y, width: width, height: height)
                if screen.contains(frame), obstacles.allSatisfy({ !$0.intersects(frame) }) { return frame }
            }
        }
        return allowsLocalFallback ? localFrame() : nil
    }
}

final class HelpBubblePanel: NSPanel {
    var pointer: HelpBubblePointer?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
