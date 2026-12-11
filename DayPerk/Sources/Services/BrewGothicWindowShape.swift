import SwiftUI

struct BrewGothicWindowShape: InsettableShape {
    var capHeight: CGFloat = 34
    var insetAmount: CGFloat = 0

    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: insetAmount, dy: insetAmount)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let cap = min(capHeight, h * 0.16, w * 0.12)
        let tower = min(22, w * 0.055), foot = min(8, h * 0.025)
        var p = Path()
        p.move(to: CGPoint(x: x + tower, y: y + cap * 0.94))
        p.addCurve(to: CGPoint(x: x + w / 2, y: y),
            control1: CGPoint(x: x + w * 0.16, y: y + cap * 0.50),
            control2: CGPoint(x: x + w * 0.38, y: y + cap * 0.32))
        p.addCurve(to: CGPoint(x: x + w - tower, y: y + cap * 0.94),
            control1: CGPoint(x: x + w * 0.62, y: y + cap * 0.32),
            control2: CGPoint(x: x + w * 0.84, y: y + cap * 0.50))
        p.addLine(to: CGPoint(x: x + w - tower, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x + w - tower * 1.16, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x + w - tower * 0.53, y: y + cap * 0.05))
        p.addLine(to: CGPoint(x: x + w, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x + w - tower * 0.18, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x + w - tower * 0.18, y: y + h - foot))
        p.addLine(to: CGPoint(x: x + w - foot, y: y + h))
        p.addLine(to: CGPoint(x: x + foot, y: y + h))
        p.addLine(to: CGPoint(x: x + tower * 0.18, y: y + h - foot))
        p.addLine(to: CGPoint(x: x + tower * 0.18, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x + tower * 0.53, y: y + cap * 0.05))
        p.addLine(to: CGPoint(x: x + tower * 1.16, y: y + cap * 0.65))
        p.addLine(to: CGPoint(x: x + tower, y: y + cap * 0.65))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self; copy.insetAmount += amount; return copy
    }
}

struct BrewGothicControlShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func path(in bounds: CGRect) -> Path {
        let rect = bounds.insetBy(dx: insetAmount, dy: insetAmount)
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let rise = min(h * (w < h * 1.55 ? 0.38 : 0.25), 10)
        let base = min(3, h * 0.12, w * 0.10)
        var p = Path()
        p.move(to: CGPoint(x: x, y: y + rise))
        p.addCurve(to: CGPoint(x: x + w / 2, y: y),
            control1: CGPoint(x: x + w * 0.04, y: y + rise * 0.20),
            control2: CGPoint(x: x + w * 0.34, y: y + rise * 0.48))
        p.addCurve(to: CGPoint(x: x + w, y: y + rise),
            control1: CGPoint(x: x + w * 0.66, y: y + rise * 0.48),
            control2: CGPoint(x: x + w * 0.96, y: y + rise * 0.20))
        p.addLine(to: CGPoint(x: x + w, y: y + h - base))
        p.addLine(to: CGPoint(x: x + w - base, y: y + h))
        p.addLine(to: CGPoint(x: x + base, y: y + h))
        p.addLine(to: CGPoint(x: x, y: y + h - base))
        p.closeSubpath()
        return p
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self; copy.insetAmount += amount; return copy
    }
}

struct BrewGothicTracery: View {
    var color: Color

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.stroke(BrewGothicControlShape().inset(by: 3).path(in: rect),
                with: .linearGradient(Gradient(colors: [color.opacity(0.90), color.opacity(0.22), color.opacity(0.55)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)), lineWidth: 0.7)
            guard size.width > 32, size.height > 24 else { return }
            for x in [CGFloat(5.5), size.width - 5.5] {
                let rect = CGRect(x: x - 1, y: size.height - 7, width: 2, height: 2)
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(0.72)))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewGothicWindowFrame: View {
    var color: Color

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            for inset in [CGFloat(1.5), 6] {
                context.stroke(BrewGothicWindowShape().inset(by: inset).path(in: rect),
                    with: .linearGradient(Gradient(colors: [color.opacity(0.92), color.opacity(0.25), color.opacity(0.62)]),
                        startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)),
                    lineWidth: inset < 2 ? 1.1 : 0.65)
            }
            let edge = min(18, size.width * 0.045)
            for mirrored in [false, true] {
                var side = context
                if mirrored { side.translateBy(x: size.width, y: 0); side.scaleBy(x: -1, y: 1) }
                for fraction in [CGFloat(0.28), 0.64] {
                    let y = size.height * fraction
                    var buttress = Path()
                    buttress.move(to: CGPoint(x: 3, y: y + 54))
                    buttress.addCurve(to: CGPoint(x: edge, y: y),
                        control1: CGPoint(x: 4, y: y + 12), control2: CGPoint(x: edge - 2, y: y + 17))
                    buttress.addLine(to: CGPoint(x: edge, y: y + 9))
                    buttress.addQuadCurve(to: CGPoint(x: 7, y: y + 58), control: CGPoint(x: 6, y: y + 23))
                    buttress.closeSubpath()
                    side.fill(buttress, with: .color(color.opacity(0.09)))
                    side.stroke(buttress, with: .color(color.opacity(0.46)), lineWidth: 0.7)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
