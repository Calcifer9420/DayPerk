import SwiftUI

enum BrewArchitecturalOrnaments {
    static func cubistFrame(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 80, h > 80 else { return }
        let c = min(24, w * 0.055, h * 0.055)
        let depth = min(14, w * 0.032)
        let ochre = Color(red: 0.70, green: 0.53, blue: 0.31)
        let charcoal = Color(red: 0.23, green: 0.28, blue: 0.26)
        context.fill(polygon([CGPoint(x: c, y: 0), CGPoint(x: w * 0.57, y: 0),
            CGPoint(x: w * 0.57 + depth, y: depth * 0.55), CGPoint(x: depth, y: depth)]),
            with: .color(ochre))
        context.fill(polygon([CGPoint(x: w * 0.57, y: 0), CGPoint(x: w - c * 0.5, y: 0),
            CGPoint(x: w - depth, y: depth), CGPoint(x: w * 0.57 + depth, y: depth * 0.55)]),
            with: .color(palette.secondary))
        context.fill(polygon([CGPoint(x: 0, y: c), CGPoint(x: c, y: 0), CGPoint(x: depth, y: depth),
            CGPoint(x: depth * 0.72, y: h * 0.34), CGPoint(x: 0, y: h * 0.39)]),
            with: .color(palette.surface.opacity(0.85)))
        context.fill(polygon([CGPoint(x: 0, y: h * 0.39), CGPoint(x: depth * 0.72, y: h * 0.34),
            CGPoint(x: depth, y: h * 0.69), CGPoint(x: 0, y: h * 0.73)]), with: .color(ochre))
        context.fill(polygon([CGPoint(x: 0, y: h * 0.73), CGPoint(x: depth, y: h * 0.69),
            CGPoint(x: depth, y: h - depth), CGPoint(x: 0, y: h)]), with: .color(palette.secondary))
        context.fill(polygon([CGPoint(x: w - c * 0.5, y: 0), CGPoint(x: w, y: c * 0.6),
            CGPoint(x: w, y: h * 0.51), CGPoint(x: w - depth, y: h * 0.46),
            CGPoint(x: w - depth, y: depth)]), with: .color(charcoal))
        context.fill(polygon([CGPoint(x: w - depth, y: h * 0.46), CGPoint(x: w, y: h * 0.51),
            CGPoint(x: w, y: h - c * 1.1), CGPoint(x: w - c * 0.85, y: h),
            CGPoint(x: w - depth, y: h - depth)]), with: .color(palette.color))
        context.fill(polygon([CGPoint(x: 0, y: h), CGPoint(x: depth, y: h - depth),
            CGPoint(x: w * 0.38, y: h - depth * 0.65), CGPoint(x: w * 0.42, y: h)]),
            with: .color(charcoal))
        context.fill(polygon([CGPoint(x: w * 0.38, y: h - depth * 0.65), CGPoint(x: w - depth, y: h - depth),
            CGPoint(x: w - c * 0.85, y: h), CGPoint(x: w * 0.42, y: h)]), with: .color(ochre))
        context.fill(polygon([CGPoint(x: depth, y: depth), CGPoint(x: w - depth, y: depth),
            CGPoint(x: w - depth - 2, y: depth + 2), CGPoint(x: depth + 2, y: depth + 2)]),
            with: .color(.black.opacity(0.22)))
        context.fill(polygon([CGPoint(x: w - depth, y: depth), CGPoint(x: w - depth, y: h - depth),
            CGPoint(x: w - depth - 2, y: h - depth - 2), CGPoint(x: w - depth - 2, y: depth + 2)]),
            with: .color(.black.opacity(0.24)))
    }

    static func gothicSurface(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 24, h > 24 else { return }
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
    }

    static func cubistSurface(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 24, h > 24 else { return }
        let span = min(76, w * 0.27), edge = min(7, h * 0.08)
        let ochre = Color(red: 0.72, green: 0.53, blue: 0.27)
        if w > 160, h > 60 {
            context.fill(polygon([CGPoint(x: w * 0.63, y: 0), CGPoint(x: w, y: 0),
                CGPoint(x: w, y: h * 0.64), CGPoint(x: w * 0.78, y: h * 0.43)]),
                with: .color(ochre.opacity(0.18)))
            context.fill(polygon([CGPoint(x: w * 0.56, y: h), CGPoint(x: w * 0.78, y: h * 0.43),
                CGPoint(x: w, y: h * 0.64), CGPoint(x: w, y: h)]),
                with: .color(palette.secondary.opacity(0.12)))
        }
        context.fill(polygon([.zero, CGPoint(x: span, y: 0),
            CGPoint(x: span * 0.64, y: edge), CGPoint(x: 0, y: edge * 1.4)]), with: .color(ochre))
        context.fill(polygon([CGPoint(x: span * 0.64, y: edge), CGPoint(x: span, y: 0),
            CGPoint(x: span * 1.6, y: 0), CGPoint(x: span * 1.15, y: edge * 0.65)]),
            with: .color(palette.secondary.opacity(0.86)))
        context.fill(polygon([CGPoint(x: 0, y: edge), CGPoint(x: 4, y: edge * 1.4),
            CGPoint(x: 6, y: h * 0.67), CGPoint(x: 0, y: h)]), with: .color(palette.color.opacity(0.66)))
        context.fill(polygon([CGPoint(x: w - span * 0.7, y: h), CGPoint(x: w, y: h - edge * 3),
            CGPoint(x: w, y: h), CGPoint(x: w - span * 0.7, y: h)]), with: .color(ochre.opacity(0.82)))
        context.fill(polygon([CGPoint(x: w - span, y: h), CGPoint(x: w - span * 0.52, y: h - edge),
            CGPoint(x: w, y: h - edge * 3), CGPoint(x: w - span * 0.7, y: h)]),
            with: .color(palette.secondary.opacity(0.70)))
    }

    static func decoSurface(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 24, h > 24 else { return }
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
