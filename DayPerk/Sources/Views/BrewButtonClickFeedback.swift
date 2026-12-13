import SwiftUI

struct BrewButtonClick: Identifiable {
    let id = UUID()
    let origin: CGPoint
    let started: Date
}

struct BrewButtonClickFeedback: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var origin: CGPoint
    var progress: Double
    var reducedMotion = false

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0, progress.isFinite else { return }
            let phase = min(1, max(0, progress))
            let opacity = phase < 0.64 ? 1 : max(0, (1 - phase) / 0.36)
            let point = CGPoint(x: min(size.width, max(0, origin.x)), y: min(size.height, max(0, origin.y)))
            context.opacity = opacity
            let kind = style.skin.clickFeedback
            if kind == .glazeCrack {
                let growth = reducedMotion ? 1 : min(1, phase / 0.64)
                for index in 0 ..< 7 {
                    let angle = Double(index) * .pi * 2 / 7 + 0.19
                    let reach = min(42, max(size.width, size.height) * 0.6)
                    let bends = [0.0, 0.09, -0.10, 0.06, -0.04]
                    var crack = Path()
                    crack.move(to: point)
                    for step in 1 ... 4 {
                        let distance = reach * Double(step) / 4
                        let a = angle + bends[step]
                        crack.addLine(to: CGPoint(x: point.x + cos(a) * distance, y: point.y + sin(a) * distance))
                    }
                    let drawn = crack.trimmedPath(from: 0, to: growth)
                    context.stroke(drawn.offsetBy(dx: 0.45, dy: 0.5), with: .color(.white.opacity(0.76)),
                        style: StrokeStyle(lineWidth: 1, lineJoin: .round))
                    context.stroke(drawn, with: .color(palette.color.opacity(0.48)),
                        style: StrokeStyle(lineWidth: 0.55, lineJoin: .round))
                    if growth > 0.45 {
                        let branchStart = CGPoint(x: point.x + cos(angle) * reach * 0.48, y: point.y + sin(angle) * reach * 0.48)
                        var branch = Path()
                        branch.move(to: branchStart)
                        branch.addLine(to: CGPoint(x: branchStart.x + cos(angle + 0.78) * reach * 0.27,
                            y: branchStart.y + sin(angle + 0.78) * reach * 0.27))
                        context.stroke(branch.trimmedPath(from: 0, to: (growth - 0.45) / 0.55),
                            with: .color(palette.color.opacity(0.36)), lineWidth: 0.4)
                    }
                }
                context.fill(Path(ellipseIn: CGRect(x: point.x - 13, y: point.y - 9, width: 26, height: 18)),
                    with: .radialGradient(Gradient(colors: [.white.opacity(0.26), .clear]), center: point, startRadius: 0, endRadius: 14))
            } else if kind == .circuit {
                for index in 0 ..< 4 {
                    let direction: CGFloat = index.isMultiple(of: 2) ? 1 : -1
                    let vertical: CGFloat = index < 2 ? -1 : 1
                    let reach = max(size.width, size.height) * 0.72
                    var route = Path()
                    route.move(to: point)
                    route.addLine(to: CGPoint(x: point.x + direction * 8, y: point.y))
                    route.addLine(to: CGPoint(x: point.x + direction * 17, y: point.y + vertical * 9))
                    route.addLine(to: CGPoint(x: point.x + direction * reach, y: point.y + vertical * 9))
                    let end = reducedMotion ? 0.75 : min(1, phase / 0.7)
                    let packet = route.trimmedPath(from: max(0, end - (reducedMotion ? 0.4 : 0.22)), to: end)
                    var glow = context
                    glow.addFilter(.shadow(color: palette.color.opacity(0.55), radius: 1.6))
                    glow.stroke(packet, with: .color(index < 2 ? palette.color : palette.secondary),
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .square, lineJoin: .miter))
                    context.stroke(packet, with: .color(palette.onAccent.opacity(0.82)), lineWidth: 0.55)
                }
            } else if kind == .inkRipple {
                for index in 0 ..< 2 {
                    let radius = CGFloat(reducedMotion ? 10 : 2 + phase * 21) + CGFloat(index) * 4
                    let circle = CGRect(x: point.x - radius, y: point.y - radius * 0.45, width: radius * 2, height: radius * 0.9)
                    context.stroke(Path(ellipseIn: circle), with: .color(palette.color.opacity(0.13 - Double(index) * 0.04)), lineWidth: 0.5)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
