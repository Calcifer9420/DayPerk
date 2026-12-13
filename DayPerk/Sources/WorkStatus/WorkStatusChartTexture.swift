import SwiftUI

struct WorkStatusChartTexture: View {
    var treatment: WorkStatusChartTreatment
    var stroke: WorkStatusInkStroke
    var color: Color
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            let length = stroke.length(in: size), thickness = stroke.thickness(in: size)
            guard length > 2, thickness > 2 else { return }
            if reduceTransparency {
                reducedTexture(context, size: size, length: length)
                return
            }
            switch treatment {
            case .impasto: impasto(context, size: size, length: length, thickness: thickness)
            case .stainedGlass: stainedGlass(context, size: size, length: length)
            case .woodblock: woodblock(context, size: size, length: length)
            case .cel: cel(context, size: size, length: length, thickness: thickness)
            case .deco: deco(context, size: size, length: length)
            case .geometric: geometric(context, size: size, length: length)
            case .porcelain: porcelain(context, size: size, length: length)
            case .leather: leather(context, size: size, length: length)
            case .collage: collage(context, size: size, length: length)
            case .ornamental: ornamental(context, size: size, length: length)
            case .plain, .ink, .neon: break
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func impasto(_ context: GraphicsContext, size: CGSize, length: CGFloat, thickness: CGFloat) {
        let count = min(64, max(3, Int(length / 8)))
        for index in 0 ..< count {
            let seed = Double(index + 1)
            let start = Double(index) / Double(count)
            let end = min(1, start + (0.65 + noise(seed * 2.3) * 0.8) / Double(count))
            for row in 0 ..< 3 {
                let across = -0.66 + Double(row) * 0.55 + noise(seed + Double(row) * 5) * 0.16
                let ridge = band(from: start, to: end, across: across, width: 0.20 + noise(seed * 3.9) * 0.15, size: size)
                context.fill(ridge, with: .color(.black.opacity(0.15)))
                let highlight = path(from: start, to: end, across: across - 0.07, wave: 0.035, seed: seed, size: size)
                context.stroke(highlight, with: .color(.white.opacity(0.36)), style: StrokeStyle(lineWidth: max(0.6, thickness * 0.045), lineCap: .round))
            }
        }
    }

    private func stainedGlass(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        let count = min(15, max(1, Int(length / 24)))
        for index in 0 ..< count {
            let a = Double(index) / Double(count), b = Double(index + 1) / Double(count)
            let middle = a + (b - a) * (index.isMultiple(of: 2) ? 0.32 : 0.68)
            let upper = polygon([(a, -1), (b, -1), (middle, 0.1), (a, 0.42)], size: size)
            context.fill(upper, with: .color(.white.opacity(index.isMultiple(of: 2) ? 0.23 : 0.11)))
            let lower = polygon([(a, 0.42), (middle, 0.1), (b, 0.55), (b, 1), (a, 1)], size: size)
            context.fill(lower, with: .color(.black.opacity(0.13)))
            let lead = polyline([(a, -1), (middle, 0.1), (b, 0.55), (b, 1)], size: size)
            context.stroke(lead, with: .color(.black.opacity(0.58)), lineWidth: 1.05)
            context.stroke(polyline([(a, -1), (a, 1)], size: size), with: .color(.black.opacity(0.50)), lineWidth: 0.85)
        }
    }

    private func woodblock(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        if case .horizontal = stroke {
            let count = min(60, max(1, Int(length / 10)))
            for index in 0 ..< count {
                let seed = Double(index + 1)
                let start = noise(seed * 3.7)
                let across = -0.72 + noise(seed * 8.1) * 1.44
                let fiber = path(from: start, to: min(1, start + (1 + noise(seed * 5.9) * 2) / Double(length)), across: across, size: size)
                context.stroke(fiber, with: .color(index.isMultiple(of: 3) ? .white.opacity(0.16) : .black.opacity(0.10)), lineWidth: 0.35)
            }
            return
        }
        for row in 0 ..< 5 {
            let across = -0.76 + Double(row) * 0.37
            let grain = path(from: 0, to: 1, across: across, wave: row.isMultiple(of: 2) ? 0.055 : 0.025, seed: Double(row * 7), size: size)
            context.stroke(grain, with: .color(row.isMultiple(of: 2) ? .black.opacity(0.26) : .white.opacity(0.30)), lineWidth: row.isMultiple(of: 2) ? 0.65 : 0.45)
        }
        let count = min(24, max(1, Int(length / 20)))
        for index in 0 ..< count {
            let t = (Double(index) + 0.45) / Double(count)
            context.stroke(path(from: t, to: min(1, t + 0.09), across: -0.12 + noise(Double(index * 11)) * 0.35,
                wave: 0.12, seed: Double(index), size: size), with: .color(.black.opacity(0.23)), lineWidth: 0.5)
        }
    }

    private func cel(_ context: GraphicsContext, size: CGSize, length: CGFloat, thickness: CGFloat) {
        context.stroke(path(from: 0.035, to: 0.94, across: -0.62, wave: 0.018, seed: 2, size: size),
            with: .color(.white.opacity(0.74)), style: StrokeStyle(lineWidth: max(0.8, thickness * 0.055), lineCap: .round))
        let count = min(16, max(1, Int(length / 25)))
        for index in 0 ..< count {
            let t = (Double(index) + 0.55) / Double(count)
            for row in 0 ..< 2 {
                let p = point(t, 0.35 + Double(row) * 0.3, size: size)
                context.fill(Path(ellipseIn: CGRect(x: p.x - 0.5, y: p.y - 0.5, width: 1, height: 1)), with: .color(.black.opacity(0.24)))
            }
        }
    }

    private func deco(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        for across in [-0.76, -0.56, 0.56, 0.76] {
            context.stroke(path(from: 0, to: 1, across: across, size: size), with: .color(.white.opacity(0.58)), lineWidth: 0.55)
        }
        let count = min(14, max(1, Int(length / 29)))
        for index in 0 ..< count {
            let t = (Double(index) + 0.5) / Double(count), half = min(0.025, 5 / Double(length))
            context.stroke(polyline([(t - half, 0.16), (t, -0.32), (t + half, 0.16)], size: size), with: .color(.white.opacity(0.68)), lineWidth: 0.7)
            context.stroke(polyline([(t - half, 0.37), (t, -0.11), (t + half, 0.37)], size: size), with: .color(.black.opacity(0.24)), lineWidth: 0.6)
        }
    }

    private func geometric(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        let count = min(9, max(1, Int(length / 38)))
        let half = min(0.022, 5 / Double(length))
        for index in 0 ..< count {
            let t = (Double(index) + 0.5) / Double(count)
            context.fill(polygon([(t - half, -1), (t + half, -1), (t + half, -0.40), (t - half, -0.40)], size: size),
                with: .color(.black.opacity(0.34)))
            context.fill(polygon([(t - half, 0.45), (t + half, 0.45), (t, 0.92)], size: size), with: .color(.white.opacity(0.72)))
        }
    }

    private func porcelain(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        context.stroke(path(from: 0.015, to: 0.985, across: -0.58, wave: 0.012, seed: 5, size: size),
            with: .color(.white.opacity(0.83)), lineWidth: 1.25)
        context.stroke(path(from: 0, to: 1, across: 0.78, size: size), with: .color(.black.opacity(0.14)), lineWidth: 0.6)
        let count = min(12, max(1, Int(length / 33)))
        for index in 0 ..< count {
            let a = Double(index) / Double(count), b = Double(index + 1) / Double(count)
            let mid = a + (b - a) * 0.48
            let cracks = polyline([(a, -0.85), (mid, -0.12), (b, 0.45), (b - (b - a) * 0.2, 0.92)], size: size)
            context.stroke(cracks, with: .color(.black.opacity(0.17)), lineWidth: 0.38)
            context.stroke(polyline([(mid, -0.12), (mid + (b - a) * 0.16, 0.70), (b, 0.45)], size: size),
                with: .color(.white.opacity(0.32)), lineWidth: 0.4)
        }
    }

    private func leather(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        for across in [-0.68, 0.68] {
            let seam = path(from: 0.01, to: 0.99, across: across, size: size)
            context.stroke(seam, with: .color(.black.opacity(0.36)), style: StrokeStyle(lineWidth: 1.4, dash: [2.3, 2.1]))
            context.stroke(seam, with: .color(.white.opacity(0.59)), style: StrokeStyle(lineWidth: 0.65, dash: [2.3, 2.1]))
        }
        let count = min(100, max(5, Int(length / 3)))
        for index in 0 ..< count {
            let t = noise(Double(index + 1) * 3.7), across = -0.45 + noise(Double(index + 1) * 7.1) * 0.90
            context.stroke(path(from: t, to: min(1, t + 1.7 / Double(length)), across: across, size: size), with: .color(.black.opacity(0.18)), lineWidth: 0.65)
        }
    }

    private func collage(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        let count = min(11, max(1, Int(length / 28)))
        for index in 0 ..< count {
            let a = Double(index) / Double(count), b = Double(index + 1) / Double(count)
            let inset = (b - a) * 0.25
            context.fill(polygon([(a, -1), (b, -1), (b - inset, 0.46), (a + inset, 0.80)], size: size),
                with: .color(index.isMultiple(of: 2) ? .white.opacity(0.25) : .black.opacity(0.17)))
            context.fill(polygon([(a + inset, 0.80), (b - inset, 0.46), (b, 1), (a, 1)], size: size),
                with: .color(.black.opacity(0.13)))
            context.stroke(polyline([(a + inset, 0.80), (b - inset, 0.46), (b, -1)], size: size), with: .color(.white.opacity(0.45)), lineWidth: 0.65)
        }
    }

    private func ornamental(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        for across in [-0.78, 0.78] {
            context.stroke(path(from: 0, to: 1, across: across, size: size), with: .color(.white.opacity(0.55)), lineWidth: 0.6)
        }
        let count = min(22, max(1, Int(length / 22)))
        let half = min(0.035, 6 / Double(length))
        for index in 0 ..< count {
            let t = (Double(index) + 0.5) / Double(count)
            let outer = polygon([(t - half, 0), (t, -0.55), (t + half, 0), (t, 0.55)], size: size)
            context.stroke(outer, with: .color(.white.opacity(0.72)), lineWidth: 0.75)
            let inner = polygon([(t - half * 0.5, 0), (t, -0.27), (t + half * 0.5, 0), (t, 0.27)], size: size)
            context.stroke(inner, with: .color(.black.opacity(0.29)), lineWidth: 0.6)
        }
    }

    private func reducedTexture(_ context: GraphicsContext, size: CGSize, length: CGFloat) {
        guard treatment != .plain && treatment != .ink && treatment != .neon else { return }
        let contrast: Color = colorScheme == .dark ? .white : .black
        let count = min(8, max(1, Int(length / 42)))
        for index in 0 ..< count {
            let t = (Double(index) + 0.5) / Double(count)
            context.stroke(polyline([(t, -0.86), (t, -0.59)], size: size), with: .color(contrast), lineWidth: 0.6)
        }
    }

    private func point(_ along: Double, _ across: Double, size: CGSize) -> CGPoint {
        stroke.point(along: min(1, max(0, along)), across: min(0.98, max(-0.98, across)), in: size)
    }

    private func path(from start: Double, to end: Double, across: Double, wave: Double = 0, seed: Double = 0, size: CGSize) -> Path {
        let steps = min(72, max(2, Int(abs(end - start) * Double(stroke.length(in: size)) / 3)))
        var result = Path()
        for step in 0 ... steps {
            let t = start + (end - start) * Double(step) / Double(steps)
            let p = point(t, across + sin(t * 28 + seed) * wave, size: size)
            if step == 0 { result.move(to: p) } else { result.addLine(to: p) }
        }
        return result
    }

    private func polyline(_ vertices: [(Double, Double)], size: CGSize) -> Path {
        var result = Path()
        guard let first = vertices.first else { return result }
        result.move(to: point(first.0, first.1, size: size))
        for pair in zip(vertices, vertices.dropFirst()) {
            let distance = abs(pair.1.0 - pair.0.0) * Double(stroke.length(in: size))
            let steps = min(32, max(1, Int(distance / 4)))
            for step in 1 ... steps {
                let mix = Double(step) / Double(steps)
                result.addLine(to: point(pair.0.0 + (pair.1.0 - pair.0.0) * mix,
                    pair.0.1 + (pair.1.1 - pair.0.1) * mix, size: size))
            }
        }
        return result
    }

    private func polygon(_ vertices: [(Double, Double)], size: CGSize) -> Path {
        var result = polyline(vertices + (vertices.first.map { [$0] } ?? []), size: size)
        result.closeSubpath()
        return result
    }

    private func band(from start: Double, to end: Double, across: Double, width: Double, size: CGSize) -> Path {
        polygon([(start, across), (start + (end - start) * 0.15, across - width / 2),
                 (end, across - width * 0.20), (end, across + width * 0.25),
                 (start + (end - start) * 0.22, across + width / 2)], size: size)
    }

    private func noise(_ seed: Double) -> Double {
        let value = sin(seed * 12.9898 + 78.233) * 43758.5453
        return value - floor(value)
    }
}
