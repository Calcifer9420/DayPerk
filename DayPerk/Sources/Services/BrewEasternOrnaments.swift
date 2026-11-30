import SwiftUI

enum BrewEasternOrnaments {
    static func ink(_ context: inout GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height

        let count = min(80, max(12, Int(w * h / 11000)))
        for index in 0 ..< count {
            let x = CGFloat((index * 83 + 29) % 997) / 997 * w
            let y = CGFloat((index * 137 + 17) % 991) / 991 * h
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.5 + CGFloat(index % 4), height: 0.4)),
                with: .color(palette.color.opacity(0.018)))
        }
    }

    static func porcelain(_ context: inout GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        guard w > 0, h > 0 else { return }

        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [.white.opacity(0.09), .clear, palette.color.opacity(0.025)]),
            startPoint: CGPoint(x: w * 0.18, y: 0), endPoint: CGPoint(x: w, y: h)))
    }

    static func trim(_ style: BrewVisualStyle, context: inout GraphicsContext, size: CGSize, palette: BrewPalette) {
        let w = size.width, h = size.height
        var marks = Path()
        switch style {
        case .ink:

            context.fill(Path(ellipseIn: CGRect(x: w - 24, y: h - 12, width: 8, height: 2.3)), with: .color(palette.secondary.opacity(0.62)))
        case .ukiyoe:
            for x in [CGFloat(14), w - 38] {
                for row in 0 ..< 3 {
                    let y = h - 11 - CGFloat(row) * 3
                    marks.move(to: CGPoint(x: x, y: y))
                    marks.addQuadCurve(to: CGPoint(x: x + 24, y: y), control: CGPoint(x: x + 12, y: y - 7))
                }
            }
            context.stroke(marks, with: .color(palette.color.opacity(0.34)), lineWidth: 0.75)
        case .porcelain:
            break
        default: break
        }
    }
}

struct BrewInkWash: View {
    var palette: BrewPalette
    var darkFill = false
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var wash = Path(); wash.move(to: CGPoint(x: 0, y: h * 0.68))
            wash.addCurve(to: CGPoint(x: w, y: h * 0.72), control1: CGPoint(x: w * 0.25, y: h * 0.4), control2: CGPoint(x: w * 0.71, y: h * 0.93))
            wash.addLine(to: CGPoint(x: w, y: h)); wash.addLine(to: CGPoint(x: 0, y: h)); wash.closeSubpath()
            context.addFilter(.blur(radius: 0.8))
            context.fill(wash, with: .linearGradient(Gradient(colors: [
                (darkFill ? palette.surface : palette.color).opacity(darkFill ? 0.08 : 0.035),
                (darkFill ? palette.surface : palette.color).opacity(0.008),
            ]), startPoint: CGPoint(x: 0, y: h), endPoint: CGPoint(x: w, y: h * 0.25)))
            if darkFill {
                for index in 0 ..< 7 {
                    let x = w * (0.13 + CGFloat(index) * 0.11)
                    let y = 2 + CGFloat(index % 3) * 0.55
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: max(2, w * 0.065), height: 0.65)),
                        with: .color(palette.surface.opacity(0.07)))
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
