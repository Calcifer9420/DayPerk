import SwiftUI

extension EnvironmentValues {
    @Entry var isRewardGoalPreview = false
    @Entry var rewardGoalDeletionEffect: RewardGoalDeletionEffect? = nil
    @Entry var isRewardGoalDeparting = false
}

enum RewardGoalDeletionEffect: CaseIterable {
    case beam, wash, glass

    static let sheetDelay = 0.16
    @MainActor static var clock: () -> Date = Date.init

    var duration: Double {
        switch self {
        case .beam: 0.72
        case .wash: 0.98
        case .glass: 1.02
        }
    }

    var collapse: ClosedRange<Double> {
        switch self {
        case .beam: 0.2...0.46
        case .wash: 0.62...0.98
        case .glass: 0.64...1.0
        }
    }

    func remaining(at time: Double) -> CGFloat {
        let p = RewardGoalMotion.segment(time, collapse.lowerBound, collapse.upperBound)
        return 1 - CGFloat(p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2)
    }
}

enum RewardGoalMotion {
    static func segment(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    static func out(_ p: Double) -> Double { 1 - pow(1 - p, 3) }
    static func into(_ p: Double) -> Double { p * p * p }
    static func noise(_ n: Double) -> Double {
        let x = sin(n * 127.1 + 11.7) * 43758.5453
        return x - x.rounded(.down)
    }
}

struct RewardGoalDeparture: ViewModifier {
    let effect: RewardGoalDeletionEffect
    let spacing: CGFloat
    var finish: () -> Void = {}
    @State private var start: Date?
    @State private var height: CGFloat?

    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { _ in
            let time = start.map { max(0, RewardGoalDeletionEffect.clock().timeIntervalSince($0) - RewardGoalDeletionEffect.sheetDelay) } ?? 0
            let remaining = effect.remaining(at: time)
            content.environment(\.isRewardGoalDeparting, true).fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                .modifier(RewardGoalDissolve(effect: effect, time: time))
                .frame(height: height.map { $0 * remaining }, alignment: .center)
                .clipShape(RewardGoalSlotClip(horizontal: 40, vertical: spacing / 2))
                .padding(.bottom, spacing * remaining)
                .onChange(of: time >= effect.duration) { _, done in if done { finish() } }
        }
        .onAppear { start = RewardGoalDeletionEffect.clock() }
        .onDisappear { finish() }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct RewardGoalSlotClip: Shape {
    var horizontal: CGFloat
    var vertical: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -horizontal, dy: -vertical))
    }
}

struct RewardGoalDissolve: ViewModifier {
    let effect: RewardGoalDeletionEffect
    var time: Double

    func body(content: Content) -> some View {
        if time <= 0 {
            content
        } else if time >= effect.duration {
            content.hidden()
        } else {
            switch effect {
            case .beam: RewardGoalBeam(content: content, time: time)
            case .wash: RewardGoalInkWash(content: content, time: time)
            case .glass: RewardGoalStainedGlass(content: content, time: time)
            }
        }
    }
}

private struct RewardGoalSymbolCanvas<Content: View>: View {
    let content: Content
    let bleed: CGFloat
    let draw: (inout GraphicsContext, GraphicsContext.ResolvedSymbol, CGRect) -> Void

    var body: some View {
        content.hidden().overlay {
            GeometryReader { proxy in
                Canvas { context, _ in
                    guard let symbol = context.resolveSymbol(id: 0) else { return }
                    draw(&context, symbol, CGRect(x: bleed, y: bleed, width: proxy.size.width, height: proxy.size.height))
                } symbols: {
                    content.frame(width: proxy.size.width, height: proxy.size.height).tag(0)
                }
                .padding(-bleed)
            }
        }
    }
}

private struct RewardGoalBeam<Content: View>: View {
    let content: Content
    let time: Double

    var body: some View {
        RewardGoalSymbolCanvas(content: content, bleed: 48) { context, symbol, rect in
            card(&context, symbol, rect)
            beam(&context, rect)
        }
    }

    private func card(_ context: inout GraphicsContext, _ symbol: GraphicsContext.ResolvedSymbol, _ rect: CGRect) {
        let visible = 1 - RewardGoalMotion.segment(time, 0.2, 0.235)
        guard visible > 0 else { return }
        let jolt = 1 - RewardGoalMotion.segment(time, 0, 0.07)
        let press = RewardGoalMotion.into(RewardGoalMotion.segment(time, 0.05, 0.21))
        var layer = context
        layer.opacity = visible
        layer.translateBy(x: rect.midX, y: rect.midY)
        layer.scaleBy(x: 1, y: 1 - 0.985 * press)
        layer.translateBy(x: -rect.midX, y: -rect.midY)
        if jolt > 0 {
            let band: CGFloat = 6
            let rows = Int((rect.height / band).rounded(.up))
            for row in 0..<rows {
                let n = Double(row) * 1.7 + 7.3
                let slip = RewardGoalMotion.noise(n) > 0.62 ? CGFloat(RewardGoalMotion.noise(n + 3) - 0.5) * 14 * jolt : 0
                let strip = Path(CGRect(x: rect.minX - 20, y: rect.minY + CGFloat(row) * band, width: rect.width + 40, height: band))
                for (tint, split) in [(Color(red: 1, green: 0.32, blue: 0.61), 3.0), (Color(red: 0.33, green: 0.96, blue: 1), -3.0)] {
                    var fringe = layer
                    fringe.clip(to: strip)
                    fringe.blendMode = .plusLighter
                    fringe.opacity = 0.55 * jolt
                    fringe.addFilter(.colorMultiply(tint))
                    fringe.translateBy(x: slip + CGFloat(split) * jolt, y: 0)
                    fringe.draw(symbol, in: rect)
                }
                var base = layer
                base.clip(to: strip)
                base.translateBy(x: slip, y: 0)
                base.draw(symbol, in: rect)
            }
        } else {
            var squashed = layer
            squashed.addFilter(.brightness(0.75 * press))
            squashed.draw(symbol, in: rect)
            var glow = layer
            glow.blendMode = .plusLighter
            glow.fill(Path(roundedRect: rect, cornerRadius: 8), with: .color(Color(red: 0.33, green: 0.96, blue: 1).opacity(0.55 * press)))
        }
    }

    private func beam(_ context: inout GraphicsContext, _ rect: CGRect) {
        let mid = CGPoint(x: rect.midX, y: rect.midY)
        let cyan = Color(red: 0.33, green: 0.96, blue: 1)
        let pink = Color(red: 1, green: 0.32, blue: 0.61)
        let sun = Color(red: 1, green: 0.87, blue: 0.32)
        context.blendMode = .plusLighter
        let light = RewardGoalMotion.segment(time, 0.17, 0.215) * (1 - RewardGoalMotion.segment(time, 0.43, 0.5))
        let half = halfLength(at: time, width: rect.width)
        if light > 0 && half > 0.5 {
            for (thickness, color, alpha) in [(10.0, cyan, 0.16), (4.5, cyan, 0.5), (1.6, Color.white, 1.0)] {
                let bar = CGRect(x: mid.x - half, y: mid.y - thickness / 2, width: half * 2, height: thickness)
                context.fill(Path(roundedRect: bar, cornerRadius: thickness / 2), with: .color(color.opacity(alpha * light)))
            }
            if time > 0.235 {
                for side in [-1.0, 1.0] {
                    let head = CGPoint(x: mid.x + side * half, y: mid.y)
                    context.fill(Path(ellipseIn: CGRect(x: head.x - 5, y: head.y - 3, width: 10, height: 6)), with: .color(cyan.opacity(0.45 * light)))
                    context.fill(Path(ellipseIn: CGRect(x: head.x - 1.8, y: head.y - 1.8, width: 3.6, height: 3.6)), with: .color(.white.opacity(light)))
                }
            }
        }
        let flash = RewardGoalMotion.segment(time, 0.41, 0.44) * (1 - RewardGoalMotion.segment(time, 0.44, 0.52))
        if flash > 0 {
            let r = 2 + 6 * flash
            context.fill(Path(ellipseIn: CGRect(x: mid.x - r * 2, y: mid.y - r / 2, width: r * 4, height: r)), with: .color(cyan.opacity(0.5 * flash)))
            context.fill(Path(ellipseIn: CGRect(x: mid.x - 2, y: mid.y - 2, width: 4, height: 4)), with: .color(.white.opacity(flash)))
        }
        let count = 64
        for i in 0..<count {
            let side = i.isMultiple(of: 2) ? 1.0 : -1.0
            let birth = 0.235 + 0.19 * Double(i / 2) / Double(count / 2)
            let life = 0.14 + 0.14 * RewardGoalMotion.noise(Double(i))
            let p = (time - birth) / life
            guard p >= 0 && p < 1 else { continue }
            let origin = halfLength(at: birth, width: rect.width)
            let push = RewardGoalMotion.out(p)
            let speed = 6 + 26 * RewardGoalMotion.noise(Double(i) + 40)
            let lift = (RewardGoalMotion.noise(Double(i) + 80) - 0.55) * 14
            let x = mid.x + side * (origin + speed * push)
            let y = mid.y + lift * push + 7 * p * p
            let size = 1.2 + 2.6 * RewardGoalMotion.noise(Double(i) + 120)
            let long = i % 5 == 0 ? 3.2 : 1
            let color = i % 7 == 0 ? pink : i % 11 == 0 ? sun : i % 3 == 0 ? Color.white : cyan
            let chip = CGRect(x: x - size * long / 2, y: y - size / 2, width: size * long, height: size)
            context.fill(Path(chip), with: .color(color.opacity(0.95 * (1 - p * p))))
        }
    }

    private func halfLength(at t: Double, width: CGFloat) -> CGFloat {
        let close = RewardGoalMotion.out(RewardGoalMotion.segment(t, 0.235, 0.425))
        return width / 2 * CGFloat(1 - close)
    }
}

private struct RewardGoalInkWash<Content: View>: View {
    let content: Content
    let time: Double

    var body: some View {
        RewardGoalSymbolCanvas(content: content, bleed: 10) { context, symbol, rect in
            let front = RewardGoalMotion.segment(time, 0, 0.82) * 1.3 - 0.12
            let paper = RewardGoalPaper.image
            layer(&context, rect, paper, threshold: front - 0.07) { layer in
                layer.addFilter(.blur(radius: 4.5))
                layer.addFilter(.colorMultiply(Color(white: 0.78)))
                layer.opacity = 0.5
                layer.draw(symbol, in: rect)
            }
            layer(&context, rect, paper, threshold: front) { layer in
                layer.addFilter(.blur(radius: 1.8))
                layer.draw(symbol, in: rect)
            }
            layer(&context, rect, paper, threshold: front + 0.13) { layer in
                layer.draw(symbol, in: rect)
            }
        }
    }

    private func layer(_ context: inout GraphicsContext, _ rect: CGRect, _ paper: Image, threshold: Double,
                       draw: (inout GraphicsContext) -> Void) {
        var layer = context
        layer.clipToLayer { mask in
            let k = 9.0
            var matrix = ColorMatrix()
            matrix.r1 = 0; matrix.g2 = 0; matrix.b3 = 0; matrix.a4 = 0
            matrix.r5 = 1; matrix.g5 = 1; matrix.b5 = 1
            matrix.a1 = Float(k); matrix.a5 = Float(-k * threshold)
            mask.addFilter(.colorMatrix(matrix))
            mask.drawLayer { field in
                field.fill(Path(rect.insetBy(dx: -12, dy: -12)), with: .linearGradient(Gradient(colors: [.white, .black]),
                    startPoint: CGPoint(x: rect.minX, y: rect.midY), endPoint: CGPoint(x: rect.maxX, y: rect.midY)))
                field.opacity = 0.58
                field.draw(paper, in: rect.insetBy(dx: -12, dy: -12))
            }
        }
        draw(&layer)
    }
}

enum RewardGoalPaper {
    static let texture: CGImage = {
        let width = 384, height = 112
        var pixels = [UInt8](repeating: 0, count: width * height)
        func hash(_ x: Double, _ y: Double) -> Double { RewardGoalMotion.noise(x * 12.9898 + y * 78.233) }
        func smooth(_ x: Double, _ y: Double) -> Double {
            let ix = x.rounded(.down), iy = y.rounded(.down)
            var fx = x - ix, fy = y - iy
            fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
            let top = hash(ix, iy) + (hash(ix + 1, iy) - hash(ix, iy)) * fx
            let bottom = hash(ix, iy + 1) + (hash(ix + 1, iy + 1) - hash(ix, iy + 1)) * fx
            return top + (bottom - top) * fy
        }
        for y in 0..<height {
            for x in 0..<width {
                let px = Double(x), py = Double(y)
                var value = 0.0, amplitude = 0.5, fx = px * 0.03, fy = py * 0.11
                for _ in 0..<4 {
                    value += amplitude * smooth(fx + 3.1, fy + 1.7)
                    fx = fx * 2.03 + 17.1; fy = fy * 2.03 + 9.3; amplitude *= 0.5
                }
                let cloud = smooth(px * 0.018 + 40, py * 0.03 + 11)
                let streak = smooth(px * 0.06 + 70, py * 0.9 + 5)
                let fiber = value * 0.5 + cloud * 0.3 + streak * 0.2
                pixels[y * width + x] = UInt8(max(0, min(255, (fiber - 0.15) / 0.7 * 255)))
            }
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    }()

    static var image: Image { Image(decorative: texture, scale: 1) }

    static func prepare() async {
        await Task.detached(priority: .utility) { _ = texture }.value
    }
}

struct RewardGoalShard {
    var path: Path
    var center: CGPoint
    var crack: Double
    var release: Double
    var spin: Double
    var tilt: Double
    var axis: Double
    var drift: CGFloat

    static func pattern(in size: CGSize) -> [RewardGoalShard] {
        guard size.width > 8, size.height > 8 else { return [] }
        let impact = CGPoint(x: size.width * 0.84, y: size.height * 0.38)
        let reach = hypot(max(impact.x, size.width - impact.x), max(impact.y, size.height - impact.y))
        let target = max(16, min(42, Int(size.width * size.height / 1050)))
        var seeds: [CGPoint] = []
        var n = 0.0
        while seeds.count < target && n < 1600 {
            n += 1
            let point = CGPoint(x: RewardGoalMotion.noise(n * 1.31) * size.width, y: RewardGoalMotion.noise(n * 2.17 + 5) * size.height)
            let near = 1 - hypot(point.x - impact.x, point.y - impact.y) / reach
            guard RewardGoalMotion.noise(n * 3.7 + 9) < 0.22 + 0.78 * near * near else { continue }
            guard seeds.allSatisfy({ hypot($0.x - point.x, $0.y - point.y) > 10 }) else { continue }
            seeds.append(point)
        }
        let frame = [CGPoint.zero, CGPoint(x: size.width, y: 0), CGPoint(x: size.width, y: size.height), CGPoint(x: 0, y: size.height)]
        return seeds.enumerated().compactMap { index, seed in
            var polygon = frame
            for other in seeds where other != seed {
                polygon = clip(polygon, keeping: seed, against: other)
                if polygon.count < 3 { return nil }
            }
            let center = CGPoint(x: polygon.map(\.x).reduce(0, +) / CGFloat(polygon.count),
                                 y: polygon.map(\.y).reduce(0, +) / CGFloat(polygon.count))
            let distance = Double(hypot(center.x - impact.x, center.y - impact.y) / reach)
            let r = Double(index) * 7.13
            var path = Path()
            path.addLines(polygon)
            path.closeSubpath()
            return RewardGoalShard(path: path, center: center, crack: 0.02 + distance * 0.17,
                release: 0.22 + distance * 0.3 + RewardGoalMotion.noise(r) * 0.08,
                spin: (RewardGoalMotion.noise(r + 1) - 0.5) * 7,
                tilt: 3 + RewardGoalMotion.noise(r + 2) * 7,
                axis: RewardGoalMotion.noise(r + 3) * .pi,
                drift: (center.x - impact.x) / size.width * 70 + CGFloat(RewardGoalMotion.noise(r + 4) - 0.5) * 24)
        }
    }

    private static func clip(_ polygon: [CGPoint], keeping seed: CGPoint, against other: CGPoint) -> [CGPoint] {
        let normal = CGPoint(x: other.x - seed.x, y: other.y - seed.y)
        let middle = CGPoint(x: (seed.x + other.x) / 2, y: (seed.y + other.y) / 2)
        func side(_ p: CGPoint) -> CGFloat { (p.x - middle.x) * normal.x + (p.y - middle.y) * normal.y }
        var result: [CGPoint] = []
        for (i, current) in polygon.enumerated() {
            let next = polygon[(i + 1) % polygon.count]
            let a = side(current), b = side(next)
            if a <= 0 { result.append(current) }
            if (a <= 0) != (b <= 0) {
                let t = a / (a - b)
                result.append(CGPoint(x: current.x + (next.x - current.x) * t, y: current.y + (next.y - current.y) * t))
            }
        }
        return result
    }
}

private struct RewardGoalStainedGlass<Content: View>: View {
    let content: Content
    let time: Double

    var body: some View {
        RewardGoalSymbolCanvas(content: content, bleed: 28) { context, symbol, rect in draw(&context, symbol, rect) }
    }

    private func draw(_ context: inout GraphicsContext, _ symbol: GraphicsContext.ResolvedSymbol, _ frame: CGRect) {
        context.translateBy(x: frame.minX, y: frame.minY)
        let size = frame.size
        let rect = CGRect(origin: .zero, size: size)
        let shards = RewardGoalShard.pattern(in: size)
        let light = Color(red: 1, green: 0.88, blue: 0.62)
        let lead = Color(red: 0.06, green: 0.05, blue: 0.08)
        var intact = Path()
        for shard in shards where time < shard.release { intact.addPath(shard.path) }
        if !intact.isEmpty {
            var whole = context
            whole.clip(to: intact)
            whole.draw(symbol, in: rect)
        }
        for shard in shards where time >= shard.release {
            let u = time - shard.release
            let loosen = min(1, u / 0.07)
            let fall = 1.5 * loosen + 0.5 * 1150 * u * u
            let phi = shard.tilt * u
            let squash = max(0.12, abs(cos(phi)))
            var piece = context
            piece.opacity = 1 - RewardGoalMotion.segment(u, 0.2, 0.36)
            piece.translateBy(x: shard.center.x + shard.drift * u, y: shard.center.y + fall)
            piece.rotate(by: .radians(shard.spin * u + shard.axis))
            piece.scaleBy(x: squash, y: 1)
            piece.rotate(by: .radians(-shard.axis))
            piece.translateBy(x: -shard.center.x, y: -shard.center.y)
            piece.clip(to: shard.path)
            piece.draw(symbol, in: rect)
            let shade = sin(phi + shard.axis)
            if shade < 0 { piece.fill(shard.path, with: .color(.black.opacity(-0.42 * shade))) }
            piece.stroke(shard.path, with: .color(lead.opacity(0.85)), lineWidth: 2)
            var glint = piece
            glint.blendMode = .plusLighter
            glint.stroke(shard.path, with: .color(light.opacity(0.45 * max(0, shade) * loosen)), lineWidth: 1.2)
        }
        context.blendMode = .plusLighter
        for shard in shards where time >= shard.crack {
            let grow = RewardGoalMotion.out(RewardGoalMotion.segment(time, shard.crack, shard.crack + 0.09))
            let fade = 1 - RewardGoalMotion.segment(time, shard.release, shard.release + 0.06)
            guard fade > 0 else { continue }
            let start = RewardGoalMotion.noise(shard.crack * 91)
            let crack = shard.path.trimmedPath(from: start, to: min(1, start + 0.55 * grow))
            let near = 1 - min(1, (shard.crack - 0.02) / 0.17)
            context.stroke(crack, with: .color(light.opacity((0.08 + 0.12 * near) * fade)), lineWidth: 2.4)
            context.stroke(crack, with: .color(light.opacity((0.35 + 0.45 * near) * fade)), lineWidth: 0.5)
        }
    }
}
