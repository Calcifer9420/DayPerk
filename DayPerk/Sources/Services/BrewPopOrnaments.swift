import SwiftUI

enum BrewPopOrnaments {
    static func surface(_ style: BrewVisualStyle, in context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        guard size.width >= 36, size.height >= 22 else { return }
        switch style {
        case .cyberpunk: cyberpunkSurface(context: context, size: size, palette: p)
        case .anime: animeSurface(context: context, size: size, palette: p)
        case .western: BrewWesternOrnaments.surface(context: context, size: size, palette: p)
        case .persian: persianSurface(context: context, size: size, palette: p)
        default: break
        }
    }

    static func cyberpunk(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 60, h > 80 else { return }

        context.fill(polygon([CGPoint(x: 0, y: 0), CGPoint(x: w * 0.21, y: 0),
            CGPoint(x: w * 0.12, y: h * 0.17), CGPoint(x: 0, y: h * 0.17)]), with: .color(p.color.opacity(0.055)))
        for index in 0 ..< 3 {
            let x = CGFloat(7 + index * 10), bend = h * 0.22 + CGFloat(index * 16)
            let rail = [CGPoint(x: x, y: 18), CGPoint(x: x, y: bend),
                CGPoint(x: x + 13, y: bend + 13), CGPoint(x: x + 13, y: h * 0.56 - CGFloat(index * 14))]
            stroke(context, rail, p.color.opacity(0.08), width: 5)
            stroke(context, rail, p.color.opacity(index == 0 ? 0.55 : 0.27))
            let endpoint = rail[rail.count - 1]
            context.stroke(Path(ellipseIn: CGRect(x: endpoint.x - 2, y: endpoint.y - 2, width: 4, height: 4)),
                with: .color(p.color.opacity(0.55)), lineWidth: 1)
            let opposite = rail.map { CGPoint(x: w - $0.x, y: h - $0.y) }
            stroke(context, opposite, p.secondary.opacity(index == 0 ? 0.45 : 0.22))
        }
        let top = min(w * 0.26, 110)
        for offset in stride(from: CGFloat(0), to: top - 6, by: 8) {
            let x = w - top + offset
            stroke(context, [CGPoint(x: x, y: 6), CGPoint(x: x - 5, y: 13)], p.secondary.opacity(0.7), width: 2)
        }
        let baseline = h - 15
        stroke(context, [CGPoint(x: 20, y: baseline), CGPoint(x: w * 0.35, y: baseline),
            CGPoint(x: w * 0.35 + 8, y: baseline - 8), CGPoint(x: w - 24, y: baseline - 8)], p.color.opacity(0.24))
        for index in 0 ..< 13 {
            let x = CGFloat(26 + index * 5)
            if x < w * 0.3 {
                context.fill(Path(CGRect(x: x, y: h - 10, width: index.isMultiple(of: 3) ? 2 : 1, height: 4)),
                    with: .color(p.color.opacity(0.45)))
            }
        }
    }

    static func cyberpunkTrim(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 80, h > 80 else { return }
        stroke(context, [CGPoint(x: 10, y: 46), CGPoint(x: 10, y: 20), CGPoint(x: 21, y: 9),
            CGPoint(x: 80, y: 9)], p.color.opacity(0.9), width: 2)
        stroke(context, [CGPoint(x: w - 80, y: h - 9), CGPoint(x: w - 21, y: h - 9),
            CGPoint(x: w - 10, y: h - 20), CGPoint(x: w - 10, y: h - 46)], p.secondary.opacity(0.8), width: 2)
        for y in stride(from: CGFloat(105), to: h - 65, by: 48) {
            stroke(context, [CGPoint(x: 6, y: y), CGPoint(x: 10, y: y)], p.color.opacity(0.6))
            stroke(context, [CGPoint(x: w - 10, y: y + 16), CGPoint(x: w - 6, y: y + 16)], p.secondary.opacity(0.5))
        }
    }

    private static func cyberpunkSurface(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        let length = min(32, w * 0.2), cut = min(8, h * 0.2)
        stroke(context, [CGPoint(x: 4, y: min(h - 4, 18)), CGPoint(x: 4, y: cut + 4),
            CGPoint(x: cut + 4, y: 4), CGPoint(x: length, y: 4)], p.color.opacity(0.7))
        stroke(context, [CGPoint(x: w - length, y: h - 4), CGPoint(x: w - cut - 4, y: h - 4),
            CGPoint(x: w - 4, y: h - cut - 4), CGPoint(x: w - 4, y: max(4, h - 18))], p.secondary.opacity(0.6))
        if w > 180, h > 60 {
            for index in 0 ..< 3 {
                context.fill(Path(CGRect(x: w - CGFloat(22 + index * 6), y: 4, width: 3, height: 2)),
                    with: .color(p.color.opacity(0.5)))
            }
        }
    }

    static func animeTrim(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 80, h > 80 else { return }
        stroke(context, [CGPoint(x: 8, y: 52), CGPoint(x: 8, y: 8), CGPoint(x: 62, y: 8)],
            p.color.opacity(0.9), width: 2.6)
        stroke(context, [CGPoint(x: w - 62, y: h - 8), CGPoint(x: w - 8, y: h - 8), CGPoint(x: w - 8, y: h - 52)],
            p.color.opacity(0.85), width: 2.6)
        stroke(context, [CGPoint(x: 13, y: 42), CGPoint(x: 13, y: 13), CGPoint(x: 47, y: 13)],
            .white.opacity(0.95), width: 2)
        let dots = Path(CGRect(x: 5, y: h - 78, width: 12, height: 43))
        halftone(context, clip: dots, bounds: CGRect(x: 5, y: h - 78, width: 12, height: 43),
            color: p.color.opacity(0.5), spacing: 6, radius: 1)
    }

    private static func animeSurface(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        let shadow = polygon([CGPoint(x: w - 7, y: 7), CGPoint(x: w - 3, y: 3),
            CGPoint(x: w - 3, y: h - 3), CGPoint(x: 4, y: h - 3),
            CGPoint(x: 8, y: h - 7), CGPoint(x: w - 7, y: h - 7)])
        context.fill(shadow, with: .color(p.color.opacity(0.19)))
        stroke(context, [CGPoint(x: 5, y: h - 9), CGPoint(x: 5, y: 5), CGPoint(x: w - 10, y: 5)],
            .white.opacity(0.95), width: 2)
        if w > 180, h > 72 {
            let dots = Path(CGRect(x: w - 46, y: h - 12, width: 32, height: 7))
            halftone(context, clip: dots, bounds: CGRect(x: w - 46, y: h - 12, width: 32, height: 7),
                color: p.secondary.opacity(0.7), spacing: 5, radius: 0.9)
        }
    }

    static func persianTrim(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 60, h > 80 else { return }
        let outline = persianFrame(in: CGRect(x: 17, y: 17, width: w - 34, height: h - 34), cut: 7)
        context.stroke(outline, with: .color(p.color.opacity(0.44)), lineWidth: 0.7)
        for x in [CGFloat(12), w - 12] {
            for y in [CGFloat(12), h - 12] { persianTile(context, center: CGPoint(x: x, y: y), radius: 7, palette: p) }
        }
    }

    private static func persianSurface(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        let w = size.width, h = size.height
        let frame = persianFrame(in: CGRect(x: 4, y: 4, width: w - 8, height: h - 8), cut: min(5, h * 0.16))
        context.stroke(frame, with: .color(p.secondary.opacity(0.38)), lineWidth: 0.7)
        if w > 160, h > 72 {
            for center in [CGPoint(x: 9, y: 9), CGPoint(x: w - 9, y: h - 9)] {
                persianTile(context, center: center, radius: 3.7, palette: p)
            }
        }
    }

    private static func persianTile(_ context: GraphicsContext, center: CGPoint, radius: CGFloat, palette p: BrewPalette) {
        let points = (0 ..< 16).map { index -> CGPoint in
            let angle = CGFloat(index) * .pi / 8 - .pi / 2
            let r = radius * (index.isMultiple(of: 2) ? 1 : 0.7654)
            return CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        }
        let star = polygon(points)
        context.fill(star, with: .color(p.surface))
        context.stroke(star, with: .color(p.secondary.opacity(0.9)), lineWidth: 1)
        let inset = star.applying(CGAffineTransform(translationX: -center.x, y: -center.y))
            .applying(CGAffineTransform(scaleX: 0.62, y: 0.62))
            .applying(CGAffineTransform(translationX: center.x, y: center.y))
        context.stroke(inset, with: .color(Color(red: 0.98, green: 0.95, blue: 0.84).opacity(0.65)), lineWidth: 0.6)
        let core = polygon([CGPoint(x: center.x, y: center.y - 1.2), CGPoint(x: center.x + 1.2, y: center.y),
            CGPoint(x: center.x, y: center.y + 1.2), CGPoint(x: center.x - 1.2, y: center.y)])
        context.fill(core, with: .color(p.color.opacity(0.95)))
    }

    private static func persianFrame(in r: CGRect, cut: CGFloat) -> Path {
        polygon([CGPoint(x: r.minX + cut, y: r.minY), CGPoint(x: r.maxX - cut, y: r.minY),
            CGPoint(x: r.maxX, y: r.minY + cut), CGPoint(x: r.maxX, y: r.maxY - cut),
            CGPoint(x: r.maxX - cut, y: r.maxY), CGPoint(x: r.minX + cut, y: r.maxY),
            CGPoint(x: r.minX, y: r.maxY - cut), CGPoint(x: r.minX, y: r.minY + cut)])
    }

    private static func stroke(_ context: GraphicsContext, _ points: [CGPoint], _ color: Color, width: CGFloat = 1) {
        guard let first = points.first else { return }
        var path = Path(); path.move(to: first)
        points.dropFirst().forEach { path.addLine(to: $0) }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private static func polygon(_ points: [CGPoint]) -> Path {
        var path = Path(); guard let first = points.first else { return path }
        path.move(to: first); points.dropFirst().forEach { path.addLine(to: $0) }
        path.closeSubpath(); return path
    }

    private static func halftone(_ context: GraphicsContext, clip: Path, bounds: CGRect, color: Color,
                                spacing: CGFloat, radius: CGFloat) {
        var layer = context
        layer.clip(to: clip)
        for (row, y) in stride(from: bounds.minY, through: bounds.maxY, by: spacing).enumerated() {
            let offset = row.isMultiple(of: 2) ? CGFloat(0) : spacing / 2
            for x in stride(from: bounds.minX + offset, through: bounds.maxX, by: spacing) {
                layer.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(color))
            }
        }
    }
}
