import SwiftUI

struct PaydayCelebrationScene: View {
    let language: String
    let accent: NSColor
    let elapsed: TimeInterval
    var reduceMotion = false
    var renderer = PaydayAnimationRenderer.bean

    static func title(for language: String) -> String {
        switch language {
        case "zh-Hans": "发工资啦！"
        case "zh-Hant": "發薪水啦！"
        case "fr": "Jour de paie !"
        case "de": "Zahltag!"
        case "ja": "給料日！"
        case "ko": "월급날!"
        default: "Payday!"
        }
    }

    @ViewBuilder var body: some View {
        switch renderer {
        case .bean: beanScene
        }
    }

    private var beanScene: some View {
        Canvas { context, size in
            guard elapsed.isFinite, elapsed >= 0, elapsed < PaydayCelebrationState.duration,
                  size.width > 0, size.height > 0, let artwork = PaydayArtwork.shared else { return }
            let scale = min(size.width / 576, size.height / 799)
            var stage = context
            stage.translateBy(x: (size.width - 576 * scale) / 2, y: (size.height - 799 * scale) / 2)
            stage.scaleBy(x: scale, y: scale)
            stage.clip(to: Path(CGRect(x: 0, y: 0, width: 576, height: 799)))
            artwork.draw(in: stage, language: language, accent: Color(nsColor: accent),
                         elapsed: reduceMotion ? 2.5 : elapsed)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension PaydayAnimationRenderer {
    var isAvailable: Bool {
        switch self {
        case .bean: PaydayArtwork.shared != nil
        }
    }
}

final class PaydayArtwork {
    static var resourceURL: URL? { Bundle.main.url(forResource: "PaydayArtwork", withExtension: "json") }
    static let shared: PaydayArtwork? = {
        guard let url = resourceURL, let data = try? Data(contentsOf: url),
              let source = try? JSONDecoder().decode(Source.self, from: data) else { return nil }
        return PaydayArtwork(source: source)
    }()

    private struct Source: Decodable {
        let glyphs: [String: Lettering]
        let character: Node
        let tracks: [Track]
        let balloons: [Balloon]
    }

    private struct Lettering: Decodable {
        let ascent: Double
        let descent: Double
        let glyphs: [String: Glyph]
    }

    private struct Glyph: Decodable {
        let advance: Double
        let path: [[Double]]
    }

    private struct Node: Decodable {
        let kind: String
        let id: String?
        let fill: String?
        let stroke: String?
        let strokeWidth: Double?
        let strokeOpacity: Double?
        let lineCap: String?
        let clip: String?
        let opacity: Double?
        let path: [[Double]]?
        let box: [Double]?
        let children: [Node]?
    }

    private struct Track: Decodable {
        let target: String
        let start: Double
        let duration: Double
        let from: [String: [Double]]?
        let to: [String: [Double]]
        let ease: String
        let repeatCount: Int
        let yoyo: Bool
        let stagger: Double
    }

    private struct Balloon: Decodable {
        let x: Double
        let width: Double
    }

    private struct Paint {
        var fill = "#000000"
        var stroke: String?
        var width = 1.0
        var strokeOpacity = 1.0
        var cap = CGLineCap.butt
    }

    private let source: Source
    private let tracks: [String: [Track]]
    private let glyphPaths: [String: [String: Path]]
    private let nodePaths: [String: Path]

    private init(source: Source) {
        self.source = source
        var grouped: [String: [Track]] = [:]
        for track in source.tracks {
            for target in track.target.split(separator: ",") {
                grouped[String(target), default: []].append(track)
            }
        }
        tracks = grouped.mapValues { $0.sorted { $0.start < $1.start } }
        var preparedGlyphs: [String: [String: Path]] = [:]
        for (locale, font) in source.glyphs {
            preparedGlyphs[locale] = font.glyphs.mapValues { glyph in
                let path = Self.path(glyph.path)
                guard locale == "zh-Hant" else { return path }
                let stroke = path.cgPath.copy(strokingWithWidth: 2, lineCap: .round, lineJoin: .round, miterLimit: 10)
                return Path(path.cgPath.subtracting(stroke))
            }
        }
        glyphPaths = preparedGlyphs
        var paths: [String: Path] = [:]
        func prepare(_ node: Node, key: String) {
            if let commands = node.path { paths[key] = Self.path(commands) }
            for (index, child) in (node.children ?? []).enumerated() { prepare(child, key: key + "." + String(index)) }
        }
        prepare(source.character, key: "character")
        nodePaths = paths
    }

    func draw(in context: GraphicsContext, language: String, accent: Color, elapsed: Double) {
        drawBalloons(in: context, elapsed: elapsed)
        var particles = context
        particles.scaleBy(x: 576 / 430, y: 576 / 430)
        ClockOutConfetti.draw(in: particles, size: CGSize(width: 430, height: 799 * 430 / 576),
                             elapsed: elapsed - 1.05, duration: 10, fadeOut: false)
        drawNotes(in: context, elapsed: elapsed)
        var character = context
        character.translateBy(x: 51, y: 296)
        apply(target: ".character", in: &character, elapsed: elapsed, pivot: CGPoint(x: 260, y: 230), baseOpacity: 0)
        draw(node: source.character, key: "character", in: character, paint: Paint(), accent: accent, elapsed: elapsed)
        drawTitle(in: context, language: language, elapsed: elapsed)
        drawTwinkles(in: context, elapsed: elapsed)
    }

    private func scalar(_ target: String, _ property: String, _ base: Double, elapsed: Double, fraction: Double = 0) -> Double {
        values(target, property, [base], elapsed: elapsed, fraction: fraction).first ?? base
    }

    private func values(_ target: String, _ property: String, _ base: [Double], elapsed: Double,
                        fraction: Double = 0) -> [Double] {
        let applicable = (tracks[target] ?? []).filter { $0.to[property] != nil }
        func sample(_ count: Int, at time: Double) -> [Double] {
            guard count > 0 else { return base }
            let track = applicable[count - 1]
            let start = track.start + track.stagger * fraction
            guard time >= start else { return sample(count - 1, at: time) }
            let from = track.from?[property] ?? sample(count - 1, at: start)
            guard let to = track.to[property], from.count == to.count else { return from }
            let total = track.duration * Double(track.repeatCount + 1)
            let age = time - start
            let phase: Double
            if track.duration <= 0 || age >= total {
                phase = track.yoyo && !track.repeatCount.isMultiple(of: 2) ? 0 : 1
            } else {
                let cycle = Int(age / track.duration)
                let position = (age / track.duration) - Double(cycle)
                phase = track.yoyo && !cycle.isMultiple(of: 2) ? 1 - position : position
            }
            let progress = Self.ease(phase, named: track.ease)
            return zip(from, to).map { $0 + ($1 - $0) * progress }
        }
        return sample(applicable.count, at: elapsed)
    }

    private func apply(target: String, in context: inout GraphicsContext, elapsed: Double, pivot: CGPoint,
                       baseOpacity: Double = 1, fraction: Double = 0) {
        context.opacity *= min(1, max(0, scalar(target, "opacity", baseOpacity, elapsed: elapsed, fraction: fraction)))
        let x = scalar(target, "x", 0, elapsed: elapsed, fraction: fraction)
        let y = scalar(target, "y", 0, elapsed: elapsed, fraction: fraction)
        let sx = scalar(target, "scaleX", 1, elapsed: elapsed, fraction: fraction)
        let sy = scalar(target, "scaleY", 1, elapsed: elapsed, fraction: fraction)
        let angle = scalar(target, "rotation", 0, elapsed: elapsed, fraction: fraction)
        context.translateBy(x: x + pivot.x, y: y + pivot.y)
        context.rotate(by: .degrees(angle))
        context.scaleBy(x: sx, y: sy)
        context.translateBy(x: -pivot.x, y: -pivot.y)
    }

    private func draw(node: Node, key: String, in context: GraphicsContext, paint: Paint, accent: Color, elapsed: Double) {
        var drawing = context
        var paint = paint
        if let fill = node.fill { paint.fill = fill }
        if let stroke = node.stroke { paint.stroke = stroke }
        if let width = node.strokeWidth { paint.width = width }
        if let opacity = node.strokeOpacity { paint.strokeOpacity = opacity }
        if node.lineCap == "round" { paint.cap = .round }
        if let id = node.id {
            let pivots: [String: CGPoint] = ["head": CGPoint(x: 225, y: 275), "hat": CGPoint(x: 215, y: 184),
                "bean-rig": CGPoint(x: 225, y: 369), "horn-and-ball": CGPoint(x: 282, y: 281),
                "cheek": CGPoint(x: 276, y: 279), "hop-shadow": CGPoint(x: 225, y: 379),
                "eye-left": CGPoint(x: 202, y: 255), "eye-right": CGPoint(x: 253, y: 255)]
            apply(target: "#" + id, in: &drawing, elapsed: elapsed, pivot: pivots[id] ?? .zero, baseOpacity: node.opacity ?? 1)
        } else { drawing.opacity *= node.opacity ?? 1 }
        if let clip = node.clip {
            drawing.clip(to: Path(ellipseIn: CGRect(x: clip.contains("left") ? 191 : 242, y: 241, width: 22, height: 28)))
        }
        var path = nodePaths[key]
        if let box = node.box, box.count == 4 {
            path = Path(ellipseIn: CGRect(x: box[0], y: box[1], width: box[2], height: box[3]))
        }
        if node.id == "mouth", let commands = node.path {
            let value = values("#mouth", "path", commands.flatMap { $0 }, elapsed: elapsed)
            path = Self.path(flattened: value)
        }
        if let path {
            if node.id == "hat-band" {
                drawing.fill(path, with: .color(accent))
            } else if paint.fill.contains("bean-yellow") || paint.fill.contains("hand-yellow") {
                let box = path.boundingRect
                let colors = paint.fill.contains("hand") ? [Self.color("#ffe365"), Self.color("#ffd43f")]
                    : [Self.color("#ffdf47"), Self.color("#ffda34"), Self.color("#f9c83a")]
                drawing.fill(path, with: .radialGradient(Gradient(colors: colors),
                    center: CGPoint(x: box.minX + box.width * 0.32, y: box.minY + box.height * 0.2),
                    startRadius: 0, endRadius: max(box.width, box.height) * 0.95))
            } else if paint.fill != "none" {
                drawing.fill(path, with: .color(Self.color(paint.fill)))
            }
            if let stroke = paint.stroke, stroke != "none" {
                drawing.stroke(path, with: .color(Self.color(stroke).opacity(paint.strokeOpacity)),
                    style: StrokeStyle(lineWidth: paint.width, lineCap: paint.cap, lineJoin: .round))
            }
        }
        for (index, child) in (node.children ?? []).enumerated() {
            draw(node: child, key: key + "." + String(index), in: drawing, paint: paint, accent: accent, elapsed: elapsed)
        }
    }

    private func drawTitle(in context: GraphicsContext, language: String, elapsed: Double) {
        let locale = source.glyphs[language] != nil ? language : "en"
        guard let font = source.glyphs[locale], let paths = glyphPaths[locale] else { return }
        let rows = locale == "fr" ? ["Jour", "de paie !"] : [PaydayCelebrationScene.title(for: locale)]
        let margin = locale == "zh-Hant" ? 10.0 : locale.hasPrefix("zh") ? 4.0 : 2.0
        var fontSize = locale.hasPrefix("zh") ? 138.0 : 110.0
        func width(_ row: String) -> Double { row.reduce(0) { $0 + (font.glyphs[String($1)]?.advance ?? 0) * fontSize / 100 + margin } }
        while fontSize > 56 && rows.contains(where: { width($0) > 528 }) { fontSize -= 1 }
        let height = fontSize * 1.12
        let top = 68 + (290 - height * Double(rows.count)) / 2
        let count = rows.reduce(0) { $0 + $1.count }
        let baseline = (112 - font.ascent - font.descent) / 2 + font.ascent
        var index = 0
        for (line, row) in rows.enumerated() {
            var left = (576 - width(row)) / 2
            for character in row {
                defer { index += 1 }
                guard let glyph = font.glyphs[String(character)], let path = paths[String(character)] else { continue }
                let advance = glyph.advance * fontSize / 100
                let fraction = count > 1 ? Double(index) / Double(count - 1) : 0
                var letter = context
                letter.translateBy(x: left + margin / 2, y: top + height * Double(line))
                apply(target: ".letter", in: &letter, elapsed: elapsed,
                      pivot: CGPoint(x: advance / 2, y: height * 0.8), baseOpacity: 0, fraction: fraction)
                letter.addFilter(.shadow(color: Self.color("#d5ac65"), radius: 0, x: 0, y: 2))
                letter.addFilter(.shadow(color: Self.color("#001d29").opacity(0.4), radius: 3, x: 0, y: 3))
                letter.translateBy(x: 0, y: baseline * fontSize / 100)
                letter.scaleBy(x: fontSize / 100, y: -fontSize / 100)
                let edge = locale == "zh-Hant" ? 0.0 : locale.hasPrefix("zh") ? 3 : locale == "ja" ? 2.6 : 1.4
                if edge > 0 { letter.stroke(path, with: .color(Self.color("#ffe7ac")), lineWidth: edge * 100 / fontSize) }
                let fillPath = path
                letter.fill(fillPath, with: .linearGradient(Gradient(colors: [Self.color("#fff9df"), Self.color("#fff0c3"), Self.color("#ffe7b0"), Self.color("#ffdda0")]),
                    startPoint: CGPoint(x: 0, y: -font.descent), endPoint: CGPoint(x: 0, y: font.ascent)))
                if elapsed >= 1.55, elapsed < 6.75 {
                    var shine = letter
                    shine.clip(to: fillPath)
                    let firstStart = 1.55 + fraction * 0.3
                    let secondStart = 4.85 + fraction * 0.3
                    let position = elapsed < secondStart
                        ? -glyph.advance + 2 * glyph.advance * Self.ease((elapsed - firstStart) / 1.4, named: "sine.inOut")
                        : glyph.advance - 2 * glyph.advance * Self.ease((elapsed - secondStart) / 1.6, named: "sine.inOut")
                    shine.fill(Path(CGRect(x: position, y: -font.descent, width: glyph.advance, height: font.ascent + font.descent)),
                        with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.44), .white.opacity(0)]),
                            startPoint: CGPoint(x: position, y: 0), endPoint: CGPoint(x: position + glyph.advance, y: 0)))
                }
                left += advance + margin
            }
        }
    }

    private func drawBalloons(in context: GraphicsContext, elapsed: Double) {
        let colors = ["#f6ce69", "#70d7c7", "#f09da9", "#b8a3e9"]
        for (index, balloon) in source.balloons.enumerated() {
            let start = 1.35 + Double(index % 10) * 0.15 + Double(index / 10) * 0.7
            let duration = 3.8 + Double(index % 5) * 0.14
            let age = elapsed - start
            guard age >= 0, age < duration else { continue }
            let progress = age / duration
            let sign = index.isMultiple(of: 2) ? -1.0 : 1.0
            var drawing = context
            drawing.opacity = 0.9 * min(1, max(0, (duration - age) / 0.3))
            drawing.translateBy(x: balloon.x - sign * (12 + Double(index % 4) * 7) * progress, y: 830 - 1060 * progress)
            drawing.scaleBy(x: balloon.width / 100, y: balloon.width / 100)
            drawing.translateBy(x: 50, y: 52.5)
            drawing.rotate(by: .degrees(sign * 7 * (1 - progress * 2)))
            drawing.translateBy(x: -50, y: -52.5)
            var string = Path()
            string.move(to: CGPoint(x: 50, y: 114))
            string.addCurve(to: CGPoint(x: 46, y: 205), control1: CGPoint(x: 29, y: 140), control2: CGPoint(x: 70, y: 153))
            drawing.stroke(string, with: .color(Self.color("#d4e7e1").opacity(0.5)), lineWidth: 1.5)
            var knot = Path()
            knot.move(to: CGPoint(x: 46, y: 110)); knot.addLine(to: CGPoint(x: 54, y: 110)); knot.addLine(to: CGPoint(x: 58, y: 117))
            knot.addQuadCurve(to: CGPoint(x: 42, y: 117), control: CGPoint(x: 50, y: 113)); knot.closeSubpath()
            let color = Self.color(colors[index % colors.count])
            drawing.fill(knot, with: .color(color))
            drawing.fill(Path(ellipseIn: CGRect(x: 7, y: 4, width: 86, height: 106)), with: .color(color))
            var highlight = Path()
            highlight.move(to: CGPoint(x: 29, y: 20))
            highlight.addCurve(to: CGPoint(x: 18, y: 55), control1: CGPoint(x: 18, y: 29), control2: CGPoint(x: 16, y: 45))
            drawing.stroke(highlight, with: .color(.white.opacity(0.38)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
        }
    }

    private func drawNotes(in context: GraphicsContext, elapsed: Double) {
        for index in 0 ..< 2 {
            for start in [2.05, 4.4] {
                let age = elapsed - start - Double(index) * 0.14
                guard age >= 0, age < 0.6 else { continue }
                let incoming = Self.ease(age / 0.25, named: "standard")
                let outgoing = Self.ease((age - 0.3) / 0.3, named: "standard")
                var note = context
                note.opacity = 0.85 * incoming * (1 - outgoing)
                note.translateBy(x: 425 + (12 + Double(index) * 14) * incoming,
                                 y: 505 - (28 + Double(index) * 14) * incoming - 18 * outgoing)
                note.scaleBy(x: 0.6 + 0.4 * incoming, y: 0.6 + 0.4 * incoming)
                note.draw(Text(index == 0 ? "♪" : "♫").font(.system(size: 28)).foregroundStyle(Self.color("#ffe4a1")),
                          at: .zero, anchor: .topLeading)
            }
        }
    }

    private func drawTwinkles(in context: GraphicsContext, elapsed: Double) {
        let points = [CGPoint(x: 72, y: 147), CGPoint(x: 482, y: 187), CGPoint(x: 448, y: 124), CGPoint(x: 110, y: 206)]
        let path = Self.path([[0, 16, 1], [2, 17, 14, 31, 16], [2, 17, 18, 16, 31], [2, 14, 18, 1, 16], [2, 14, 14, 16, 1]])
        for (index, point) in points.enumerated() {
            for pass in 0 ..< 2 {
                let start = pass == 0 ? 1.5 + Double(index) * 0.17 : 5.5 + Double(index) * 0.12
                let age = elapsed - start
                let entrance = pass == 0 ? 0.28 : 0.25
                let exitStart = pass == 0 ? 0.3 : 0.35
                let exitDuration = pass == 0 ? 0.45 : 0.35
                guard age >= 0, age < exitStart + exitDuration else { continue }
                let incoming = Self.ease(age / entrance, named: "standard")
                let outgoing = Self.ease((age - exitStart) / exitDuration, named: "standard")
                let peak = pass == 0 ? 1.0 : 0.85
                let scale = ((pass == 0 ? 0.2 : 0.25) + (peak - (pass == 0 ? 0.2 : 0.25)) * incoming) * (1 - outgoing * 0.4)
                var drawing = context
                drawing.opacity = (pass == 0 ? 0.9 : 0.8) * incoming * (1 - outgoing)
                drawing.translateBy(x: point.x + 11.5, y: point.y + 11.5)
                drawing.rotate(by: .degrees(-20 + 35 * incoming))
                drawing.scaleBy(x: scale * 23 / 32, y: scale * 23 / 32)
                drawing.translateBy(x: -16, y: -16)
                drawing.fill(path, with: .color(Self.color("#fff1ba")))
            }
        }
    }

    private static func path(_ commands: [[Double]]) -> Path {
        path(flattened: commands.flatMap { $0 })
    }

    private static func path(flattened commands: [Double]) -> Path {
        var path = Path()
        var index = 0
        while index < commands.count {
            let command = Int(commands[index]); index += 1
            let count = command == 2 ? 4 : command == 3 ? 0 : 2
            guard index + count <= commands.count else { return Path() }
            switch command {
            case 0: path.move(to: CGPoint(x: commands[index], y: commands[index + 1]))
            case 1: path.addLine(to: CGPoint(x: commands[index], y: commands[index + 1]))
            case 2: path.addQuadCurve(to: CGPoint(x: commands[index + 2], y: commands[index + 3]),
                                      control: CGPoint(x: commands[index], y: commands[index + 1]))
            case 3: path.closeSubpath()
            default: return Path()
            }
            index += count
        }
        return path
    }

    private static func ease(_ phase: Double, named name: String) -> Double {
        let t = min(1, max(0, phase))
        if t == 0 || t == 1 { return t }
        if name == "none" { return t }
        if name == "sine.out" { return sin(t * .pi / 2) }
        if name == "sine.inOut" { return (1 - cos(t * .pi)) / 2 }
        if name.hasPrefix("back.out") { return 1 - exp(-7 * t) * (cos(10 * t) + 0.2 * sin(10 * t)) }
        if name == "power2.in" { return t * t * t }
        if name == "power2.inOut" { return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
        if name == "power2.out" { return 1 - pow(1 - t, 3) }
        return 1 - (1 - t) * (1 - t)
    }

    private static func color(_ hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard let value = UInt32(digits, radix: 16), digits.count == 6 else { return .black }
        return Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255,
                     blue: Double(value & 255) / 255)
    }
}
