import SwiftUI

struct BrewFormFieldShape: Shape {
    var style: BrewVisualStyle

    func path(in rect: CGRect) -> Path { style.skin.fieldShape(in: rect) }
}

struct BrewFormFieldAccent: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let skin = style.skin
        Group {
            if skin.fieldAccentUsesButtonAccent {
                BrewButtonInteractionAccent(style: style, palette: palette, active: active)
            } else {
                Canvas { context, size in
                    guard size.width > 10, size.height > 10 else { return }
                    skin.drawFieldAccent(in: context, size: size, palette: palette)
                }.opacity(active ? 1 : 0)
            }
        }.animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: active)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewCheckboxArtwork: View, Animatable {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var progress: Double
    var hovered = false
    var pressed = false
    var selectionOpacity: Double = 1
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var animatableData: Double {
        get { progress.isFinite ? min(1, max(0, progress)) : 0 }
        set { progress = newValue }
    }

    var body: some View {
        let skin = style.skin
        Canvas { context, _ in
            context.translateBy(x: 4, y: 4)
            let bounded = progress.isFinite ? min(1, max(0, progress)) : 0
            let phase = reduceMotion ? (bounded < 0.5 ? 0.0 : 1.0) : bounded
            let opacity = selectionOpacity.isFinite ? min(1, max(0, selectionOpacity)) : 0
            let active = phase * opacity
            let box = CGRect(x: 1, y: 1, width: 15, height: 15)
            let contour = skin.contourPath(in: box, radius: skin.checkboxRadius)
            let base = palette.surface.opacity(reduceTransparency ? 1 : skin.checkboxBaseOpacity)
            let fill = palette.color.opacity(opacity * skin.checkboxFillStrength)
            if skin.hasOffsetShadow {
                context.fill(contour.offsetBy(dx: 1, dy: 1), with: .color(palette.secondary.opacity(0.32)))
            }
            context.fill(contour, with: .color(base))
            var selection = context
            selection.clip(to: contour)
            Self.drawSelection(in: &selection, style: style, color: fill, phase: phase)
            context.stroke(contour, with: .color((skin.usesSecondaryTint ? palette.secondary : palette.color)
                .opacity(pressed ? 0.95 : hovered ? 0.82 : skin.checkboxStrokeOpacity(active: active))),
                lineWidth: skin.checkboxStrokeWidth)
            skin.drawCheckboxDecoration(in: &context, box: box, contour: contour, palette: palette, active: active)
            if !reduceMotion {
                var transition = context; transition.opacity = opacity
                Self.drawTransition(in: &transition, style: style, palette: palette, phase: phase)
            }
            var check = context
            skin.drawCheckmark(in: &check, palette: palette, phase: phase, opacity: opacity)
            if pressed {
                context.fill(contour, with: .color((phase > 0.5 ? palette.onAccent : palette.color).opacity(0.10)))
            }
        }.frame(width: 25, height: 25).offset(x: -4, y: -4)
            .frame(width: 17, height: 17, alignment: .topLeading)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: pressed)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    static func drawSelection(in context: inout GraphicsContext, style: BrewVisualStyle, color: Color, phase: Double) {
        guard phase > 0 else { return }
        style.skin.drawCheckboxSelection(in: &context, color: color, phase: phase)
    }

    static func drawMark(in context: inout GraphicsContext, path: Path, skin: any BrewSkin, color: Color, phase: Double) {
        guard phase > 0 else { return }
        let amount = skin.revealCheckMark(in: &context, phase: phase)
        context.stroke(path.trimmedPath(from: 0, to: amount), with: .color(color),
            style: StrokeStyle(lineWidth: skin.checkMarkWidth, lineCap: skin.checkMarkCap, lineJoin: .round))
        if skin.paintedCheckMark {
            context.stroke(path.trimmedPath(from: 0, to: amount).offsetBy(dx: 0.6, dy: -0.4),
                with: .color(color.opacity(0.55)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round))
        }
    }

    static func drawTransition(in context: inout GraphicsContext, style: BrewVisualStyle, palette: BrewPalette, phase: Double) {
        guard phase.isFinite, phase > 0, phase < 1 else { return }
        var effect = context
        effect.clip(to: Path(CGRect(x: -3, y: -3, width: 23, height: 23)))
        style.skin.drawCheckboxTransition(in: &effect, palette: palette, phase: phase, pulse: sin(phase * .pi))
    }

    static var inkStroke: Path {
        Path { path in
            path.move(to: CGPoint(x: -0.7, y: 7.4))
            path.addQuadCurve(to: CGPoint(x: 5.5, y: 12.5), control: CGPoint(x: 2.6, y: 8.8))
            path.addQuadCurve(to: CGPoint(x: 17.8, y: -1.8), control: CGPoint(x: 11.2, y: 4.4))
        }
    }

    static var inkMark: Path {
        Path { p in
            p.move(to: CGPoint(x: -0.7, y: 7.4))
            p.addCurve(to: CGPoint(x: 5.4, y: 10.8), control1: CGPoint(x: 1.9, y: 7.4), control2: CGPoint(x: 3, y: 9.2))
            p.addCurve(to: CGPoint(x: 17.8, y: -1.8), control1: CGPoint(x: 8.9, y: 5.7), control2: CGPoint(x: 13.3, y: 1.2))
            p.addCurve(to: CGPoint(x: 7, y: 14.8), control1: CGPoint(x: 14.5, y: 3.4), control2: CGPoint(x: 11.1, y: 11.1))
            p.addQuadCurve(to: CGPoint(x: 4, y: 13.8), control: CGPoint(x: 5.6, y: 16.1))
            p.addCurve(to: CGPoint(x: -0.7, y: 7.4), control1: CGPoint(x: 1.9, y: 11.3), control2: CGPoint(x: 0.5, y: 9.1))
            p.closeSubpath()
        }
    }
}
