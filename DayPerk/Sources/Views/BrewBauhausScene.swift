import SwiftUI

struct BrewBauhausScene: View {
    var panel: Bool
    var level: Int

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let red = Color(red: 0.77, green: 0.18, blue: 0.14)
            let blue = Color(red: 0.12, green: 0.27, blue: 0.65)
            let yellow = Color(red: 0.94, green: 0.74, blue: 0.16)
            let black = Color(red: 0.11, green: 0.12, blue: 0.12)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.96, green: 0.95, blue: 0.91)))
            let unit = min(w, h * (level > 0 ? 1.9 : 0.85))
            if level == 1 {
                context.fill(Path(CGRect(x: 0, y: 0, width: w * 0.56, height: 7)), with: .color(red))
                context.fill(Path(ellipseIn: CGRect(x: w - unit * 0.30, y: h - unit * 0.34, width: unit * 0.46, height: unit * 0.46)), with: .color(blue.opacity(0.16)))
                context.fill(triangle(CGRect(x: w * 0.57, y: h - unit * 0.30, width: unit * 0.30, height: unit * 0.30)), with: .color(yellow.opacity(0.42)))
            } else if level > 1 {
                context.fill(Path(CGRect(x: 0, y: 0, width: 8, height: h * 0.7)), with: .color(blue))
                context.fill(triangle(CGRect(x: w - unit * 0.40, y: h - unit * 0.35, width: unit * 0.46, height: unit * 0.40)), with: .color(yellow.opacity(0.42)))
                context.fill(Path(CGRect(x: w - unit * 0.12, y: h - unit * 0.16, width: unit * 0.12, height: unit * 0.12)), with: .color(red.opacity(0.22)))
            } else {
                let circle = CGRect(x: w - unit * (panel ? 0.40 : 0.28), y: h * (panel ? 0.65 : 0.42), width: unit * 0.65, height: unit * 0.65)
                context.fill(Path(ellipseIn: circle), with: .color(blue))
                context.fill(triangle(CGRect(x: panel ? -unit * 0.10 : w - unit * 0.55, y: h - unit * 0.44, width: unit * 0.65, height: unit * 0.55)), with: .color(yellow))
                context.fill(Path(CGRect(x: 0, y: h * 0.17, width: panel ? 10 : 14, height: h * 0.31)), with: .color(red))
                if panel {
                    context.fill(Path(CGRect(x: w - 62, y: 12, width: 18, height: 18)), with: .color(red))
                    context.fill(Path(ellipseIn: CGRect(x: w - 86, y: 12, width: 18, height: 18)), with: .color(blue))
                    context.fill(triangle(CGRect(x: w - 38, y: 12, width: 20, height: 18)), with: .color(yellow))
                }
            }
            let baseline = h - (level > 0 ? 11 : 12)
            var rule = Path()
            rule.move(to: CGPoint(x: 12, y: baseline))
            rule.addLine(to: CGPoint(x: w - 12, y: baseline))
            context.stroke(rule, with: .color(black), lineWidth: level > 0 ? 1 : 2)
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func triangle(_ rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
