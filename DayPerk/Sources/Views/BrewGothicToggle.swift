import SwiftUI

struct BrewGothicToggle: View, Animatable {
    var style: BrewVisualStyle = .gothic
    var progress: Double
    let palette: BrewPalette
    let hovered: Bool
    let enabled: Bool
    var pressed = false

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let phase = min(1, max(0, progress))
            context.scaleBy(x: size.width / 44, y: size.height / 24)
            for side in 0 ..< 2 {
                window(&context, side: side, opening: side == 0 ? 1 - phase : phase, illumination: phase)
            }
            var sill = Path()
            sill.move(to: CGPoint(x: 1.5, y: 23)); sill.addLine(to: CGPoint(x: 42.5, y: 23))
            context.stroke(sill, with: .linearGradient(Gradient(colors: [palette.secondary.opacity(0.6), palette.color, palette.secondary.opacity(0.6)]),
                startPoint: CGPoint(x: 2, y: 23), endPoint: CGPoint(x: 42, y: 23)),
                style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }.frame(width: 44, height: 24)
            .scaleEffect(enabled && pressed ? 0.98 : 1)
            .accessibilityHidden(true)
    }

    private func window(_ context: inout GraphicsContext, side: Int, opening: Double, illumination: Double) {
        let x = side == 0 ? 2.0 : 24.0
        let bounds = arch { u, v in CGPoint(x: x + u, y: v) }
        let lead = Color(red: 0.045, green: 0.055, blue: 0.08)
        context.fill(bounds, with: .linearGradient(Gradient(colors: [
            Color(red: 0.075, green: 0.14, blue: 0.29), Color(red: 0.24, green: 0.37, blue: 0.53)
        ]), startPoint: CGPoint(x: x + 9, y: 2), endPoint: CGPoint(x: x + 9, y: 22)))
        var moonlight = context
        moonlight.clip(to: bounds)
        moonlight.opacity = 1 - illumination
        moonlight.fill(bounds, with: .radialGradient(Gradient(colors: [Color(red: 0.64, green: 0.79, blue: 0.98).opacity(0.48), .clear]),
            center: CGPoint(x: x + 11, y: 8), startRadius: 0, endRadius: 12))
        moonlight.drawLayer { crescent in
            crescent.fill(Path(ellipseIn: CGRect(x: x + 9.2, y: 5.4, width: 3.8, height: 3.8)), with: .color(Color(red: 0.86, green: 0.93, blue: 1)))
            crescent.blendMode = .destinationOut
            crescent.fill(Path(ellipseIn: CGRect(x: x + 10.4, y: 4.9, width: 3.6, height: 3.6)), with: .color(.white))
        }
        context.fill(bounds, with: .radialGradient(Gradient(stops: [
            .init(color: Color(red: 1, green: 0.91, blue: 0.69).opacity(illumination * (0.25 + 0.75 * opening)), location: 0),
            .init(color: Color(red: 0.96, green: 0.75, blue: 0.37).opacity(illumination * (0.14 + 0.8 * opening)), location: 0.55),
            .init(color: Color(red: 0.22, green: 0.27, blue: 0.32).opacity(0.8 * illumination), location: 1)
        ]), center: CGPoint(x: x + 9, y: 13), startRadius: 0, endRadius: 15))
        var recess = context
        recess.clip(to: bounds)
        var inset = Path()
        inset.move(to: CGPoint(x: x + 1, y: 22)); inset.addLine(to: CGPoint(x: x + 1, y: 8))
        inset.addQuadCurve(to: CGPoint(x: x + 9, y: 2), control: CGPoint(x: x + 3, y: 4))
        recess.stroke(inset, with: .color(.black.opacity(0.32)), lineWidth: 1.3)
        let hinge = side == 0 ? x : x + 18
        let direction = side == 0 ? 1.0 : -1.0
        func point(_ u: Double, _ v: Double) -> CGPoint {
            CGPoint(x: hinge + direction * u * (1 - 0.84 * opening),
                    y: v + (12 - v) * opening * u / 18 * 0.13)
        }
        let leaf = arch(point)
        var shadow = context
        shadow.translateBy(x: direction * (0.7 + opening * 0.5), y: 0.55)
        shadow.fill(leaf, with: .color(.black.opacity(0.36)))
        var glass = context
        glass.clip(to: leaf)
        glass.addFilter(.colorMultiply(Color(white: 0.55 + 0.45 * illumination)))
        glass.fill(leaf, with: .linearGradient(Gradient(colors: [Color(red: 0.055, green: 0.20, blue: 0.53),
            Color(red: 0.14, green: 0.37, blue: 0.66), Color(red: 0.035, green: 0.11, blue: 0.30)]),
            startPoint: point(1, 3), endPoint: point(17, 23)))
        let cells: [(points: [CGPoint], pigment: Int)] = [
            ([CGPoint(x: 0, y: 1), CGPoint(x: 9, y: 1), CGPoint(x: 5, y: 7), CGPoint(x: 0, y: 10)], 0),
            ([CGPoint(x: 9, y: 1), CGPoint(x: 18, y: 1), CGPoint(x: 18, y: 10), CGPoint(x: 13, y: 7)], 1),
            ([CGPoint(x: 9, y: 2), CGPoint(x: 13, y: 7), CGPoint(x: 9, y: 11), CGPoint(x: 5, y: 7)], 2),
            ([CGPoint(x: 0, y: 10), CGPoint(x: 5, y: 7), CGPoint(x: 9, y: 11), CGPoint(x: 5.5, y: 15), CGPoint(x: 0, y: 13.5)], 1),
            ([CGPoint(x: 13, y: 7), CGPoint(x: 18, y: 10), CGPoint(x: 18, y: 14), CGPoint(x: 12.5, y: 15), CGPoint(x: 9, y: 11)], 0),
            ([CGPoint(x: 9, y: 11), CGPoint(x: 12.5, y: 15), CGPoint(x: 9, y: 20), CGPoint(x: 5.5, y: 15)], 0),
            ([CGPoint(x: 0, y: 13.5), CGPoint(x: 5.5, y: 15), CGPoint(x: 9, y: 20), CGPoint(x: 4, y: 23), CGPoint(x: 0, y: 23)], 0),
            ([CGPoint(x: 12.5, y: 15), CGPoint(x: 18, y: 14), CGPoint(x: 18, y: 23), CGPoint(x: 13, y: 23), CGPoint(x: 9, y: 20)], 1),
            ([CGPoint(x: 4, y: 23), CGPoint(x: 9, y: 20), CGPoint(x: 13, y: 23)], 2)
        ]
        for (index, cell) in cells.enumerated() {
            let pane = pane(cell.points, point: point)
            let colors = pigment(cell.pigment)
            glass.fill(pane, with: .linearGradient(Gradient(stops: [
                .init(color: colors.deep, location: 0), .init(color: colors.body, location: 0.2),
                .init(color: colors.light, location: 0.43), .init(color: colors.body, location: 0.56),
                .init(color: colors.deep, location: 0.83), .init(color: colors.body, location: 1)
            ]), startPoint: point(Double(index % 3) * 3 - 2, 1), endPoint: point(18, 25)))
            glass.stroke(pane, with: .linearGradient(Gradient(colors: [.black.opacity(0.58), .white.opacity(0.12), .black.opacity(0.74)]),
                startPoint: point(0, 0), endPoint: point(18, 24)), lineWidth: 1.2)
            glass.stroke(pane, with: .color(lead), style: StrokeStyle(lineWidth: 0.62, lineJoin: .round))
            var rim = glass
            rim.translateBy(x: -direction * 0.18, y: -0.17)
            rim.stroke(pane, with: .color(colors.light.opacity(0.48)), style: StrokeStyle(lineWidth: 0.18, lineJoin: .round))
        }
        for index in 0 ..< 4 {
            let u = 2.2 + Double(index) * 4.1
            var ripple = Path()
            ripple.move(to: point(u, 2.5))
            ripple.addCurve(to: point(u + 1.8, 22), control1: point(u - 2.2, 8.5), control2: point(u + 3.1, 14))
            glass.stroke(ripple, with: .linearGradient(Gradient(colors: [.white.opacity(0.03), .white.opacity(0.15), .white.opacity(0.02)]),
                startPoint: point(u, 3), endPoint: point(u + 2, 22)), lineWidth: 0.48)
        }
        var reflection = Path()
        reflection.move(to: point(2.6, 3)); reflection.addCurve(to: point(10.8, 21.4),
            control1: point(3.1, 7), control2: point(5.2, 17.5))
        glass.stroke(reflection, with: .linearGradient(Gradient(colors: [.white.opacity(0.12), .white.opacity(0.34), .white.opacity(0)]),
            startPoint: point(3, 4), endPoint: point(11, 22)), style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
        let metal = Gradient(stops: [
            .init(color: Color(red: 0.85, green: 0.72, blue: 0.47), location: 0),
            .init(color: Color(red: 0.28, green: 0.32, blue: 0.39), location: 0.4),
            .init(color: Color(red: 0.72, green: 0.61, blue: 0.39), location: 0.75),
            .init(color: lead, location: 1)
        ])
        context.stroke(leaf, with: .color(lead), style: StrokeStyle(lineWidth: 1.15, lineJoin: .round))
        context.stroke(leaf, with: .linearGradient(metal, startPoint: point(1, 2), endPoint: point(16, 23)), lineWidth: 0.52)
        var thickness = Path()
        thickness.move(to: point(18, 8)); thickness.addLine(to: point(18, 22))
        context.stroke(thickness, with: .color(Color(red: 0.94, green: 0.81, blue: 0.55).opacity(0.55 + opening * 0.35)),
            style: StrokeStyle(lineWidth: 0.65 + 0.4 * opening, lineCap: .round))
        context.stroke(bounds, with: .color(lead), lineWidth: 1.5)
        context.stroke(bounds, with: .linearGradient(Gradient(colors: [palette.color.opacity(enabled && (hovered || pressed) ? 1 : 0.78),
            palette.secondary.opacity(0.52), palette.color.opacity(0.72)]),
            startPoint: CGPoint(x: x, y: 1), endPoint: CGPoint(x: x + 18, y: 23)), lineWidth: hovered && enabled ? 0.95 : 0.65)
    }

    private func arch(_ point: (Double, Double) -> CGPoint) -> Path {
        var path = Path()
        path.move(to: point(0, 22)); path.addLine(to: point(0, 8))
        path.addQuadCurve(to: point(9, 1.6), control: point(2.3, 3.1))
        path.addQuadCurve(to: point(18, 8), control: point(15.7, 3.1))
        path.addLine(to: point(18, 22)); path.closeSubpath()
        return path
    }

    private func pane(_ points: [CGPoint], point: (Double, Double) -> CGPoint) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: point(first.x, first.y))
        for index in points.indices {
            let a = points[index], b = points[(index + 1) % points.count]
            let bend = sin((a.x + b.x) * 1.7 + (a.y + b.y) * 0.8) * 0.14
            path.addQuadCurve(to: point(b.x, b.y), control: point((a.x + b.x) / 2 + bend, (a.y + b.y) / 2 - bend))
        }
        path.closeSubpath()
        return path
    }

    private func pigment(_ index: Int) -> (deep: Color, body: Color, light: Color) {
        switch index {
        case 1: (Color(red: 0.13, green: 0.07, blue: 0.27), Color(red: 0.30, green: 0.18, blue: 0.49), Color(red: 0.62, green: 0.49, blue: 0.75))
        case 2: (Color(red: 0.33, green: 0.17, blue: 0.04), Color(red: 0.70, green: 0.46, blue: 0.13), Color(red: 0.98, green: 0.81, blue: 0.45))
        default: (Color(red: 0.025, green: 0.08, blue: 0.24), Color(red: 0.055, green: 0.29, blue: 0.65), Color(red: 0.34, green: 0.65, blue: 0.93))
        }
    }
}
