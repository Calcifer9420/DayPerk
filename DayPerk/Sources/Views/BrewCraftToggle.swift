import SwiftUI

private struct BrewTogglePressedKey: EnvironmentKey {
    static let defaultValue = false
}

private struct BrewTogglePointerKey: EnvironmentKey {
    static let defaultValue: CGPoint? = nil
}

extension EnvironmentValues {
    var brewTogglePointer: CGPoint? {
        get { self[BrewTogglePointerKey.self] }
        set { self[BrewTogglePointerKey.self] = newValue }
    }

    var brewTogglePressed: Bool {
        get { self[BrewTogglePressedKey.self] }
        set { self[BrewTogglePressedKey.self] = newValue }
    }
}

struct BrewCraftToggle: View {
    var style: BrewVisualStyle
    var progress: Double
    var palette: BrewPalette
    var hovered: Bool
    var enabled: Bool
    var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hovered = enabled && self.hovered
        let pressed = enabled && self.pressed
        Group {
            switch style.skin.toggleArtwork {
            case .inkstone: BrewInkCraftToggle(progress: progress, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
            case .porcelainBowl: BrewPorcelainCraftToggle(progress: progress, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
            case .saloon: BrewWesternCraftToggle(progress: progress, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
            case .starryCloud, .gothicWindows, .fan:
                BrewArtisticToggle(style: style, progress: progress, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
            case .pinwheel, .steppedRocker, .geometricSlider, .paperBoat, .oilLamp:
                BrewDecorativeToggle(style: style, progress: progress, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
            case .native, .circuit: EmptyView()
            }
        }.frame(width: 44, height: 24)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: pressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

enum BrewInkToggleGeometry {
    static let pool = CGRect(x: 10, y: 3, width: 24, height: 18)
    static let rippleDuration = 0.6
    static let reducedRippleDuration = 0.22

    static func rippleOrigin(_ point: CGPoint?) -> CGPoint {
        guard let point, point.x.isFinite, point.y.isFinite, Path(ellipseIn: pool).contains(point) else {
            return CGPoint(x: pool.midX, y: pool.midY)
        }
        return point
    }
}

struct BrewInkRippleEvent: Identifiable {
    let id = UUID()
    var origin: CGPoint
    var started: Date
    var reducedMotion: Bool
    var duration: Double { reducedMotion ? BrewInkToggleGeometry.reducedRippleDuration : BrewInkToggleGeometry.rippleDuration }
    func progress(at date: Date) -> Double { min(1, max(0, date.timeIntervalSince(started) / duration)) }
}

struct BrewInkRippleVisual: View {
    var origin: CGPoint
    var progress: Double
    var reducedMotion = false
    var enabled = true

    var body: some View {
        Canvas { context, _ in
            let phase = progress.isFinite ? min(1, max(0, progress)) : 1
            guard enabled && phase < 1 else { return }
            context.clip(to: Path(ellipseIn: BrewInkToggleGeometry.pool))
            let opacity = (1 - phase) * (reducedMotion ? 0.24 : 0.74)
            let radius = reducedMotion ? 3.2 : 1.3 + phase * 14
            for index in 0 ..< (reducedMotion ? 1 : 2) {
                let r = radius - Double(index) * 4.3
                guard r > 0 else { continue }
                let ring = Path(ellipseIn: CGRect(x: origin.x - r, y: origin.y - r * 0.72, width: r * 2, height: r * 1.44))
                var shadow = context; shadow.translateBy(x: 0, y: 0.35)
                shadow.stroke(ring, with: .color(.black.opacity(opacity * 0.24)), lineWidth: 0.9)
                context.stroke(ring, with: .color(.white.opacity(opacity * (index == 0 ? 1 : 0.65))),
                    style: StrokeStyle(lineWidth: index == 0 ? 0.65 : 0.45, lineCap: .round))
            }
        }.frame(width: 44, height: 24).allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewInkCraftToggle: View {
    var progress: Double
    var palette: BrewPalette
    var hovered: Bool
    var enabled: Bool
    var pressed = false
    @Environment(\.brewTogglePointer) private var pointer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ripple: BrewInkRippleEvent?
    private var phase: Double { progress.isFinite ? min(1, max(0, progress)) : 0 }

    var body: some View {
        ZStack {
            BrewRoundInkstoneShape().fill(LinearGradient(colors: [Color(red: 0.46, green: 0.47, blue: 0.41), Color(red: 0.22, green: 0.24, blue: 0.20)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(BrewRoundInkstoneShape().stroke(.black.opacity(0.36), lineWidth: 0.5))
                .frame(width: 34, height: 24)
            Ellipse().fill(LinearGradient(colors: [Color(red: 0.70, green: 0.71, blue: 0.65), Color(red: 0.48, green: 0.50, blue: 0.43)],
                startPoint: .top, endPoint: .bottom)).frame(width: 24, height: 18)
                .overlay {
                    Ellipse().fill(LinearGradient(colors: [Color(red: 0.14, green: 0.16, blue: 0.125), Color(red: 0.035, green: 0.05, blue: 0.03)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                        .opacity(0.10 + phase * 0.86)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.7), value: phase)
                        .blur(radius: 0.2).clipShape(Ellipse())
                }
                .overlay(Ellipse().stroke(.black.opacity(0.42), lineWidth: 0.55))
            Ellipse().fill(.white.opacity(0.06 + 0.05 * phase)).frame(width: 10, height: 1.2)
                .rotationEffect(.degrees(-18)).offset(x: -2, y: -4)
            BrewRoundInkstoneShape().stroke(.white.opacity(enabled && pressed ? 0.58 : enabled && hovered ? 0.32 : 0.08), lineWidth: 0.5)
                .frame(width: 33, height: 23).animation(nil, value: pressed)
            if let event = ripple {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { context in
                    BrewInkRippleVisual(origin: event.origin, progress: event.progress(at: context.date), reducedMotion: event.reducedMotion, enabled: enabled)
                }.transition(.identity).transaction { $0.animation = nil }.task(id: event.id) {
                    do { try await Task.sleep(for: .seconds(event.duration)) } catch { return }
                    if ripple?.id == event.id { ripple = nil }
                }
            }
        }.frame(width: 44, height: 24)
            .onChange(of: pressed) { _, down in
                if enabled && down {
                    withTransaction(Transaction(animation: nil)) {
                        ripple = BrewInkRippleEvent(origin: BrewInkToggleGeometry.rippleOrigin(pointer), started: Date(), reducedMotion: reduceMotion)
                    }
                }
            }
            .onChange(of: enabled) { _, active in if !active { ripple = nil } }
            .onChange(of: reduceMotion) { _, _ in ripple = nil }
            .onDisappear { ripple = nil }
    }
}


struct BrewRoundInkstoneShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.49, 0.025))
        path.addCurve(to: p(0.97, 0.47), control1: p(0.78, 0.015), control2: p(0.995, 0.20))
        path.addCurve(to: p(0.55, 0.975), control1: p(0.985, 0.78), control2: p(0.80, 0.98))
        path.addCurve(to: p(0.035, 0.60), control1: p(0.25, 0.99), control2: p(0.025, 0.86))
        path.addCurve(to: p(0.49, 0.025), control1: p(0.005, 0.29), control2: p(0.20, 0.02))
        path.closeSubpath()
        return path
    }
}

struct BrewPorcelainCraftToggle: View, Animatable {
    var progress: Double
    var palette: BrewPalette
    var hovered: Bool
    var enabled: Bool
    var pressed = false
    private var phase: Double { progress.isFinite ? min(1, max(0, progress)) : 0 }
    var animatableData: Double { get { progress } set { progress = newValue } }

    var body: some View {
        Canvas { context, _ in
            func glaze(_ black: (Double, Double, Double), _ white: (Double, Double, Double)) -> Color {
                Color(red: black.0 + (white.0 - black.0) * phase,
                      green: black.1 + (white.1 - black.1) * phase,
                      blue: black.2 + (white.2 - black.2) * phase)
            }
            let down = enabled && pressed
            let lift = down ? 0.55 : enabled && hovered ? -0.25 : 0
            let face = Path(ellipseIn: CGRect(x: 9, y: 1.5 + lift, width: 26, height: down ? 19.8 : 20.3))
            let base = Path(ellipseIn: CGRect(x: 9.4, y: 4 + lift, width: 25.2, height: 18.1))
            var shadow = context
            shadow.addFilter(.blur(radius: down ? 0.65 : 0.95))
            shadow.fill(Path(ellipseIn: CGRect(x: 10.7, y: 18.5, width: 23, height: 4)),
                        with: .color(Color(red: 0.05, green: 0.10, blue: 0.13).opacity(down ? 0.25 : 0.20)))
            context.fill(base, with: .linearGradient(Gradient(colors: [
                glaze((0.035, 0.042, 0.050), (0.73, 0.77, 0.77)),
                glaze((0.012, 0.018, 0.025), (0.43, 0.49, 0.51))
            ]), startPoint: CGPoint(x: 22, y: 16), endPoint: CGPoint(x: 22, y: 23)))
            context.fill(face, with: .radialGradient(Gradient(stops: [
                .init(color: glaze((0.21, 0.22, 0.24), (1.00, 1.00, 0.98)), location: 0),
                .init(color: glaze((0.095, 0.105, 0.12), (0.96, 0.97, 0.95)), location: 0.38),
                .init(color: glaze((0.026, 0.033, 0.043), (0.83, 0.86, 0.85)), location: 0.76),
                .init(color: glaze((0.014, 0.020, 0.028), (0.59, 0.66, 0.68)), location: 1)
            ]), center: CGPoint(x: 18, y: 5 + lift), startRadius: 0, endRadius: 23))
            var reflection = context
            reflection.clip(to: face)
            reflection.addFilter(.blur(radius: 1.05))
            reflection.fill(Path(ellipseIn: CGRect(x: 12.2, y: 2.3 + lift, width: 16.8, height: 8.4)),
                with: .radialGradient(Gradient(colors: [.white.opacity(0.16 + phase * 0.44 + (enabled && hovered ? 0.04 : 0)), .clear]),
                    center: CGPoint(x: 19.2, y: 5 + lift), startRadius: 0, endRadius: 9.5))
            var gloss = context
            gloss.clip(to: face)
            gloss.addFilter(.blur(radius: 0.55))
            gloss.fill(Path(ellipseIn: CGRect(x: 14.1, y: 4 + lift, width: 9.8, height: 3.1)),
                       with: .color(.white.opacity(0.13 + phase * 0.46)))
            context.stroke(face, with: .linearGradient(Gradient(colors: [
                .white.opacity(0.18 + phase * 0.56),
                glaze((0.02, 0.03, 0.04), (0.38, 0.47, 0.51)).opacity(0.65)
            ]), startPoint: CGPoint(x: 18, y: 1), endPoint: CGPoint(x: 27, y: 22)), lineWidth: 0.4)
        }.frame(width: 44, height: 24)
    }
}

struct BrewWesternCraftToggle: View {
    var progress: Double
    var palette: BrewPalette
    var hovered: Bool
    var enabled: Bool
    var pressed = false
    private var phase: Double { progress.isFinite ? min(1, max(0, progress)) : 0 }

    var body: some View {
        ZStack {
            Canvas { context, _ in
                let band = Path(roundedRect: CGRect(x: 2, y: 6, width: 40, height: 12), cornerRadius: 2.4)
                var shadow = context
                shadow.addFilter(.shadow(color: .black.opacity(0.16), radius: 0.6, x: 0.2, y: 0.6))
                shadow.fill(band, with: .color(Color(red: 0.28, green: 0.22, blue: 0.16)))
                context.fill(band, with: .linearGradient(Gradient(colors: [
                    Color(red: 0.39, green: 0.31, blue: 0.23), Color(red: 0.30, green: 0.235, blue: 0.17),
                    Color(red: 0.34, green: 0.27, blue: 0.195)
                ]), startPoint: CGPoint(x: 2, y: 6), endPoint: CGPoint(x: 2, y: 18)))
                context.stroke(band, with: .color(Color(red: 0.23, green: 0.18, blue: 0.13).opacity(0.55)), lineWidth: 0.35)
            }
            BrewMaterialTexture(style: .western, palette: palette, strength: 0.48)
                .frame(width: 40, height: 12).clipShape(RoundedRectangle(cornerRadius: 2.4)).position(x: 22, y: 12)
            Canvas { context, _ in
                let thread = Color(red: 0.57, green: 0.47, blue: 0.34)
                for y in [8.0, 16.0] {
                    for index in 0 ..< 7 {
                        let x = 4.0 + Double(index) * 5.4, dip = index.isMultiple(of: 2) ? 0.10 : -0.08
                        var stitch = Path()
                        stitch.move(to: CGPoint(x: x, y: y))
                        stitch.addQuadCurve(to: CGPoint(x: x + 1.3, y: y + dip), control: CGPoint(x: x + 0.6, y: y + 0.12))
                        context.stroke(stitch, with: .color(thread.opacity(0.6)), style: StrokeStyle(lineWidth: 0.3, lineCap: .round))
                    }
                }
                for x in [12.2, 23.3, 34.4] {
                    let hole = Path(ellipseIn: CGRect(x: x - 0.44, y: 11.57, width: 0.88, height: 0.86))
                    context.fill(hole, with: .color(Color(red: 0.12, green: 0.095, blue: 0.07).opacity(0.7)))
                    var edge = Path()
                    edge.move(to: CGPoint(x: x - 0.3, y: 12.45))
                    edge.addQuadCurve(to: CGPoint(x: x + 0.3, y: 12.45), control: CGPoint(x: x, y: 12.62))
                    context.stroke(edge, with: .color(thread.opacity(0.38)), lineWidth: 0.22)
                }

                let x = 3 + 21 * phase
                let outer = Path(roundedRect: CGRect(x: x, y: 3.6, width: 15, height: 16.8), cornerRadius: 4.3)
                let inner = Path(roundedRect: CGRect(x: x + 1.65, y: 5.3, width: 11.7, height: 13.4), cornerRadius: 2.8)
                var ring = Path(); ring.addPath(outer); ring.addPath(inner)
                var shadow = context
                shadow.addFilter(.shadow(color: .black.opacity(0.22), radius: 0.65, x: 0.3, y: 0.7))
                shadow.fill(ring, with: .color(Color(red: 0.31, green: 0.27, blue: 0.20)), style: FillStyle(eoFill: true))
                context.fill(ring, with: .linearGradient(Gradient(stops: [
                    .init(color: Color(red: 0.29, green: 0.26, blue: 0.20), location: 0),
                    .init(color: Color(red: 0.70, green: 0.64, blue: 0.49), location: 0.18),
                    .init(color: Color(red: 0.51, green: 0.45, blue: 0.32), location: 0.36),
                    .init(color: Color(red: 0.39, green: 0.34, blue: 0.25), location: 0.57),
                    .init(color: Color(red: 0.64, green: 0.57, blue: 0.41), location: 0.78),
                    .init(color: Color(red: 0.29, green: 0.25, blue: 0.18), location: 1)
                ]), startPoint: CGPoint(x: x + 4, y: 3.6), endPoint: CGPoint(x: x + 10, y: 20.4)), style: FillStyle(eoFill: true))
                context.stroke(outer, with: .color(Color(red: 0.30, green: 0.26, blue: 0.20).opacity(0.45)), lineWidth: 0.25)
                context.stroke(inner, with: .color(Color(red: 0.24, green: 0.20, blue: 0.15).opacity(0.55)), lineWidth: 0.35)
                var worn = context
                worn.clip(to: ring, style: FillStyle(eoFill: true))
                for index in 0 ..< 11 {
                    let u = x + 0.8 + Double((index * 37) % 53) / 4
                    let v = 4.2 + Double((index * 19) % 57) / 4
                    worn.fill(Path(ellipseIn: CGRect(x: u, y: v, width: 0.45, height: 0.28)),
                        with: .color(Color(red: 0.20, green: 0.19, blue: 0.14).opacity(0.2)))
                }
                var highlight = Path()
                highlight.move(to: CGPoint(x: x + 4.3, y: 4.0)); highlight.addLine(to: CGPoint(x: x + 10.6, y: 4.0))
                context.stroke(highlight, with: .color(Color(red: 0.91, green: 0.85, blue: 0.69).opacity(enabled && hovered ? 0.48 : 0.24)),
                    style: StrokeStyle(lineWidth: 0.3, lineCap: .round))
                var pin = Path()
                pin.move(to: CGPoint(x: x + 1.8, y: 12))
                pin.addLine(to: CGPoint(x: x + 10.4, y: 12 - (1 - phase) * 3.1))
                context.stroke(pin, with: .color(Color(red: 0.26, green: 0.23, blue: 0.17).opacity(0.8)),
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round))
                context.stroke(pin, with: .linearGradient(Gradient(colors: [
                    Color(red: 0.71, green: 0.65, blue: 0.50), Color(red: 0.48, green: 0.42, blue: 0.30)
                ]), startPoint: CGPoint(x: x + 2, y: 10), endPoint: CGPoint(x: x + 10, y: 13)),
                    style: StrokeStyle(lineWidth: 0.78, lineCap: .round))
                let hinge = Path(roundedRect: CGRect(x: x + 1.25, y: 10.7, width: 0.95, height: 2.6), cornerRadius: 0.4)
                context.fill(hinge, with: .color(Color(red: 0.55, green: 0.49, blue: 0.36)))
            }
        }.frame(width: 44, height: 24).scaleEffect(enabled && pressed ? 0.985 : 1)
    }
}
