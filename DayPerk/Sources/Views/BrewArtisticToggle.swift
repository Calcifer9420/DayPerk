import AppKit
import SwiftUI

struct BrewArtisticToggle: View, Animatable {
    let style: BrewVisualStyle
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
        if style.skin.toggleArtwork == .gothicWindows {
            BrewGothicToggle(progress: progress, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
        } else {
            Canvas { context, size in
                let phase = min(1, max(0, progress))
                context.scaleBy(x: size.width / 44, y: size.height / 24)
                switch style.skin.toggleArtwork {
                case .starryCloud: cloud(&context, phase: phase)
                case .fan: fan(&context, phase: phase)
                default: break
                }
            }.frame(width: 44, height: 24)
                .scaleEffect(pressed ? 0.98 : 1)
                .accessibilityHidden(true)
        }
    }

    private func cloud(_ context: inout GraphicsContext, phase: Double) {
        let scene = BrewPostImpressionScene(progress: phase)
        let frame = Path(roundedRect: CGRect(x: 0.7, y: 1, width: 42.6, height: 22), cornerRadius: 8)
        context.fill(frame, with: .linearGradient(Gradient(colors: [Color(red: 0.035 + 0.21 * phase, green: 0.065 + 0.40 * phase, blue: 0.18 + 0.54 * phase),
            Color(red: 0.10 + 0.39 * phase, green: 0.16 + 0.45 * phase, blue: 0.31 + 0.47 * phase)]),
            startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 44, y: 24)))
        var moon = context
        moon.clip(to: frame)
        moon.opacity = scene.moonOpacity
        moon.draw(Image("PostImpressionMoon").interpolation(.high), in: scene.moonFrame)
        var sun = context
        sun.clip(to: frame)
        sun.opacity = scene.sunOpacity
        sun.draw(Image("PostImpressionSun").interpolation(.high), in: scene.sunFrame)
        var cloud = context
        cloud.addFilter(.colorMultiply(scene.cloudTint))
        cloud.addFilter(.brightness(scene.cloudBrightness))
        cloud.draw(Image("PostImpressionCloud").interpolation(.high), in: scene.cloudFrame)
        context.stroke(frame, with: .color(palette.color.opacity(enabled && (hovered || pressed) ? 0.95 : 0.5)), lineWidth: hovered ? 1.1 : 0.65)
    }

    private func fan(_ context: inout GraphicsContext, phase: Double) {
        let center = CGPoint(x: 22, y: 21)
        let spread = 0.15 + phase * 1.1, radius = 18.5
        let start = -.pi / 2 - spread / 2, end = -.pi / 2 + spread / 2
        var paper = Path(); paper.move(to: center)
        paper.addLine(to: CGPoint(x: center.x + cos(start) * radius, y: center.y + sin(start) * radius))
        paper.addArc(center: center, radius: radius, startAngle: .radians(start), endAngle: .radians(end), clockwise: false)
        paper.closeSubpath()
        context.fill(paper, with: .color(palette.secondary))
        context.stroke(paper, with: .color(palette.color.opacity(enabled && (hovered || pressed) ? 1 : 0.85)),
            style: StrokeStyle(lineWidth: enabled && hovered ? 1.15 : 0.8, lineCap: .round, lineJoin: .round))
        for fold in 0 ... 5 {
            let angle = start + (end - start) * Double(fold) / 5
            var crease = Path(); crease.move(to: center)
            crease.addLine(to: CGPoint(x: center.x + cos(angle) * (radius - 1), y: center.y + sin(angle) * (radius - 1)))
            context.stroke(crease, with: .color(palette.surface.opacity(0.45)), lineWidth: 0.55)
        }
        context.fill(Path(ellipseIn: CGRect(x: center.x - 1, y: center.y - 1, width: 2, height: 2)), with: .color(palette.color))
    }

}

struct BrewPostImpressionScene {
    var progress: Double
    private var phase: Double { progress.isFinite ? min(1, max(0, progress)) : 0 }
    var cloudFrame: CGRect { CGRect(x: 1.5 + 16 * phase, y: 9 - sin(.pi * phase) * 0.6, width: 25, height: 12.5) }
    var sunFrame: CGRect {
        CGRect(x: 12.75 - 10.25 * phase, y: 11.25 - 8.85 * sin(.pi * phase / 2), width: 10.5, height: 10.5)
    }
    var moonFrame: CGRect {
        CGRect(x: 31 - 10.25 * phase, y: 2.4 + 8.85 * (1 - cos(.pi * phase / 2)), width: 10.5, height: 10.5)
    }
    var sunOpacity: Double { min(1, phase * 8) }
    var moonOpacity: Double { min(1, (1 - phase) * 8) }
    var cloudTint: Color { Color(red: 0.50 + 0.50 * phase, green: 0.61 + 0.36 * phase, blue: 0.88 - 0.12 * phase) }
    var cloudBrightness: Double { -0.08 + 0.105 * phase }
}
