import SwiftUI

struct BrewButtonInteractionAccent: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var active: Bool
    var pressed = false
    var prominent = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            switch style.skin.buttonAccent {
            case .none: EmptyView()
            case .treatment:
                BrewInteractionAccent(treatment: style.skin.chartTreatment, palette: palette, active: active, pressed: pressed)
            case .cubist:
                BrewCubistControlAccent(palette: palette, separation: active && !pressed && !reduceMotion ? 1 : 0,
                    opaque: reduceTransparency).opacity(active ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: active)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: pressed)
            case .material:
                material.opacity(active ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: active)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private var material: some View {
        let skin = style.skin
        return Canvas { context, size in
            guard size.width > 8, size.height > 8 else { return }
            skin.drawButtonAccent(in: context, size: size, palette: palette, color: prominent ? palette.onAccent : palette.color, pressed: pressed)
        }
    }
}

struct BrewInteractionAccent: View {
    var treatment: WorkStatusChartTreatment
    var palette: BrewPalette
    var active: Bool
    var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                if treatment == .deco, !reduceTransparency {
                    Rectangle().fill(LinearGradient(colors: [.clear, .white.opacity(0.16), .clear],
                        startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(12, size.width * 0.45), height: size.height * 2)
                        .rotationEffect(.degrees(-22))
                        .offset(x: active ? size.width * 0.18 : -size.width * 0.35)
                }
                if [.woodblock, .leather].contains(treatment) {
                    WorkStatusChartTexture(treatment: treatment, stroke: .horizontal, color: palette.color)
                        .mask(VStack(spacing: 0) {
                            Rectangle().frame(height: 2.5)
                            Spacer(minLength: 0)
                            Rectangle().frame(height: 2.5)
                        }).opacity(0.8)
                }
                if treatment == .collage {
                    BrewCubistControlAccent(palette: palette, separation: active && !pressed && !reduceMotion ? 1 : 0,
                        opaque: reduceTransparency)
                        .animation(reduceMotion ? nil : .easeOut(duration: pressed ? 0.10 : 0.16), value: pressed)
                }
                Canvas { context, canvas in
                    let width = canvas.width, height = canvas.height
                    guard width > 8, height > 8 else { return }
                    let ink = palette.color.opacity(reduceTransparency ? 1 : pressed ? 0.8 : 0.62)
                    let top = min(4.0, height / 5), bottom = height - top
                    let start = min(7.0, width / 5), end = width - start
                    func line(_ points: [CGPoint], color: Color, thickness: CGFloat = 0.8) {
                        var path = Path()
                        guard let first = points.first else { return }
                        path.move(to: first)
                        points.dropFirst().forEach { path.addLine(to: $0) }
                        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: thickness, lineCap: .round))
                    }
                    switch treatment {
                    case .plain: break
                    case .ink:
                        context.fill(BrewFormFieldShape(style: .ink).path(in: CGRect(x: 1.2, y: 1.2,
                            width: width - 2.4, height: height - 2.4)), with: .color(palette.color.opacity(0.06)))
                    case .neon:
                        line([CGPoint(x: start, y: top + 5), CGPoint(x: start + 5, y: top), CGPoint(x: min(end, start + 22), y: top)], color: ink, thickness: 1.2)
                        line([CGPoint(x: end - 5, y: bottom), CGPoint(x: end, y: bottom - 5)], color: palette.secondary)
                    case .impasto: break
                    case .stainedGlass:
                        line([CGPoint(x: start, y: top + 4), CGPoint(x: start + 4, y: top), CGPoint(x: start + 8, y: top + 4)], color: ink)
                    case .woodblock:
                        line([CGPoint(x: end - 14, y: bottom), CGPoint(x: end, y: bottom)], color: ink)
                        line([CGPoint(x: end - 12, y: bottom - 2), CGPoint(x: end, y: bottom - 2)], color: ink.opacity(0.5), thickness: 0.5)
                    case .cel:
                        let x = end - 2, y = top + 3
                        line([CGPoint(x: x - 3, y: y), CGPoint(x: x + 3, y: y)], color: ink)
                        line([CGPoint(x: x, y: y - 3), CGPoint(x: x, y: y + 3)], color: ink)
                    case .deco:
                        line([CGPoint(x: start, y: top + 5), CGPoint(x: start, y: top), CGPoint(x: start + 14, y: top)], color: ink)
                        line([CGPoint(x: start + 2, y: top + 6), CGPoint(x: start + 2, y: top + 2), CGPoint(x: start + 12, y: top + 2)], color: ink.opacity(0.65), thickness: 0.5)
                    case .geometric:
                        context.fill(Path(CGRect(x: start, y: bottom - 1.5, width: max(1, end - start), height: 1.5)), with: .color(ink))
                    case .porcelain:
                        line([CGPoint(x: start, y: top), CGPoint(x: min(end, width * 0.6), y: top)], color: .white.opacity(0.9), thickness: 1.2)
                    case .leather:
                        for index in 0 ..< 3 {
                            let x = start + CGFloat(index) * 4
                            line([CGPoint(x: x, y: bottom - 1), CGPoint(x: x + 2, y: bottom - 1)], color: ink, thickness: 0.6)
                        }
                    case .collage: break
                    case .ornamental:
                        let x = end - 3, y = top + 3
                        line([CGPoint(x: x - 3, y: y), CGPoint(x: x, y: y - 3), CGPoint(x: x + 3, y: y), CGPoint(x: x, y: y + 3), CGPoint(x: x - 3, y: y)], color: ink, thickness: 0.7)
                    }
                }
            }.frame(width: size.width, height: size.height).clipped()
        }
        .opacity(active ? 1 : 0)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: active)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewCubistControlAccent: View, Animatable {
    var palette: BrewPalette
    var separation: Double
    var opaque = false
    var animatableData: Double {
        get { separation }
        set { separation = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 12, size.height > 12 else { return }
            let phase = separation.isFinite ? min(1, max(0, separation)) : 0
            let width = min(17, max(7, size.width * 0.18)), height = min(6, max(3, size.height * 0.18))
            let x = size.width - min(7, size.width / 5) - width - 1
            let y = size.height - min(4, size.height / 5) - height
            func piece(_ points: [CGPoint]) -> Path {
                var path = Path()
                guard let first = points.first else { return path }
                path.move(to: first)
                points.dropFirst().forEach { path.addLine(to: $0) }
                path.closeSubpath()
                return path
            }
            var back = context
            back.translateBy(x: -phase * 0.9, y: phase * 0.45)
            let lower = piece([CGPoint(x: x, y: y + height * 0.25), CGPoint(x: x + width * 0.72, y: y),
                CGPoint(x: x + width, y: y + height * 0.8), CGPoint(x: x + width * 0.18, y: y + height)])
            back.fill(lower, with: .color(palette.surface.opacity(opaque ? 1 : 0.92)))
            back.stroke(lower, with: .color(palette.color.opacity(0.52)), lineWidth: 0.55)
            var front = context
            front.translateBy(x: phase * 0.9, y: -phase * 0.6)
            if !opaque { front.addFilter(.shadow(color: .black.opacity(0.12), radius: 0.45 + phase * 0.2, x: 0.2, y: 0.3 + phase * 0.35)) }
            let upper = piece([CGPoint(x: x + width * 0.38, y: y - 0.3), CGPoint(x: x + width, y: y + height * 0.25),
                CGPoint(x: x + width * 0.65, y: y + height), CGPoint(x: x + width * 0.24, y: y + height * 0.58)])
            front.fill(upper, with: .color(palette.secondary.opacity(opaque ? 1 : 0.70)))
            front.stroke(upper, with: .color(palette.color.opacity(0.65)), lineWidth: 0.45)
            var fold = Path()
            fold.move(to: CGPoint(x: x + width * 0.38, y: y - 0.3))
            fold.addLine(to: CGPoint(x: x + width * 0.65, y: y + height))
            front.stroke(fold, with: .color(palette.surface.opacity(0.72)), lineWidth: 0.4)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
