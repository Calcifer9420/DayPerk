import SwiftUI

struct BrewRewardGoalsTheme: ViewModifier {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var override
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.rewardGoalReducedMotionOverride) private var reducedMotionOverride
    private var reduceMotion: Bool { reducedMotionOverride ?? systemReduceMotion }
    private var style: BrewVisualStyle { override ?? appearance.style }
    private var palette: BrewPalette { paletteOverride ?? appearance.palette }

    func body(content: Content) -> some View {
        content.environment(\.rewardGoalProgressRenderer, style.skin.isPlain ? nil : .init { presentation in
            AnyView(BrewRewardGoalTrack(style: style, palette: palette, presentation: presentation))
        }).environment(\.rewardGoalProgressAccent, palette.color)
            .environment(\.rewardGoalCheckboxRenderer, .init { AnyView(Toggle($0).toggleStyle(BrewToggleStyle(checkbox: true))) })
            .environment(\.rewardGoalDeletionEffect, reduceMotion ? nil : style.skin.goalDeletionEffect)
            .environment(\.rewardGoalCelebrationStyleID, style.skin.celebration.styleID(for: .goalAchieved))
            .modifier(BrewRewardGoalSurfaceTheme())
    }
}

struct BrewRewardGoalTrack: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var presentation: RewardGoalProgressPresentation
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.rewardGoalReducedMotionOverride) private var reducedMotionOverride
    private var reduceMotion: Bool { reducedMotionOverride ?? systemReduceMotion }
    @State private var hovered = false
    @State private var visible = false

    var body: some View {
        Group {
            if style.skin.goalTrack == .energy && visible && !reduceMotion && presentation.magnitude > 0 {
                TimelineView(.animation(minimumInterval: 1 / 24)) { context in
                    drawing(phase: context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8)
                }
            } else { drawing(phase: 0.25) }
        }.onHover { hovered = $0 }.onAppear { visible = true }.onDisappear { visible = false }
            .help(L10n.text(presentation.isNegative ? "goals.progress.loss" : "goals.progress.gain"))
    }

    private func drawing(phase: Double) -> some View {
        BrewRewardGoalTrackDrawing(style: style, palette: palette, fraction: presentation.fraction, phase: phase, hovered: hovered)
    }
}

struct BrewRewardGoalTrackDrawing: View, Animatable {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var fraction: Double
    var phase: Double
    var hovered: Bool
    var animatableData: Double { get { fraction } set { fraction = newValue } }
    private var negative: Bool { fraction < 0 }
    private var layers: RewardGoalProgressLayers { RewardGoalProgressLayers(fraction: fraction) }
    private var track: BrewGoalTrackKind { style.skin.goalTrack }
    private var accent: Color { negative ? shade(0xD34B59) : track == .energy ? shade(0x4DE5B1) : palette.color }
    private var edge: Color { palette.color.opacity(palette.isDark ? 0.68 : 0.62) }

    var body: some View {
        Group {
            if track == .ink { inkTrack }
            else {
                Canvas(rendersAsynchronously: true) { context, size in
                    let rect = CGRect(x: 2, y: 4, width: max(1, size.width - 4), height: 20)
                    draw(context, rect: rect, region: nil, step: 0)
                    if layers.hasBaseLayer {
                        var completed = context
                        completed.opacity = layers.currentLayerFraction > 0 ? (palette.isDark ? 0.30 : 0.27) : 1
                        draw(completed, rect: rect, region: rect, step: layers.baseColorStep)
                    }
                    if layers.currentLayerFraction > 0 {
                        let width = rect.width * layers.currentLayerFraction
                        let region = CGRect(x: negative ? rect.maxX - width : rect.minX, y: rect.minY, width: width, height: rect.height)
                        draw(context, rect: rect, region: region, step: layers.currentColorStep)
                    }
                }
            }
        }.accessibilityHidden(true)
    }

    private var inkTrack: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width - 4)
            ZStack(alignment: negative ? .trailing : .leading) {
                inkBand(palette.color.opacity(0.23), width: width)
                if layers.hasBaseLayer {
                    inkBand(color(layers.baseColorStep), width: width)
                        .opacity(layers.currentLayerFraction > 0 ? 0.3 : 1)
                }
                if layers.currentLayerFraction > 0 {
                    inkBand(color(layers.currentColorStep), width: width * layers.currentLayerFraction)
                }
            }.frame(width: width, height: 20).padding(.horizontal, 2).padding(.vertical, 4)
        }
    }

    private func inkBand(_ color: Color, width: CGFloat) -> some View {
        BrewHorizontalInkBrush(color: color).frame(width: width, height: 20)
            .scaleEffect(x: negative ? 1 : -1, y: 1)
    }

    private func shade(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }

    private func color(_ step: Int) -> Color {
        if negative { return [shade(0xEF5364), shade(0xFF796B), shade(0xF76A9F), shade(0xFF8C83)][step] }
        if step == 0 { return accent }
        return [accent, palette.secondary, palette.color, palette.secondary][step]
    }

    private func draw(_ context: GraphicsContext, rect: CGRect, region: CGRect?, step: Int) {
        var clipped = context
        if let region { clipped.clip(to: Path(region)) }
        let fill = region == nil ? nil : color(step)
        switch track {
        case .energy: energy(clipped, rect, fill: fill)
        case .ink, .none: break
        case .glass: glass(clipped, rect, fill: fill)
        case .glaze: glaze(clipped, rect, fill: fill)
        case .leather: leather(clipped, rect, fill: fill)
        case .paint: paint(clipped, rect, region: region, fill: fill)
        case .woodblock: woodblock(clipped, rect, region: region, fill: fill)
        case .deco: deco(clipped, rect, region: region, fill: fill)
        case .geometry: geometry(clipped, rect, fill: fill, cubist: false)
        case .collage: geometry(clipped, rect, fill: fill, cubist: true)
        case .mosaic: mosaic(clipped, rect, fill: fill)
        case .sky: sky(clipped, rect, fill: fill)
        }
    }

    private func energy(_ context: GraphicsContext, _ rect: CGRect, fill: Color?) {
        let shape = BrewContour(style: .cyberpunk, radius: 5).path(in: rect)
        context.fill(shape, with: .color(palette.canvas.opacity(0.96)))
        context.stroke(shape, with: .color(fill ?? edge), lineWidth: hovered ? 1.2 : 0.8)
        let count = max(5, Int(rect.width / 14)), step = (rect.width - 12) / Double(count)
        let breath = pow((sin(phase * .pi * 2) + 1) / 2, 2)
        for index in 0 ..< count {
            let block = CGRect(x: rect.minX + 6 + Double(index) * step, y: rect.minY + 4, width: max(2, step - 3), height: 12)
            let grouped = (sin(phase * .pi * 2 + Double(index / 4) * 0.7) + 1) / 2
            let alpha = fill == nil ? 0.18 : 0.74 + 0.22 * grouped
            context.fill(Path(block), with: .color((fill ?? palette.secondary).opacity(alpha)))
            if let fill {
                context.fill(Path(CGRect(x: block.minX + 1, y: block.minY + 1, width: max(0, block.width - 2), height: 2)), with: .color(.white.opacity(0.22 + 0.25 * breath)))
                context.fill(Path(CGRect(x: block.minX + 1, y: block.maxY - 2, width: max(0, block.width - 2), height: 1)), with: .color(fill.opacity(0.55)))
            }
        }
        if fill != nil {
            context.stroke(shape, with: .color((fill ?? accent).opacity(0.20 + 0.36 * breath)), lineWidth: hovered ? 2.0 : 1.1)
        }
    }

    private func glass(_ context: GraphicsContext, _ rect: CGRect, fill: Color?) {
        let outer = Path(roundedRect: rect, cornerRadius: 2)
        context.fill(outer, with: .color(fill == nil ? shade(0x0A1224) : fill!.opacity(0.23)))
        let count = max(4, Int(rect.width / 38)), width = rect.width / Double(count)
        for index in 0 ..< count {
            let x = rect.minX + Double(index) * width
            var arch = Path(); arch.move(to: CGPoint(x: x + 1.5, y: rect.maxY - 1))
            arch.addLine(to: CGPoint(x: x + 1.5, y: rect.minY + 9))
            arch.addQuadCurve(to: CGPoint(x: x + width / 2, y: rect.minY + 1), control: CGPoint(x: x + width * 0.20, y: rect.minY + 3))
            arch.addQuadCurve(to: CGPoint(x: x + width - 1.5, y: rect.minY + 9), control: CGPoint(x: x + width * 0.80, y: rect.minY + 3))
            arch.addLine(to: CGPoint(x: x + width - 1.5, y: rect.maxY - 1)); arch.closeSubpath()
            let jewel = fill == nil ? shade(0x24314B) : negative ? fill! : [shade(0x326DB2), shade(0x7456A7), shade(0x348C85)][index % 3]
            context.fill(arch, with: .linearGradient(Gradient(colors: [jewel.opacity(fill == nil ? 0.7 : 0.95), fill?.opacity(0.75) ?? shade(0x182237), jewel]), startPoint: CGPoint(x: x, y: rect.minY), endPoint: CGPoint(x: x + width, y: rect.maxY)))
            context.stroke(arch, with: .color(palette.color.opacity(fill == nil ? 0.45 : 0.88)), lineWidth: 0.7)
            var lead = Path(); lead.move(to: CGPoint(x: x + width / 2, y: rect.minY + 3)); lead.addLine(to: CGPoint(x: x + width / 2, y: rect.maxY - 1))
            lead.move(to: CGPoint(x: x + 2, y: rect.midY + 3)); lead.addLine(to: CGPoint(x: x + width - 2, y: rect.midY + 3))
            context.stroke(lead, with: .color(shade(0xB49A66).opacity(fill == nil ? 0.35 : 0.8)), lineWidth: 0.65)
            if fill != nil {
                var glint = Path(); glint.move(to: CGPoint(x: x + 5, y: rect.midY + 1)); glint.addQuadCurve(to: CGPoint(x: x + width * 0.47, y: rect.minY + 4), control: CGPoint(x: x + 7, y: rect.minY + 4))
                context.stroke(glint, with: .color(.white.opacity(hovered ? 0.52 : 0.32)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round))
            }
        }
        context.stroke(outer, with: .color(palette.color.opacity(0.76)), lineWidth: 0.85)
    }

    private func glaze(_ context: GraphicsContext, _ rect: CGRect, fill: Color?) {
        let shape = Path(roundedRect: rect.insetBy(dx: 0, dy: 1), cornerRadius: 8)
        context.fill(shape, with: .linearGradient(Gradient(colors: fill == nil ? [shade(0xE2EAE6), shade(0xFAFCF7), shade(0xCEDAD7)] : [fill!.opacity(0.56), fill!, fill!.opacity(0.74)]), startPoint: rect.origin, endPoint: CGPoint(x: rect.minX, y: rect.maxY)))
        context.stroke(shape, with: .color(fill?.opacity(0.94) ?? shade(0x6B8795)), lineWidth: 0.9)
        var clipped = context; clipped.clip(to: shape)
        let scale: CGFloat = 2.5
        let cracks = BrewCeramicCrackle.make(size: CGSize(width: rect.width * scale, height: rect.height * scale))
        for crack in cracks {
            guard let first = crack.points.first else { continue }
            var path = Path(); path.move(to: CGPoint(x: rect.minX + first.x / scale, y: rect.minY + first.y / scale))
            for point in crack.points.dropFirst() { path.addLine(to: CGPoint(x: rect.minX + point.x / scale, y: rect.minY + point.y / scale)) }
            var reflection = clipped; reflection.translateBy(x: -0.22, y: -0.22)
            reflection.stroke(path, with: .color(.white.opacity(crack.tone * (fill == nil ? 0.68 : 0.84))), lineWidth: max(0.24, crack.width / scale))
            clipped.stroke(path, with: .color((fill == nil ? shade(0x4F7185) : shade(0x0D2D53)).opacity(crack.tone * (fill == nil ? 0.76 : 0.48))), lineWidth: max(0.25, crack.width / scale))
        }
        let shine = CGRect(x: rect.minX + 9, y: rect.minY + 3, width: max(1, rect.width - 18), height: 2)
        clipped.fill(Path(roundedRect: shine, cornerRadius: 1), with: .color(.white.opacity(fill == nil ? 0.6 : hovered ? 0.88 : 0.64)))
    }

    private func leather(_ context: GraphicsContext, _ rect: CGRect, fill: Color?) {
        let shape = Path(roundedRect: rect, cornerRadius: 3)
        context.fill(shape, with: .linearGradient(Gradient(colors: fill == nil ? [shade(0xD3BB91), shade(0xE9D5B2)] : [fill!.opacity(0.78), fill!]), startPoint: rect.origin, endPoint: CGPoint(x: rect.minX, y: rect.maxY)))
        context.stroke(shape, with: .color(palette.color.opacity(0.62)), lineWidth: 0.8)
        let seam = Path(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerRadius: 1)
        context.stroke(seam, with: .color(fill == nil ? palette.color.opacity(0.45) : shade(0xF4DBA7).opacity(0.9)), style: StrokeStyle(lineWidth: 0.65, dash: [2.5, 2.5]))
        for index in 0 ..< max(2, Int(rect.width / 44)) {
            let rivet = CGRect(x: rect.minX + 10 + Double(index) * 44, y: rect.midY - 1, width: 2, height: 2)
            context.fill(Path(ellipseIn: rivet), with: .color((fill == nil ? palette.color : shade(0xF7D99E)).opacity(0.6)))
        }
    }

    private func paint(_ context: GraphicsContext, _ rect: CGRect, region: CGRect?, fill: Color?) {
        let count = max(8, Int(rect.width / 10)), step = rect.width / Double(count)
        for index in 0 ..< count {
            let x = rect.minX + Double(negative ? count - 1 - index : index) * step
            var stroke = Path(); stroke.move(to: CGPoint(x: x, y: rect.maxY - 2))
            stroke.addQuadCurve(to: CGPoint(x: x + step - 2, y: rect.minY + 2), control: CGPoint(x: x + 2, y: rect.midY))
            let color = negative ? (fill ?? accent) : [(fill ?? accent), shade(0xE5CB70), shade(0x7393CD)][index % 3]
            context.stroke(stroke, with: .color(color.opacity(fill == nil ? 0.12 : 0.95)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }
    }

    private func woodblock(_ context: GraphicsContext, _ rect: CGRect, region: CGRect?, fill: Color?) {
        let frame = Path(roundedRect: rect.insetBy(dx: 0, dy: 1), cornerRadius: 1.5)
        let paper = shade(0xF5E8CA), ink = shade(0x315C78)
        context.fill(frame, with: .color(fill ?? paper))
        context.stroke(frame, with: .color(fill == nil ? ink.opacity(0.72) : ink), lineWidth: 0.8)
        var print = context
        print.clip(to: frame)
        let spacing = 28.0
        for row in 0 ..< 2 {
            for index in -1 ... Int(ceil(rect.width / spacing)) {
                let centre = CGPoint(x: rect.minX + Double(index) * spacing + (row == 0 ? 0 : spacing / 2),
                                     y: rect.maxY + 5 - Double(row) * 11)
                for radius in [13.0, 9.5, 6.0] {
                    var wave = Path()
                    wave.addArc(center: centre, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                    print.stroke(wave, with: .color(fill == nil ? ink.opacity(0.19) : paper.opacity(0.88)), lineWidth: fill == nil ? 0.45 : 0.8)
                }
            }
        }
        if fill != nil {
            print.stroke(Path(CGRect(x: rect.minX + 1, y: rect.maxY - 2.5, width: max(0, rect.width - 2), height: 0)),
                         with: .color(paper.opacity(0.72)), lineWidth: 0.65)
        }
    }

    private func deco(_ context: GraphicsContext, _ rect: CGRect, region: CGRect?, fill: Color?) {
        let frame = BrewContour(style: .artDeco, radius: 4).path(in: rect)
        let midnight = shade(0x102728), gold = shade(0xD9BA72), light = shade(0xFFF0C5)
        context.fill(frame, with: .color(fill == nil ? midnight : fill!))
        context.stroke(frame, with: .color(gold.opacity(fill == nil ? 0.72 : 0.94)), lineWidth: 0.9)
        var metal = context
        metal.clip(to: frame)
        let inset = rect.insetBy(dx: 3, dy: 3)
        metal.stroke(Path(inset), with: .color((fill == nil ? gold : light).opacity(fill == nil ? 0.26 : 0.55)), lineWidth: 0.6)
        let count = max(1, Int(ceil(rect.width / 32)))
        let spacing = rect.width / Double(count)
        for index in 0 ..< count {
            let x = rect.minX + (Double(index) + 0.5) * spacing
            let centre = CGPoint(x: x, y: rect.maxY - 3.5)
            let radius = min(11.0, spacing * 0.42)
            var rays = Path()
            rays.addArc(center: centre, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            for angle in stride(from: 180.0, through: 360, by: 30) {
                let radians = angle * .pi / 180
                rays.move(to: centre)
                rays.addLine(to: CGPoint(x: centre.x + cos(radians) * radius, y: centre.y + sin(radians) * radius))
            }
            metal.stroke(rays, with: .color((fill == nil ? gold : negative ? light : midnight).opacity(fill == nil ? 0.23 : 0.60)),
                         style: StrokeStyle(lineWidth: 0.65, lineCap: .round))
            var diamond = Path()
            diamond.addLines([CGPoint(x: x - 1.8, y: centre.y - 0.5), CGPoint(x: x, y: centre.y - 3),
                              CGPoint(x: x + 1.8, y: centre.y - 0.5), CGPoint(x: x, y: centre.y + 1.5)])
            diamond.closeSubpath()
            metal.fill(diamond, with: .color((fill == nil ? gold : light).opacity(fill == nil ? 0.35 : 0.88)))
        }
    }

    private func geometry(_ context: GraphicsContext, _ rect: CGRect, fill: Color?, cubist: Bool) {
        let shape = BrewContour(style: cubist ? .cubism : .bauhaus, radius: 4).path(in: rect)
        context.fill(shape, with: .color(fill ?? (cubist ? shade(0xB3A38A) : shade(0xDAD6C9))))
        context.stroke(shape, with: .color(palette.color.opacity(0.75)), lineWidth: 0.9)
        var clipped = context; clipped.clip(to: shape)
        let width = cubist ? 35.0 : 29.0
        for index in 0 ..< max(2, Int(ceil(rect.width / width))) {
            let x = rect.minX + Double(index) * width
            var facet = Path(); facet.addLines([CGPoint(x: x, y: rect.maxY), CGPoint(x: x + width * 0.34, y: rect.minY), CGPoint(x: x + width, y: rect.minY), CGPoint(x: x + width * 0.72, y: rect.maxY)]); facet.closeSubpath()
            let tone = fill == nil ? palette.color.opacity(0.15) : negative ? fill!.opacity(index.isMultiple(of: 2) ? 0.65 : 1) : [shade(0xD5B55C), shade(0x4F6B80), palette.color][index % 3]
            clipped.fill(facet, with: .color(tone))
            clipped.stroke(facet, with: .color(fill == nil ? palette.color.opacity(0.28) : shade(0xF8E9C6).opacity(0.55)), lineWidth: 0.65)
            if !cubist, index.isMultiple(of: 3) {
                clipped.fill(Path(ellipseIn: CGRect(x: x + 5, y: rect.midY - 4, width: 8, height: 8)), with: .color(fill == nil ? palette.color.opacity(0.18) : shade(0xF1D868)))
            }
        }
    }

    private func mosaic(_ context: GraphicsContext, _ rect: CGRect, fill: Color?) {
        let shape = Path(roundedRect: rect, cornerRadius: 2)
        context.fill(shape, with: .color(fill?.opacity(0.55) ?? shade(0x173E55)))
        context.stroke(shape, with: .color(palette.color.opacity(0.66)), lineWidth: 0.9)
        var clipped = context; clipped.clip(to: shape)
        let width = 23.0
        for index in 0 ..< max(2, Int(ceil(rect.width / width))) {
            let x = rect.minX + Double(index) * width + width / 2
            var diamond = Path(); diamond.addLines([CGPoint(x: x, y: rect.minY + 2), CGPoint(x: x + width / 2 - 2, y: rect.midY), CGPoint(x: x, y: rect.maxY - 2), CGPoint(x: x - width / 2 + 2, y: rect.midY)]); diamond.closeSubpath()
            clipped.fill(diamond, with: .color(fill == nil ? palette.secondary.opacity(0.18) : negative ? fill! : palette.secondary))
            clipped.stroke(diamond, with: .color((fill == nil ? palette.color.opacity(0.30) : shade(0xF2D991))), lineWidth: 0.65)
            clipped.fill(Path(ellipseIn: CGRect(x: x - 1.4, y: rect.midY - 1.4, width: 2.8, height: 2.8)), with: .color((fill == nil ? palette.color : shade(0xFFF1C7)).opacity(fill == nil ? 0.25 : 0.9)))
        }
    }

    private func sky(_ context: GraphicsContext, _ rect: CGRect, fill: Color?) {
        let shape = Path(roundedRect: rect.insetBy(dx: 0, dy: 1), cornerRadius: 8)
        let colors = fill == nil ? [shade(0xC3D5E1), shade(0xEDF4F8)] : negative ? [fill!.opacity(0.68), fill!] : [shade(0x6AB6DE), shade(0xB0CEF0), shade(0xF5CFB5)]
        context.fill(shape, with: .linearGradient(Gradient(colors: colors), startPoint: rect.origin, endPoint: CGPoint(x: rect.maxX, y: rect.maxY)))
        context.stroke(shape, with: .color(fill?.opacity(0.9) ?? shade(0x668CA8)), lineWidth: 0.8)
        var clipped = context; clipped.clip(to: shape)
        for (begin, length, height) in [(0.08, 0.25, 0.62), (0.45, 0.18, 0.36), (0.75, 0.21, 0.70)] {
            let x = rect.minX + rect.width * begin, width = rect.width * length
            let y = rect.minY + rect.height * height
            var cloud = Path(); cloud.move(to: CGPoint(x: x, y: y))
            cloud.addCurve(to: CGPoint(x: x + width * 0.44, y: y - 2.2), control1: CGPoint(x: x + width * 0.13, y: y - 1.5), control2: CGPoint(x: x + width * 0.19, y: y - 5.0))
            cloud.addCurve(to: CGPoint(x: x + width, y: y - 0.2), control1: CGPoint(x: x + width * 0.67, y: y + 0.4), control2: CGPoint(x: x + width * 0.84, y: y - 2.4))
            cloud.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x + width * 0.40, y: y + 3.1))
            clipped.fill(cloud, with: .color(.white.opacity(fill == nil ? 0.32 : 0.66)))
        }
        if fill != nil {
            clipped.fill(Path(roundedRect: CGRect(x: rect.minX + 10, y: rect.minY + 3, width: max(1, rect.width - 20), height: 1), cornerRadius: 1), with: .color(.white.opacity(0.55)))
        }
    }
}
