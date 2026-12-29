import SwiftUI

struct BrewParchmentOutline: Shape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        guard rect.width.isFinite, rect.height.isFinite, rect.width > 0, rect.height > 0,
              rect.width <= 32768, rect.height <= 32768 else { return Path() }
        let amount = min(max(0, inset), min(rect.width, rect.height) / 3)
        let box = rect.insetBy(dx: amount, dy: amount)
        let scale = min(1, min(box.width, box.height) / 180)
        let x = box.minX, y = box.minY, w = box.width, h = box.height
        var path = Path()
        path.move(to: CGPoint(x: x + 6 * scale, y: y))
        path.addLine(to: CGPoint(x: x + w - 7 * scale, y: y))
        path.addQuadCurve(to: CGPoint(x: x + w, y: y + 7 * scale), control: CGPoint(x: x + w, y: y))
        path.addLine(to: CGPoint(x: x + w, y: y + h - 82 * scale))
        Self.appendLowerWear(to: &path, in: box, scale: scale)
        let fold = BrewParchmentFold(rect: box)
        path.addLine(to: fold.hingePoints.last!)
        for point in fold.hingePoints.reversed().dropFirst() { path.addLine(to: point) }
        path.addLine(to: CGPoint(x: x, y: y + 118 * scale))
        path.addCurve(to: CGPoint(x: x + 1.2 * scale, y: y + 106 * scale),
            control1: CGPoint(x: x, y: y + 112 * scale), control2: CGPoint(x: x + 2.4 * scale, y: y + 111 * scale))
        path.addCurve(to: CGPoint(x: x, y: y + 93 * scale),
            control1: CGPoint(x: x + 2.8 * scale, y: y + 100 * scale), control2: CGPoint(x: x, y: y + 99 * scale))
        path.addLine(to: CGPoint(x: x, y: y + 50 * scale))
        path.addCurve(to: CGPoint(x: x + 2.5 * scale, y: y + 39 * scale),
            control1: CGPoint(x: x, y: y + 44 * scale), control2: CGPoint(x: x + 3.5 * scale, y: y + 43 * scale))
        path.addCurve(to: CGPoint(x: x, y: y + 30 * scale),
            control1: CGPoint(x: x + 1.8 * scale, y: y + 35 * scale), control2: CGPoint(x: x, y: y + 35 * scale))
        path.addLine(to: CGPoint(x: x, y: y + 6 * scale))
        path.addQuadCurve(to: CGPoint(x: x + 6 * scale, y: y), control: CGPoint(x: x, y: y))
        path.closeSubpath()
        return path
    }

    static func wornBoundary(in rect: CGRect, scale: CGFloat = 1) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - 82 * scale))
        appendLowerWear(to: &path, in: rect, scale: scale)
        return path
    }

    private static func appendLowerWear(to path: inout Path, in rect: CGRect, scale: CGFloat) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.maxX - x * scale, y: rect.maxY - y * scale)
        }
        path.addQuadCurve(to: p(1.8, 76), control: p(0, 78))
        path.addCurve(to: p(3.6, 70), control1: p(5.8, 75), control2: p(1.1, 72))
        path.addCurve(to: p(0, 61), control1: p(3, 65), control2: p(0, 65))
        path.addLine(to: p(0, 48))
        path.addCurve(to: p(4, 41), control1: p(0, 43), control2: p(3, 45))
        path.addCurve(to: p(7.5, 35.8), control1: p(6, 39), control2: p(8.9, 39))
        path.addCurve(to: p(4, 30), control1: p(7.8, 32), control2: p(5.3, 32))
        path.addQuadCurve(to: p(3, 26), control: p(1, 28.4))
        path.addCurve(to: p(6.5, 23.4), control1: p(4.3, 23.8), control2: p(4, 24))
        path.addCurve(to: p(9.3, 18.9), control1: p(10.6, 23.2), control2: p(11.4, 21.7))
        path.addCurve(to: p(7.8, 16), control1: p(8, 18.7), control2: p(6.7, 17.7))
        path.addCurve(to: p(12.8, 10.2), control1: p(10.6, 13.8), control2: p(11.9, 13.5))
        path.addQuadCurve(to: p(11.5, 7.2), control: p(14.1, 7.1))
        path.addCurve(to: p(17.4, 4), control1: p(13.5, 5.7), control2: p(15.2, 3.2))
        path.addCurve(to: p(24.5, 4.9), control1: p(19.8, 2.6), control2: p(21.4, 7))
        path.addCurve(to: p(30.2, 1.5), control1: p(28, 4.8), control2: p(29.5, 3.4))
        path.addQuadCurve(to: p(35, 0), control: p(31.2, 0))
        path.addLine(to: p(41, 0))
        path.addCurve(to: p(46, 2.9), control1: p(43, 0), control2: p(44, 3.8))
        path.addCurve(to: p(53.7, 7.2), control1: p(49.4, 2), control2: p(50.4, 7.5))
        path.addCurve(to: p(62.4, 6), control1: p(56.5, 8.7), control2: p(60, 7.8))
        path.addCurve(to: p(67.8, 1.4), control1: p(65.6, 5.1), control2: p(66, 0.9))
        path.addQuadCurve(to: p(74, 0), control: p(70.5, 1.9))
    }

    static func unit(_ index: Int, _ salt: Int) -> CGFloat {
        var value = UInt64(bitPattern: Int64(index + 1)) &* 2862933555777941757
            &+ UInt64(salt + 1) &* 3037000493
        value = (value ^ (value >> 17)) &* 3202034522624059733
        return CGFloat(value & 0xFFFFFF) / CGFloat(0xFFFFFF)
    }
}

struct BrewParchmentFold {
    var rect: CGRect
    var scale: CGFloat { min(1, min(rect.width, rect.height) / 180) }

    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: rect.minX + x * scale, y: rect.maxY - y * scale)
    }

    var hingePoints: [CGPoint] {
        [point(0, 12), point(8.5, 10.3), point(17, 7.1), point(25, 6.3), point(33, 3.2), point(46, 0)]
    }

    var hinge: Path {
        Path { path in
            path.move(to: hingePoints[0])
            for point in hingePoints.dropFirst() { path.addLine(to: point) }
        }
    }

    var reflectedCorner: CGPoint {
        let width: CGFloat = 46, height: CGFloat = 12
        return point(2 * width * height * height / (width * width + height * height),
            2 * width * width * height / (width * width + height * height))
    }

    var freeEdge: Path {
        Path { path in
            path.move(to: point(46, 0))
            path.addCurve(to: point(6.2, 21.8), control1: point(34, 6.6), control2: point(15.2, 20.4))
            path.addQuadCurve(to: point(4.8, 20.9), control: reflectedCorner)
            path.addCurve(to: point(0, 12), control1: point(2.6, 18.7), control2: point(0.8, 14.2))
        }
    }

    var backside: Path {
        Path { path in
            path.move(to: hingePoints[0])
            for point in hingePoints.dropFirst() { path.addLine(to: point) }
            path.addCurve(to: point(6.2, 21.8), control1: point(34, 6.6), control2: point(15.2, 20.4))
            path.addQuadCurve(to: point(4.8, 20.9), control: reflectedCorner)
            path.addCurve(to: point(0, 12), control1: point(2.6, 18.7), control2: point(0.8, 14.2))
            path.closeSubpath()
        }
    }
}

struct BrewParchmentEdge: View {
    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
                  size.width <= 32768, size.height <= 32768 else { return }
            let rect = CGRect(origin: .zero, size: size)
            let scale = min(1, min(size.width, size.height) / 180)
            let outline = BrewParchmentOutline().path(in: rect)
            let umber = Color(red: 0.48, green: 0.32, blue: 0.16)
            let honey = Color(red: 0.71, green: 0.51, blue: 0.25)
            context.clip(to: outline)
            Self.drawCornerWrinkles(in: &context, size: size)
            let patches: [(CGRect, Double)] = [
                (CGRect(x: -20, y: 12, width: 48, height: 132), 0.28),
                (CGRect(x: 106, y: -14, width: 190, height: 35), 0.22),
                (CGRect(x: -15, y: size.height * 0.47, width: 42, height: 108), 0.30),
                (CGRect(x: size.width - 25, y: size.height * 0.30, width: 44, height: 118), 0.27),
                (CGRect(x: size.width - 29, y: size.height - 188, width: 54, height: 202), 0.30),
                (CGRect(x: size.width - 192, y: size.height - 23, width: 181, height: 45), 0.28),
                (CGRect(x: size.width * 0.18, y: size.height - 15, width: 132, height: 31), 0.25),
            ]
            for (index, patch) in patches.enumerated() {
                var pigment = context
                pigment.translateBy(x: patch.0.midX, y: patch.0.midY)
                pigment.scaleBy(x: patch.0.width / 2, y: patch.0.height / 2)
                pigment.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                    with: .radialGradient(Gradient(colors: [honey.opacity(patch.1), honey.opacity(patch.1 * 0.34), .clear]),
                        center: .zero, startRadius: 0, endRadius: 1))
                for speck in 0 ..< 7 {
                    let along = BrewParchmentOutline.unit(speck, index + 23)
                    let across = BrewParchmentOutline.unit(speck, index + 41)
                    let x = patch.0.minX + patch.0.width * across
                    let y = patch.0.minY + patch.0.height * along
                    let radius = 2.0 + BrewParchmentOutline.unit(speck, index + 71) * 3.4
                    let fade = max(0, 1 - hypot((across - 0.5) * 2, (along - 0.5) * 2))
                    var stain = context
                    stain.addFilter(.blur(radius: 1.1))
                    stain.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius * 0.45,
                        width: radius * 2, height: radius * 0.9)), with: .color(umber.opacity(fade * 0.10)))
                }
                for fiber in 0 ..< 78 {
                    let along = BrewParchmentOutline.unit(fiber, index + 53)
                    let across = BrewParchmentOutline.unit(fiber, index + 137)
                    let x = patch.0.minX + patch.0.width * across
                    let y = patch.0.minY + patch.0.height * along
                    let dx = (BrewParchmentOutline.unit(fiber, index + 191) - 0.5) * 5
                    let length = 1.4 + BrewParchmentOutline.unit(fiber, index + 257) * 5.5
                    let fade = max(0, 1 - hypot((across - 0.5) * 2, (along - 0.5) * 2))
                    var thread = Path()
                    thread.move(to: CGPoint(x: x, y: y))
                    thread.addQuadCurve(to: CGPoint(x: x + dx, y: y + length),
                        control: CGPoint(x: x + dx * 0.7 + 0.6, y: y + length * 0.35))
                    context.stroke(thread, with: .color(fiber.isMultiple(of: 2) ? umber.opacity(fade * 0.23) : .white.opacity(fade * 0.40)),
                        style: StrokeStyle(lineWidth: fiber.isMultiple(of: 2) ? 0.38 : 0.48, lineCap: .round))
                    if fiber.isMultiple(of: 19) {
                        var crease = Path()
                        crease.move(to: CGPoint(x: x - 1.3, y: y - length * 0.3))
                        crease.addLine(to: CGPoint(x: x + 1.2, y: y + length * 0.55))
                        crease.addLine(to: CGPoint(x: x + dx * 0.7, y: y + length * 1.35))
                        crease.move(to: CGPoint(x: x + 1.2, y: y + length * 0.55))
                        crease.addLine(to: CGPoint(x: x + 3.2, y: y + length * 0.75))
                        context.stroke(crease, with: .color(umber.opacity(fade * 0.25)),
                            style: StrokeStyle(lineWidth: 0.42, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            let boundary = BrewParchmentOutline.wornBoundary(in: rect, scale: scale)
            var discoloration = context
            discoloration.addFilter(.blur(radius: 1.7))
            discoloration.stroke(boundary, with: .color(honey.opacity(0.21)), lineWidth: 5.5 * scale)
            context.stroke(boundary, with: .color(umber.opacity(0.24)), lineWidth: 0.45 * scale)
            for index in 0 ..< 49 {
                let t = 0.015 + BrewParchmentOutline.unit(index, 317) * 0.97
                guard let point = boundary.trimmedPath(from: 0, to: t).currentPoint,
                      let ahead = boundary.trimmedPath(from: 0, to: min(1, t + 0.002)).currentPoint else { continue }
                let tangent = CGVector(dx: ahead.x - point.x, dy: ahead.y - point.y)
                let magnitude = hypot(tangent.dx, tangent.dy)
                guard magnitude > 0 else { continue }
                let length = (0.6 + BrewParchmentOutline.unit(index, 443) * 2.8) * scale
                let inward = CGVector(dx: -tangent.dy / magnitude, dy: tangent.dx / magnitude)
                let lean = (BrewParchmentOutline.unit(index, 487) - 0.5) * 0.8
                var fiber = Path()
                fiber.move(to: point)
                fiber.addQuadCurve(to: CGPoint(x: point.x + inward.dx * length + tangent.dx * lean,
                    y: point.y + inward.dy * length + tangent.dy * lean),
                    control: CGPoint(x: point.x + inward.dx * length * 0.4, y: point.y + inward.dy * length * 0.4))
                context.stroke(fiber, with: .color(index.isMultiple(of: 4) ? umber.opacity(0.19) : .white.opacity(0.48)),
                    style: StrokeStyle(lineWidth: 0.45 * scale, lineCap: .round))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private static func drawCornerWrinkles(in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let scale = min(1, min(w, h) / 180)
        let wrinkles: [[CGPoint]] = [
            [CGPoint(x: 0, y: 58 * scale), CGPoint(x: 9 * scale, y: 63 * scale), CGPoint(x: 16 * scale, y: 73 * scale)],
            [CGPoint(x: 0, y: h * 0.51), CGPoint(x: 8 * scale, y: h * 0.51 - 6 * scale),
                CGPoint(x: 16 * scale, y: h * 0.51 + 3 * scale)],
            [CGPoint(x: w, y: h * 0.36), CGPoint(x: w - 8 * scale, y: h * 0.36 - 7 * scale),
                CGPoint(x: w - 16 * scale, y: h * 0.36 + 2 * scale)],
            [CGPoint(x: w * 0.24, y: h), CGPoint(x: w * 0.24 + 5 * scale, y: h - 8 * scale),
                CGPoint(x: w * 0.24 + 13 * scale, y: h - 15 * scale)],
            [CGPoint(x: w, y: h - 128 * scale), CGPoint(x: w - 7 * scale, y: h - 120 * scale),
                CGPoint(x: w - 16 * scale, y: h - 128 * scale)],
        ]
        let shade = Color(red: 0.40, green: 0.32, blue: 0.22)
        let light = Color(red: 1, green: 0.97, blue: 0.86)
        for points in wrinkles {
            let path = Path { path in
                path.move(to: points[0]); path.addLine(to: points[1]); path.addLine(to: points[2])
            }
            let shadow = GraphicsContext.Shading.linearGradient(Gradient(colors: [shade.opacity(0.15), shade.opacity(0.22), .clear]),
                startPoint: points[0], endPoint: points[2])
            var hollow = context
            hollow.addFilter(.blur(radius: 0.7))
            hollow.stroke(path, with: shadow, style: StrokeStyle(lineWidth: 2.4 * scale, lineCap: .round, lineJoin: .round))
            let highlight = GraphicsContext.Shading.linearGradient(Gradient(colors: [light.opacity(0.30), light.opacity(0.48), .clear]),
                startPoint: points[0], endPoint: points[2])
            context.stroke(path.offsetBy(dx: -0.65 * scale, dy: -0.45 * scale), with: highlight,
                style: StrokeStyle(lineWidth: 1.0 * scale, lineCap: .round, lineJoin: .round))
        }
        let fold = BrewParchmentFold(rect: CGRect(origin: .zero, size: size))
        var lifted = context
        lifted.addFilter(.shadow(color: shade.opacity(0.29), radius: 0.85, x: 0.5, y: -0.65))
        lifted.fill(fold.backside, with: .linearGradient(Gradient(stops: [
            .init(color: Color(red: 0.98, green: 0.93, blue: 0.81), location: 0),
            .init(color: Color(red: 0.95, green: 0.88, blue: 0.71), location: 0.58),
            .init(color: Color(red: 0.74, green: 0.63, blue: 0.46), location: 1),
        ]), startPoint: fold.point(3, 13), endPoint: fold.point(11, 23)))
        context.stroke(fold.hinge, with: .color(shade.opacity(0.34)),
            style: StrokeStyle(lineWidth: 0.6 * scale, lineCap: .round, lineJoin: .round))
        context.stroke(fold.freeEdge, with: .color(light.opacity(0.80)),
            style: StrokeStyle(lineWidth: 0.75 * scale, lineCap: .round))
        var reversePaper = context
        reversePaper.clip(to: fold.backside)
        for index in 0 ..< 12 {
            let x = 2 + BrewParchmentOutline.unit(index, 1061) * 33
            let y = 5 + BrewParchmentOutline.unit(index, 1103) * 17
            let fiber = Path { path in
                path.move(to: fold.point(x, y))
                path.addLine(to: fold.point(x + 1.6, y + 0.8))
            }
            reversePaper.stroke(fiber, with: .color(index.isMultiple(of: 3) ? shade.opacity(0.16) : light.opacity(0.40)),
                style: StrokeStyle(lineWidth: 0.35 * scale, lineCap: .round))
        }

    }

}
