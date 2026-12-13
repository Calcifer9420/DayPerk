import AppKit
import SwiftUI

struct BrewDecorativeToggle: View {
    var style: BrewVisualStyle
    var progress: Double
    var palette: BrewPalette
    var hovered: Bool
    var enabled: Bool
    var pressed = false

    var body: some View {
        Canvas { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
            var drawing = context
            drawing.scaleBy(x: size.width / 44, y: size.height / 24)
            drawing.clip(to: Path(CGRect(x: 1, y: 1, width: 42, height: 22)))
            drawing.translateBy(x: 0, y: enabled && pressed ? 0.45 : 0)
            let phase = min(1, max(0, progress.isFinite ? progress : 0))
            switch style.skin.toggleArtwork {
            case .pinwheel: pinwheel(&drawing, phase)
            case .steppedRocker: steppedRocker(&drawing, phase)
            case .geometricSlider: geometricSlider(&drawing, phase)
            case .paperBoat: paperBoat(&drawing, phase)
            case .oilLamp: nishapurOilLamp(&drawing, phase)
            default: break
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func mix(_ first: Color, _ second: Color, _ phase: Double) -> Color {
        Color(nsColor: NSColor(first).blended(withFraction: phase, of: NSColor(second)) ?? NSColor(second))
    }

    private func polygon(_ points: [CGPoint]) -> Path {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
            path.closeSubpath()
        }
    }

    private func plate(_ path: Path, color: Color, in context: inout GraphicsContext, stroke: Color? = nil, width: CGFloat = 0.6) {
        context.fill(path, with: .color(color))
        context.stroke(path, with: .color(stroke ?? palette.color.opacity(0.65)), style: StrokeStyle(lineWidth: width, lineJoin: .round))
    }

    private func pinwheel(_ context: inout GraphicsContext, _ phase: Double) {
        let active = enabled && hovered
        var post = Path(); post.move(to: CGPoint(x: 22, y: 10)); post.addLine(to: CGPoint(x: 22, y: 22))
        context.stroke(post, with: .color(palette.secondary.opacity(0.8)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        var wheel = context
        wheel.translateBy(x: 22, y: 11)
        wheel.rotate(by: .degrees(phase * 110 + (active ? 5 : 0)))
        let size = 0.74 + phase * 0.26
        wheel.scaleBy(x: size, y: size)
        let colors = [palette.color, palette.secondary, Color(red: 0.94, green: 0.62, blue: 0.64), Color(red: 0.94, green: 0.82, blue: 0.52)]
        for index in 0 ..< 4 {
            var blade = wheel; blade.rotate(by: .degrees(Double(index) * 90))
            let color = mix(palette.surface, colors[index], 0.36 + phase * 0.64)
            plate(polygon([.zero, CGPoint(x: -2, y: -9), CGPoint(x: 7, y: -7), CGPoint(x: 3, y: -1)]), color: color, in: &blade,
                  stroke: palette.color.opacity(0.42), width: 0.5)
            plate(polygon([.zero, CGPoint(x: 7, y: -7), CGPoint(x: 3, y: -1)]), color: .white.opacity(0.40), in: &blade,
                  stroke: .white.opacity(0.5), width: 0.35)
        }
        let pin = Path(roundedRect: CGRect(x: -1.1, y: -1.1, width: 2.2, height: 2.2), cornerRadius: 0.4)
        wheel.fill(pin, with: .color(palette.color))
    }

    private func steppedRocker(_ context: inout GraphicsContext, _ phase: Double) {
        let active = enabled && hovered
        let frame = polygon([CGPoint(x: 2, y: 7), CGPoint(x: 5, y: 7), CGPoint(x: 5, y: 4), CGPoint(x: 9, y: 4),
            CGPoint(x: 9, y: 2), CGPoint(x: 35, y: 2), CGPoint(x: 35, y: 4), CGPoint(x: 39, y: 4),
            CGPoint(x: 39, y: 7), CGPoint(x: 42, y: 7), CGPoint(x: 42, y: 17), CGPoint(x: 39, y: 17),
            CGPoint(x: 39, y: 20), CGPoint(x: 35, y: 20), CGPoint(x: 35, y: 22), CGPoint(x: 9, y: 22),
            CGPoint(x: 9, y: 20), CGPoint(x: 5, y: 20), CGPoint(x: 5, y: 17), CGPoint(x: 2, y: 17)])
        context.fill(frame, with: .linearGradient(Gradient(colors: [Color(red: 0.055, green: 0.13, blue: 0.145), Color(red: 0.02, green: 0.055, blue: 0.065)]),
            startPoint: CGPoint(x: 0, y: 2), endPoint: CGPoint(x: 0, y: 22)))
        let rim = mix(Color(red: 0.25, green: 0.32, blue: 0.34), Color(red: 0.76, green: 0.64, blue: 0.38), phase)
        context.stroke(frame, with: .color(rim.opacity(active ? 1 : 0.8)), lineWidth: 0.7)
        let recess = Path(roundedRect: CGRect(x: 5, y: 6, width: 34, height: 12), cornerRadius: 1)
        context.fill(recess, with: .color(Color(red: 0.012, green: 0.025, blue: 0.032)))
        context.fill(recess, with: .linearGradient(Gradient(colors: [
            Color(red: 1, green: 0.79, blue: 0.36).opacity(phase),
            Color(red: 0.96, green: 0.56, blue: 0.15).opacity(phase * 0.93),
            Color(red: 0.49, green: 0.22, blue: 0.065).opacity(phase * 0.75),
        ]), startPoint: CGPoint(x: 5, y: 6), endPoint: CGPoint(x: 39, y: 18)))
        context.stroke(recess, with: .color(rim.opacity(0.45)), lineWidth: 0.45)
        let x = 5 + phase * 15
        let rocker = Path(roundedRect: CGRect(x: x, y: 5, width: 19, height: 14), cornerRadius: 0.8)
        let bronze = mix(Color(red: 0.25, green: 0.28, blue: 0.30), Color(red: 0.91, green: 0.82, blue: 0.58), phase)
        let shadow = mix(Color(red: 0.10, green: 0.14, blue: 0.16), Color(red: 0.52, green: 0.39, blue: 0.21), phase)
        context.fill(rocker, with: .linearGradient(Gradient(colors: [bronze, bronze, shadow]),
            startPoint: CGPoint(x: x, y: 5), endPoint: CGPoint(x: x + 7, y: 19)))
        context.stroke(rocker, with: .color(rim), lineWidth: 0.55)
        var lip = Path(); lip.move(to: CGPoint(x: x + 1, y: 5.9)); lip.addLine(to: CGPoint(x: x + 18, y: 5.9))
        context.stroke(lip, with: .color(Color(red: 0.68, green: 0.75, blue: 0.78).opacity(0.15 + phase * 0.28)), lineWidth: 0.6)
        for offset in [-2.5, 0, 2.5] {
            var grip = Path(); grip.move(to: CGPoint(x: x + 9.5 + offset, y: 9)); grip.addLine(to: CGPoint(x: x + 9.5 + offset, y: 15))
            context.stroke(grip, with: .color(.black.opacity(0.34)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round))
        }
        if active {
            var sheen = context; sheen.clip(to: rocker)
            sheen.fill(Path(CGRect(x: x, y: 5, width: 19, height: 14)), with: .linearGradient(
                Gradient(stops: [.init(color: .clear, location: 0),
                    .init(color: Color(red: 0.67, green: 0.77, blue: 0.82).opacity(0.09), location: 0.44),
                    .init(color: .clear, location: 0.64), .init(color: .clear, location: 1)]),
                startPoint: CGPoint(x: x, y: 5), endPoint: CGPoint(x: x + 19, y: 19)))
        }
    }

    private func geometricSlider(_ context: inout GraphicsContext, _ phase: Double) {
        let paper = mix(Color(red: 0.77, green: 0.77, blue: 0.72), Color(red: 0.97, green: 0.92, blue: 0.70), phase)
        plate(Path(CGRect(x: 2, y: 5, width: 40, height: 14)), color: paper, in: &context, stroke: .black.opacity(0.7), width: 0.65)
        var rail = Path(); rail.move(to: CGPoint(x: 3, y: 21)); rail.addLine(to: CGPoint(x: 41, y: 21))
        context.stroke(rail, with: .color(palette.secondary), lineWidth: 0.8)
        context.fill(Path(CGRect(x: 35.5, y: 9.5, width: 3, height: 5)), with: .color(Color(red: 0.94, green: 0.72, blue: 0.12).opacity(0.32 + phase * 0.68)))
        let block = Path(CGRect(x: 3 + phase * 22, y: 4, width: 16, height: 16))
        let color = mix(Color(red: 0.22, green: 0.25, blue: 0.27), Color(red: 0.86, green: 0.24, blue: 0.16), phase)
        plate(block, color: color, in: &context, stroke: .black.opacity(0.8), width: enabled && hovered ? 0.95 : 0.75)
        var notch = Path(); notch.move(to: CGPoint(x: 7 + phase * 22, y: 7)); notch.addLine(to: CGPoint(x: 7 + phase * 22, y: 17))
        context.stroke(notch, with: .color(.white.opacity(0.27 + phase * 0.18)), lineWidth: 0.65)
    }


    private func paperBoat(_ context: inout GraphicsContext, _ phase: Double) {
        let outline = palette.color.opacity(0.76)
        let front = polygon([CGPoint(x: 5, y: 13), CGPoint(x: 39, y: 13), CGPoint(x: 32, y: 21), CGPoint(x: 12, y: 21)])
        plate(front, color: mix(palette.surface, palette.secondary, 0.32 + phase * 0.32), in: &context, stroke: outline)
        plate(polygon([CGPoint(x: 5, y: 13), CGPoint(x: 22, y: 18), CGPoint(x: 12, y: 21)]), color: palette.color.opacity(0.30), in: &context, stroke: outline, width: 0.45)
        plate(polygon([CGPoint(x: 39, y: 13), CGPoint(x: 22, y: 18), CGPoint(x: 32, y: 21)]), color: palette.surface.opacity(0.62), in: &context, stroke: outline, width: 0.45)
        let height = 2 + phase * 10
        plate(polygon([CGPoint(x: 21, y: 13), CGPoint(x: 21, y: 13 - height), CGPoint(x: 9, y: 13)]),
              color: palette.surface, in: &context, stroke: outline, width: 0.6)
        plate(polygon([CGPoint(x: 23, y: 13), CGPoint(x: 23, y: 12 - height * 0.8), CGPoint(x: 35, y: 13)]),
              color: mix(palette.surface, palette.secondary, 0.62), in: &context, stroke: outline, width: 0.6)
    }

    private func nishapurOilLamp(_ context: inout GraphicsContext, _ phase: Double) {
        let brass = mix(Color(red: 0.42, green: 0.35, blue: 0.18), Color(red: 0.74, green: 0.57, blue: 0.24), phase * 0.36)
        let wing = polygon([CGPoint(x: 12, y: 12), CGPoint(x: 5, y: 6), CGPoint(x: 3, y: 4),
            CGPoint(x: 3.5, y: 9), CGPoint(x: 8, y: 14)])
        plate(wing, color: brass, in: &context, stroke: palette.color.opacity(0.72), width: 0.6)
        let ring = Path(ellipseIn: CGRect(x: 5, y: 10, width: 7.5, height: 7))
        context.stroke(ring, with: .color(brass), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
        let foot = Path(ellipseIn: CGRect(x: 14, y: 20, width: 17, height: 2))
        context.fill(foot, with: .color(Color(red: 0.19, green: 0.20, blue: 0.12)))
        var bowl = Path(); bowl.move(to: CGPoint(x: 10, y: 13))
        bowl.addCurve(to: CGPoint(x: 34, y: 13), control1: CGPoint(x: 12, y: 8), control2: CGPoint(x: 31, y: 8))
        bowl.addCurve(to: CGPoint(x: 24, y: 21), control1: CGPoint(x: 36, y: 18), control2: CGPoint(x: 30, y: 21))
        bowl.addCurve(to: CGPoint(x: 10, y: 13), control1: CGPoint(x: 15, y: 22), control2: CGPoint(x: 9, y: 18))
        context.fill(bowl, with: .linearGradient(Gradient(colors: [brass, Color(red: 0.20, green: 0.23, blue: 0.13), Color(red: 0.40, green: 0.32, blue: 0.16)]),
            startPoint: CGPoint(x: 15, y: 10), endPoint: CGPoint(x: 24, y: 22)))
        context.stroke(bowl, with: .color(palette.color.opacity(0.72)), lineWidth: 0.55)
        let opening = Path(ellipseIn: CGRect(x: 12, y: 10.8, width: 20, height: 4.6))
        context.fill(opening, with: .color(Color(red: 0.07, green: 0.11, blue: 0.075)))
        context.stroke(opening, with: .color(brass), lineWidth: 0.65)
        let spout = polygon([CGPoint(x: 30, y: 12), CGPoint(x: 36, y: 11), CGPoint(x: 40, y: 9),
            CGPoint(x: 39, y: 15), CGPoint(x: 32, y: 17)])
        plate(spout, color: brass, in: &context, stroke: palette.color.opacity(0.72), width: 0.55)
        var wick = Path(); wick.move(to: CGPoint(x: 37.3, y: 12)); wick.addLine(to: CGPoint(x: 39, y: 9.3))
        context.stroke(wick, with: .color(Color(red: 0.10, green: 0.105, blue: 0.07)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        if phase > 0 {
            var reflection = context; reflection.clip(to: bowl)
            reflection.fill(Path(ellipseIn: CGRect(x: 24, y: 13, width: 14, height: 5)), with: .radialGradient(
                Gradient(colors: [Color(red: 1, green: 0.77, blue: 0.28).opacity(phase * 0.58), .clear]),
                center: CGPoint(x: 34, y: 14), startRadius: 0, endRadius: 10))
            var flame = Path(); flame.move(to: CGPoint(x: 38.2, y: 11.3))
            flame.addCurve(to: CGPoint(x: 38.5, y: 11.3 - 9.2 * phase), control1: CGPoint(x: 34.4, y: 9.5 - 3 * phase), control2: CGPoint(x: 39.4, y: 8 - 5.3 * phase))
            flame.addCurve(to: CGPoint(x: 38.2, y: 11.3), control1: CGPoint(x: 43, y: 8.5 - 3.8 * phase), control2: CGPoint(x: 42.2, y: 11.2))
            context.fill(flame, with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.58, blue: 0.15), Color(red: 1, green: 0.88, blue: 0.39)]),
                startPoint: CGPoint(x: 38.5, y: 2), endPoint: CGPoint(x: 38.5, y: 11.3)))
            let core = Path(ellipseIn: CGRect(x: 37.5, y: 10.2 - 3.8 * phase, width: 2.3, height: 4.8 * phase))
            context.fill(core, with: .color(Color(red: 1, green: 0.97, blue: 0.71).opacity(phase)))
        }
    }
}
