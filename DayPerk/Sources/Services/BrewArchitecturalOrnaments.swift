import SwiftUI

enum BrewArchitecturalOrnaments {
    static func surface(_ style: BrewVisualStyle, in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 24, h > 24 else { return }
        switch style {
        case .gothic:
            for x in [CGFloat(6), w - 6] {
                var rib = Path(); rib.move(to: CGPoint(x: x, y: 14)); rib.addLine(to: CGPoint(x: x, y: h - 14))
                context.stroke(rib, with: .color(palette.secondary.opacity(0.28)), lineWidth: 0.75)
            }
            for corner in [CGPoint(x: 8, y: 8), CGPoint(x: w - 8, y: h - 8)] {
                let sign: CGFloat = corner.x < w / 2 ? 1 : -1
                var shoulder = Path(); shoulder.move(to: CGPoint(x: corner.x, y: corner.y + sign * 15))
                shoulder.addQuadCurve(to: CGPoint(x: corner.x + sign * 12, y: corner.y),
                    control: CGPoint(x: corner.x, y: corner.y + sign * 3))
                shoulder.addLine(to: CGPoint(x: corner.x + sign * 30, y: corner.y))
                context.stroke(shoulder, with: .color(palette.color.opacity(0.58)), lineWidth: 0.9)
            }
        case .cubism:

            let fold = min(12, w * 0.055, h * 0.18)
            let top = polygon([CGPoint(x: 0, y: 0), CGPoint(x: fold * 2.8, y: 0),
                CGPoint(x: fold * 1.4, y: fold * 0.55), CGPoint(x: 0, y: fold)])
            let bottom = polygon([CGPoint(x: w - fold * 2, y: h), CGPoint(x: w, y: h - fold * 1.2),
                CGPoint(x: w, y: h), CGPoint(x: w - fold * 2, y: h)])
            context.fill(top, with: .color(palette.secondary.opacity(0.22)))
            context.fill(bottom, with: .color(palette.color.opacity(0.18)))
            var paperEdge = Path(); paperEdge.move(to: CGPoint(x: 5, y: fold + 3))
            paperEdge.addLine(to: CGPoint(x: fold * 2.8, y: 3))
            context.stroke(paperEdge, with: .color(palette.color.opacity(0.36)), lineWidth: 0.7)
        case .artDeco:
            for corner in [CGPoint(x: 8, y: 8), CGPoint(x: w - 8, y: h - 8)] {
                let sign: CGFloat = corner.x < w / 2 ? 1 : -1
                for inset in [CGFloat(0), 4] {
                    var key = Path(); key.move(to: CGPoint(x: corner.x + sign * inset, y: corner.y + sign * (17 + inset)))
                    key.addLine(to: CGPoint(x: corner.x + sign * inset, y: corner.y + sign * inset))
                    key.addLine(to: CGPoint(x: corner.x + sign * (26 + inset), y: corner.y + sign * inset))
                    context.stroke(key, with: .color(palette.color.opacity(0.65)), lineWidth: 0.85)
                }
            }
            context.fill(diamond(center: CGPoint(x: w / 2, y: 5), radius: 2.5), with: .color(palette.color.opacity(0.80)))
        default: break
        }
    }

    private static func diamond(center: CGPoint, radius: CGFloat) -> Path {
        var p = Path(); p.move(to: CGPoint(x: center.x, y: center.y - radius))
        p.addLine(to: CGPoint(x: center.x + radius, y: center.y)); p.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        p.addLine(to: CGPoint(x: center.x - radius, y: center.y)); p.closeSubpath(); return p
    }

    private static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path(); guard let first = points.first else { return path }
        path.move(to: first); points.dropFirst().forEach { path.addLine(to: $0) }
        path.closeSubpath(); return path
    }
}
