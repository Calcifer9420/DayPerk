import SwiftUI

struct BrewFormFieldShape: Shape {
    var style: BrewVisualStyle

    func path(in rect: CGRect) -> Path {
        guard style == .ink else { return BrewContour(style: style, radius: style == .porcelain ? 8 : 5).path(in: rect) }
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        return Path { p in
            p.move(to: CGPoint(x: x + 1.5, y: y + 0.7))
            p.addCurve(to: CGPoint(x: x + w - 1.5, y: y + 0.7),
                control1: CGPoint(x: x + w * 0.3, y: y + 0.2), control2: CGPoint(x: x + w * 0.7, y: y + 1))
            p.addQuadCurve(to: CGPoint(x: x + w - 0.6, y: y + 2), control: CGPoint(x: x + w - 0.5, y: y + 0.7))
            p.addLine(to: CGPoint(x: x + w - 0.6, y: y + h - 2))
            p.addQuadCurve(to: CGPoint(x: x + w - 1.5, y: y + h - 0.7), control: CGPoint(x: x + w - 0.5, y: y + h - 0.7))
            p.addCurve(to: CGPoint(x: x + 1.5, y: y + h - 0.7),
                control1: CGPoint(x: x + w * 0.7, y: y + h - 0.2), control2: CGPoint(x: x + w * 0.3, y: y + h - 1))
            p.addQuadCurve(to: CGPoint(x: x + 0.6, y: y + h - 2), control: CGPoint(x: x + 0.5, y: y + h - 0.7))
            p.addLine(to: CGPoint(x: x + 0.6, y: y + 2))
            p.addQuadCurve(to: CGPoint(x: x + 1.5, y: y + 0.7), control: CGPoint(x: x + 0.5, y: y + 0.7))
            p.closeSubpath()
        }
    }
}

struct BrewFormFieldAccent: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if style == .cyberpunk || style == .artDeco {
                BrewButtonInteractionAccent(style: style, palette: palette, active: active)
            } else {
                Canvas { context, size in
                    let w = size.width, h = size.height
                    guard w > 10, h > 10 else { return }
                    let box = CGRect(x: 2, y: 2, width: w - 4, height: h - 4)
                    switch style {
                    case .ink: break
                    case .gothic:
                        context.stroke(BrewFormFieldShape(style: style).path(in: box),
                            with: .color(palette.secondary.opacity(0.4)), lineWidth: 0.7)
                    case .ukiyoe:
                        let fold = Path { p in
                            p.move(to: CGPoint(x: 2, y: h - 7)); p.addLine(to: CGPoint(x: 7, y: h - 2))
                            p.addLine(to: CGPoint(x: 2, y: h - 2)); p.closeSubpath()
                        }
                        context.fill(fold, with: .color(palette.color.opacity(0.28)))
                    case .anime:
                        var edge = Path()
                        edge.move(to: CGPoint(x: 2, y: h - 3)); edge.addQuadCurve(to: CGPoint(x: w - 2, y: h - 3),
                            control: CGPoint(x: w * 0.5, y: h - 1))
                        context.stroke(edge, with: .color(palette.color.opacity(0.28)), lineWidth: 1.5)
                    case .bauhaus:
                        context.fill(Path(CGRect(x: 1.5, y: 3, width: 3, height: h - 6)), with: .color(palette.color.opacity(0.8)))
                    case .porcelain:
                        context.fill(Path(ellipseIn: CGRect(x: 2, y: 1, width: min(25, w * 0.3), height: h * 0.6)),
                            with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .clear]),
                                center: CGPoint(x: 9, y: 3), startRadius: 0, endRadius: 16))
                    case .western:
                        context.stroke(BrewFormFieldShape(style: style).path(in: box),
                            with: .linearGradient(Gradient(colors: [.black.opacity(0.2), palette.surface.opacity(0.5)]),
                                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)), lineWidth: 1)
                    case .cubism:
                        let plane = Path { p in
                            p.move(to: CGPoint(x: 1, y: h * 0.3)); p.addLine(to: CGPoint(x: 5, y: 2))
                            p.addLine(to: CGPoint(x: 3, y: h - 3)); p.addLine(to: CGPoint(x: 1, y: h - 1)); p.closeSubpath()
                        }
                        context.fill(plane, with: .color(palette.secondary.opacity(0.42)))
                    case .persian:
                        context.stroke(BrewFormFieldShape(style: style).path(in: box),
                            with: .color(palette.secondary.opacity(0.45)), lineWidth: 0.7)
                    default: break
                    }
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
        Canvas { context, _ in
            context.translateBy(x: 4, y: 4)
            let bounded = progress.isFinite ? min(1, max(0, progress)) : 0
            let phase = reduceMotion ? (bounded < 0.5 ? 0.0 : 1.0) : bounded
            let opacity = selectionOpacity.isFinite ? min(1, max(0, selectionOpacity)) : 0
            let active = phase * opacity
            let box = CGRect(x: 1, y: 1, width: 15, height: 15)
            let contour = BrewContour(style: style, radius: style == .porcelain ? 5 : 3).path(in: box)
            let base = palette.surface.opacity(reduceTransparency ? 1 : style == .ink ? 0.8 : 0.72)
            let fill = palette.color.opacity(opacity * (style == .ink ? 0.035 : 1))
            if style == .anime {
                context.fill(contour.offsetBy(dx: 1, dy: 1), with: .color(palette.secondary.opacity(0.32)))
            }
            context.fill(contour, with: .color(base))
            var selection = context
            selection.clip(to: contour)
            Self.drawSelection(in: &selection, style: style, color: fill, phase: phase)
            context.stroke(contour, with: .color((style == .bauhaus ? palette.secondary : palette.color)
                .opacity(pressed ? 0.95 : hovered ? 0.82 : style == .ink ? 0.68 + active * 0.12 : 0.52 + active * 0.28)),
                lineWidth: style == .anime || style == .bauhaus ? 1.3 : style == .ink ? 1.1 : 0.85)
            switch style {
            case .cyberpunk:
                let corner = Path { p in
                    p.move(to: CGPoint(x: 3, y: 6)); p.addLine(to: CGPoint(x: 6, y: 3)); p.addLine(to: CGPoint(x: 10, y: 3))
                }
                context.stroke(corner, with: .color(palette.color.opacity(0.38 + active * 0.4)), lineWidth: 0.65)
            case .gothic:
                let inner = BrewContour(style: style, radius: 2).path(in: box.insetBy(dx: 1.6, dy: 1.6))
                context.stroke(inner, with: .color(palette.secondary.opacity(0.42 * (1 - active))), lineWidth: 0.5)
                context.stroke(inner, with: .color(palette.onAccent.opacity(0.42 * active)), lineWidth: 0.5)
            case .ukiyoe:
                let edge = BrewContour(style: style, radius: 2).path(in: box.insetBy(dx: 1.3, dy: 1.3))
                context.stroke(edge, with: .color(palette.surface.opacity(0.5)), lineWidth: 0.45)
            case .artDeco:
                let inner = BrewContour(style: style, radius: 2).path(in: box.insetBy(dx: 1.5, dy: 1.5))
                context.stroke(inner, with: .color(palette.color.opacity(0.55 * (1 - active))), lineWidth: 0.5)
                context.stroke(inner, with: .color(palette.onAccent.opacity(0.55 * active)), lineWidth: 0.5)
            case .porcelain:
                context.fill(Path(ellipseIn: CGRect(x: 2, y: 1.5, width: 10, height: 7)),
                    with: .radialGradient(Gradient(colors: [.white.opacity(0.5), .clear]),
                        center: CGPoint(x: 5, y: 3), startRadius: 0, endRadius: 8))
            case .western:
                context.stroke(contour.offsetBy(dx: 0, dy: 0.7), with: .color(.black.opacity(0.14)), lineWidth: 0.7)
                let inner = BrewContour(style: style, radius: 2).path(in: box.insetBy(dx: 1.6, dy: 1.6))
                context.stroke(inner, with: .color(palette.color.opacity(0.35 * (1 - active))), lineWidth: 0.55)
                context.stroke(inner, with: .color(palette.surface.opacity(0.35 * active)), lineWidth: 0.55)
            case .cubism:
                let plane = Path { p in
                    p.move(to: CGPoint(x: 1, y: 4)); p.addLine(to: CGPoint(x: 5, y: 1))
                    p.addLine(to: CGPoint(x: 3, y: 10)); p.closeSubpath()
                }
                context.fill(plane, with: .color(palette.secondary.opacity(0.4)))
            case .persian:
                context.stroke(BrewContour(style: style, radius: 2).path(in: box.insetBy(dx: 1.5, dy: 1.5)),
                    with: .color(palette.secondary.opacity(0.7)), lineWidth: 0.65)
            default: break
            }
            if !reduceMotion {
                var transition = context; transition.opacity = opacity
                Self.drawTransition(in: &transition, style: style, palette: palette, phase: phase)
            }
            var check = context
            check.opacity = opacity * (style == .ink ? 1 : min(1, phase * 3))
            if style == .ink {
                let stroke = Self.inkStroke.trimmedPath(from: 0, to: phase)
                    .strokedPath(StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                check.clip(to: stroke)
                check.fill(Self.inkMark, with: .color(palette.color))
                var bristle = Path()
                bristle.move(to: CGPoint(x: 7.5, y: 10)); bristle.addQuadCurve(to: CGPoint(x: 18.1, y: -1.4),
                    control: CGPoint(x: 13, y: 3))
                check.stroke(bristle, with: .color(palette.color.opacity(0.35)), lineWidth: 0.35)
            } else {
                let mark = Path { p in
                    p.move(to: CGPoint(x: 4.1, y: 8.5)); p.addLine(to: CGPoint(x: 7.2, y: 11.3))
                    p.addLine(to: CGPoint(x: 12.8, y: 5.5))
                }
                Self.drawMark(in: &check, path: mark, style: style, color: palette.onAccent, phase: phase)
            }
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
        let box = CGRect(x: 1, y: 1, width: 15, height: 15)
        switch style {
        case .cyberpunk:
            context.fill(Path(CGRect(x: 1, y: 1, width: 15, height: 15 * phase)), with: .color(color))
        case .postImpressionism:
            for i in 0 ..< 5 {
                let amount = min(1, max(0, phase * 1.8 - Double(i) * 0.2))
                let x = 1 + Double(i) * 3
                var dab = Path(); dab.move(to: CGPoint(x: x, y: 17))
                dab.addLine(to: CGPoint(x: x + 4, y: 17 - 19 * amount))
                context.stroke(dab, with: .color(color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
        case .gothic:
            for i in 0 ..< 4 {
                let amount = min(1, max(0, phase * 1.6 - Double(i) * 0.18))
                let x = 1 + Double(i) * 3.75
                context.fill(Path(CGRect(x: x, y: 16 - 15 * amount, width: 3.8, height: 15 * amount)), with: .color(color))
            }
        case .ukiyoe:
            let wave = Path { p in
                p.move(to: CGPoint(x: 0, y: 18)); p.addLine(to: CGPoint(x: 0, y: 18 - phase * 20))
                p.addCurve(to: CGPoint(x: 18, y: 18 - phase * 20), control1: CGPoint(x: 6, y: 14 - phase * 20), control2: CGPoint(x: 12, y: 22 - phase * 20))
                p.addLine(to: CGPoint(x: 18, y: 18)); p.closeSubpath()
            }
            context.fill(wave, with: .color(color))
        case .artDeco:
            context.fill(Path(CGRect(x: 8.5 - phase * 7.5, y: 1, width: phase * 15, height: 15)), with: .color(color))
        case .bauhaus:
            let radius = 23 * phase
            context.fill(Path(ellipseIn: CGRect(x: 1 - radius, y: 1 - radius, width: radius * 2, height: radius * 2)), with: .color(color))
        case .porcelain:
            let radius = phase * 12
            context.fill(Path(ellipseIn: CGRect(x: 8.5 - radius, y: 8.5 - radius, width: radius * 2, height: radius * 2)), with: .color(color))
        case .cubism:
            for i in 0 ..< 3 {
                let x = Double(i) * 6 - (1 - phase) * 8
                let plane = Path { p in
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + 10, y: 0))
                    p.addLine(to: CGPoint(x: x + 3, y: 18)); p.addLine(to: CGPoint(x: x - 7, y: 18)); p.closeSubpath()
                }
                context.fill(plane, with: .color(color.opacity(phase)))
            }
        case .persian:
            for i in 0 ..< 4 {
                let amount = min(1, max(0, phase * 1.8 - Double(i) * 0.24))
                let x = i.isMultiple(of: 2) ? 1.0 : 8.5, y = i < 2 ? 1.0 : 8.5
                context.fill(Path(CGRect(x: x, y: y, width: 7.5 * amount, height: 7.5)), with: .color(color))
            }
        case .western:
            context.opacity *= min(1, phase * 2)
            context.fill(Path(box.insetBy(dx: (1 - phase) * 3, dy: (1 - phase) * 3)), with: .color(color))
        default:
            context.fill(Path(box), with: .color(color.opacity(phase)))
        }
    }

    static func drawMark(in context: inout GraphicsContext, path: Path, style: BrewVisualStyle, color: Color, phase: Double) {
        guard phase > 0 else { return }
        var amount = phase
        switch style {
        case .anime, .western:
            let scale = style == .western ? 1 + (1 - phase) * 0.35 : 0.65 + min(1, phase * 1.5) * 0.35
            context.translateBy(x: 8.5, y: 8.5); context.scaleBy(x: scale, y: scale); context.translateBy(x: -8.5, y: -8.5)
            context.opacity *= min(1, phase * 2); amount = 1
        case .cyberpunk, .gothic:
            context.clip(to: Path(CGRect(x: 0, y: 0, width: 17, height: 17 * phase)))
            amount = 1
        case .porcelain, .ukiyoe, .persian:
            context.opacity *= phase; amount = 1
        case .cubism:
            context.translateBy(x: (1 - phase) * 3, y: -(1 - phase) * 2)
            context.opacity *= phase; amount = 1
        default: break
        }
        context.stroke(path.trimmedPath(from: 0, to: amount), with: .color(color),
            style: StrokeStyle(lineWidth: style == .bauhaus ? 2.1 : 1.8,
                lineCap: style == .bauhaus ? .square : .round, lineJoin: .round))
        if style == .postImpressionism {
            context.stroke(path.trimmedPath(from: 0, to: amount).offsetBy(dx: 0.6, dy: -0.4),
                with: .color(color.opacity(0.55)), style: StrokeStyle(lineWidth: 0.55, lineCap: .round))
        }
    }

    static func drawTransition(in context: inout GraphicsContext, style: BrewVisualStyle, palette: BrewPalette, phase: Double) {
        guard phase.isFinite, phase > 0, phase < 1, style != .ink else { return }
        var effect = context
        effect.clip(to: Path(CGRect(x: -3, y: -3, width: 23, height: 23)))
        let pulse = sin(phase * .pi)
        let accent = palette.color
        switch style {
        case .custom:
            let radius = 3 + phase * 10
            effect.stroke(Path(ellipseIn: CGRect(x: 8.5 - radius, y: 8.5 - radius, width: radius * 2, height: radius * 2)),
                with: .color(accent.opacity(pulse * 0.7)), lineWidth: 1.4 - phase * 0.6)
        case .cyberpunk:
            let circuit = Path { p in
                p.move(to: CGPoint(x: 0, y: 10)); p.addLine(to: CGPoint(x: 0, y: 3))
                p.addLine(to: CGPoint(x: 4, y: -1)); p.addLine(to: CGPoint(x: 14, y: -1))
                p.addLine(to: CGPoint(x: 18, y: 3)); p.addLine(to: CGPoint(x: 18, y: 14))
                p.addLine(to: CGPoint(x: 14, y: 18)); p.addLine(to: CGPoint(x: 3, y: 18))
            }
            let trail = circuit.trimmedPath(from: max(0, phase - 0.32), to: phase)
            effect.stroke(trail, with: .color(accent.opacity(pulse * 0.4)), lineWidth: 3.2)
            effect.stroke(trail, with: .color(accent.opacity(pulse)), lineWidth: 1)
            let packet = Path { p in
                p.move(to: CGPoint(x: 13, y: 5)); p.addLine(to: CGPoint(x: 17, y: 1))
                p.addLine(to: CGPoint(x: 20, y: 1))
            }
            effect.stroke(packet.trimmedPath(from: max(0, phase * 1.5 - 0.35), to: min(1, phase * 1.5)),
                with: .color(palette.secondary.opacity(pulse)), lineWidth: 1.2)
        case .postImpressionism:
            for index in 0 ..< 5 {
                let amount = min(1, max(0, phase * 2 - Double(index) * 0.18))
                let x = -1 + Double(index) * 4.3
                let dab = Path { p in
                    p.move(to: CGPoint(x: x - 0.8, y: 17.8))
                    p.addQuadCurve(to: CGPoint(x: x + 2.2, y: -0.5), control: CGPoint(x: x - 0.2, y: 8))
                }
                effect.stroke(dab.trimmedPath(from: 0, to: amount),
                    with: .color((index.isMultiple(of: 2) ? palette.secondary : accent).opacity(pulse * 0.8)),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        case .gothic:
            let window = Path { p in
                p.move(to: CGPoint(x: -0.5, y: 18)); p.addLine(to: CGPoint(x: -0.5, y: 7))
                p.addQuadCurve(to: CGPoint(x: 8.5, y: -2), control: CGPoint(x: 0, y: 1))
                p.addQuadCurve(to: CGPoint(x: 17.5, y: 7), control: CGPoint(x: 17, y: 1))
                p.addLine(to: CGPoint(x: 17.5, y: 18))
            }
            effect.stroke(window.trimmedPath(from: 0, to: phase), with: .color(accent.opacity(pulse * 0.9)), lineWidth: 1.1)
            var illumination = effect
            illumination.clip(to: BrewContour(style: style, radius: 3).path(in: CGRect(x: 1, y: 1, width: 15, height: 15)))
            illumination.fill(Path(CGRect(x: 1, y: 1, width: 15, height: 15)),
                with: .radialGradient(Gradient(colors: [Color.white.opacity(pulse * 0.85),
                    palette.secondary.opacity(pulse * 0.5), .clear]), center: CGPoint(x: 8.5, y: 16 - phase * 15), startRadius: 0, endRadius: 8))
        case .ukiyoe:
            let spread = 0.14 + phase * 1.20
            let center = CGPoint(x: 8.5, y: 16.5)
            var fan = Path()
            fan.move(to: center)
            fan.addArc(center: center, radius: 18,
                startAngle: .radians(-.pi / 2 - spread), endAngle: .radians(-.pi / 2 + spread), clockwise: false)
            fan.closeSubpath()
            effect.fill(fan, with: .color(palette.secondary.opacity(pulse * 0.5)))
            for index in -3 ... 3 {
                let angle = -.pi / 2 + Double(index) * spread / 3
                var rib = Path()
                rib.move(to: center)
                rib.addLine(to: CGPoint(x: center.x + cos(angle) * 18, y: center.y + sin(angle) * 18))
                effect.stroke(rib, with: .color(accent.opacity(pulse * 0.85)), lineWidth: 0.75)
            }
        case .anime:
            for (center, delay) in [(CGPoint(x: 16, y: 1), 0.0), (CGPoint(x: 0, y: 16), 0.22)] {
                let strength = sin(min(1, max(0, (phase - delay) / (1 - delay))) * .pi)
                let radius = strength * 3
                let star = Path { p in
                    p.move(to: CGPoint(x: center.x, y: center.y - radius))
                    p.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: center)
                    p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: center)
                    p.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: center)
                    p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: center)
                }
                effect.fill(star, with: .color(accent.opacity(strength)))
                effect.stroke(star, with: .color(palette.secondary.opacity(strength * 0.9)), lineWidth: 0.6)
            }
            effect.stroke(Path(ellipseIn: CGRect(x: -0.5, y: -0.5, width: 18, height: 18)),
                with: .color(palette.secondary.opacity(pulse * 0.4)), lineWidth: 1)
        case .artDeco:
            for index in -3 ... 3 {
                let angle = -.pi / 2 + Double(index) * 0.30
                let length = 5 + phase * 17
                var ray = Path()
                ray.move(to: CGPoint(x: 8.5 + cos(angle) * 8, y: 17 + sin(angle) * 8))
                ray.addLine(to: CGPoint(x: 8.5 + cos(angle) * length, y: 17 + sin(angle) * length))
                effect.stroke(ray, with: .color(accent.opacity(pulse * (index.isMultiple(of: 2) ? 0.9 : 0.65))), lineWidth: 0.9)
            }
            let frame = BrewContour(style: style, radius: 2).path(in: CGRect(x: -1, y: -1, width: 19, height: 19))
            effect.stroke(frame.trimmedPath(from: 0, to: phase), with: .color(accent.opacity(pulse * 0.8)), lineWidth: 0.6)
        case .bauhaus:
            let travel = (1 - phase) * 6
            effect.fill(Path(ellipseIn: CGRect(x: -2 + travel, y: -2, width: 5, height: 5)), with: .color(palette.secondary.opacity(pulse)))
            effect.fill(Path(CGRect(x: 15, y: 15 - travel, width: 4, height: 4)), with: .color(accent.opacity(pulse)))
            let triangle = Path { p in
                p.move(to: CGPoint(x: 18 - travel, y: -1)); p.addLine(to: CGPoint(x: 12 - travel, y: -1))
                p.addLine(to: CGPoint(x: 18 - travel, y: 5)); p.closeSubpath()
            }
            effect.fill(triangle, with: .color(palette.secondary.opacity(pulse * 0.8)))
        case .porcelain:
            let center = CGPoint(x: -2 + phase * 21, y: 3 + phase * 7)
            var glaze = effect
            glaze.clip(to: BrewContour(style: style, radius: 5).path(in: CGRect(x: 1, y: 1, width: 15, height: 15)))
            glaze.fill(Path(ellipseIn: CGRect(x: center.x - 6, y: center.y - 11, width: 12, height: 22)),
                with: .radialGradient(Gradient(colors: [.white.opacity(pulse * 0.95), .white.opacity(pulse * 0.35), .clear]),
                    center: center, startRadius: 0, endRadius: 9))
            for index in 0 ..< 4 {
                var petal = effect
                petal.translateBy(x: 16, y: 1)
                petal.rotate(by: .radians(Double(index) * .pi / 2 + phase * 0.3))
                let length = 1 + pulse * 3.5
                let leaf = Path { p in
                    p.move(to: .zero)
                    p.addQuadCurve(to: CGPoint(x: 0, y: -length), control: CGPoint(x: -length * 0.65, y: -length * 0.6))
                    p.addQuadCurve(to: .zero, control: CGPoint(x: length * 0.65, y: -length * 0.6))
                }
                petal.stroke(leaf, with: .color(accent.opacity(pulse * 0.8)), lineWidth: 0.8)
            }
        case .western:
            let inset = -2 + phase * 3
            let stamp = BrewContour(style: style, radius: 2).path(in: CGRect(x: inset, y: inset, width: 17 - inset * 2, height: 17 - inset * 2))
            effect.stroke(stamp.offsetBy(dx: 0, dy: 0.6), with: .color(.black.opacity(pulse * 0.3)), lineWidth: 1.4)
            effect.stroke(stamp, with: .color(accent.opacity(pulse * 0.9)), lineWidth: 0.8)
        case .cubism:
            for index in 0 ..< 3 {
                let shift = (1 - phase) * Double(4 - index)
                let x = -1 + Double(index) * 6
                let plane = Path { p in
                    p.move(to: CGPoint(x: x + shift, y: -1)); p.addLine(to: CGPoint(x: x + 6 + shift, y: 3))
                    p.addLine(to: CGPoint(x: x + 2 - shift, y: 18)); p.closeSubpath()
                }
                effect.fill(plane, with: .color((index == 1 ? palette.secondary : accent).opacity(pulse * 0.65)))
            }
        case .persian:
            for index in 0 ..< 8 {
                var petal = effect
                petal.translateBy(x: 8.5, y: 8.5)
                petal.rotate(by: .radians(Double(index) * .pi / 4))
                let length = 4 + phase * 11
                let leaf = Path { p in
                    p.move(to: CGPoint(x: 0, y: -5))
                    p.addQuadCurve(to: CGPoint(x: 0, y: -length), control: CGPoint(x: -2, y: -length * 0.7))
                    p.addQuadCurve(to: CGPoint(x: 0, y: -5), control: CGPoint(x: 2, y: -length * 0.7))
                }
                petal.fill(leaf, with: .color((index.isMultiple(of: 2) ? accent : palette.secondary).opacity(pulse * 0.85)))
            }
        case .ink: break
        }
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
