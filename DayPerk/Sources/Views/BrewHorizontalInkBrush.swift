import SwiftUI

struct BrewHorizontalInkBrush: View {
    var color: Color

    var body: some View {
        Canvas { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let shape = silhouette(size)
            context.fill(shape, with: .linearGradient(Gradient(stops: [
                .init(color: color.opacity(0.96), location: 0),
                .init(color: color, location: 0.16),
                .init(color: color.opacity(0.97), location: 0.78),
                .init(color: color.opacity(0.90), location: 0.90),
                .init(color: color.opacity(0.58), location: 1)
            ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            var dry = context
            dry.blendMode = .destinationOut
            let openings: [[CGPoint]] = [
                [CGPoint(x: 0.20, y: 0.07), CGPoint(x: 0.24, y: 0.17), CGPoint(x: 0.30, y: 0.18),
                 CGPoint(x: 0.34, y: 0.14), CGPoint(x: 0.37, y: 0.17), CGPoint(x: 0.33, y: 0.23),
                 CGPoint(x: 0.28, y: 0.22), CGPoint(x: 0.23, y: 0.27), CGPoint(x: 0.19, y: 0.18)],
                [CGPoint(x: 0.38, y: 0.53), CGPoint(x: 0.42, y: 0.50), CGPoint(x: 0.45, y: 0.51),
                 CGPoint(x: 0.47, y: 0.48), CGPoint(x: 0.49, y: 0.50), CGPoint(x: 0.51, y: 0.47),
                 CGPoint(x: 0.54, y: 0.49), CGPoint(x: 0.58, y: 0.47), CGPoint(x: 0.56, y: 0.52),
                 CGPoint(x: 0.53, y: 0.53), CGPoint(x: 0.50, y: 0.56), CGPoint(x: 0.48, y: 0.53),
                 CGPoint(x: 0.45, y: 0.56), CGPoint(x: 0.43, y: 0.54), CGPoint(x: 0.40, y: 0.57)],
                [CGPoint(x: 0.57, y: 0.92), CGPoint(x: 0.62, y: 0.78), CGPoint(x: 0.66, y: 0.76),
                 CGPoint(x: 0.70, y: 0.70), CGPoint(x: 0.74, y: 0.73), CGPoint(x: 0.71, y: 0.80),
                 CGPoint(x: 0.67, y: 0.82), CGPoint(x: 0.64, y: 0.89)],
                [CGPoint(x: 0.87, y: 0.33), CGPoint(x: 0.93, y: 0.29), CGPoint(x: 0.97, y: 0.32),
                 CGPoint(x: 1.02, y: 0.33), CGPoint(x: 1.02, y: 0.45), CGPoint(x: 0.96, y: 0.40),
                 CGPoint(x: 0.91, y: 0.41)],
                [CGPoint(x: 0.91, y: 0.65), CGPoint(x: 0.96, y: 0.55), CGPoint(x: 1.02, y: 0.56),
                 CGPoint(x: 1.02, y: 0.72), CGPoint(x: 0.97, y: 0.66), CGPoint(x: 0.94, y: 0.69)]
            ]
            for (index, points) in openings.enumerated() {
                dry.fill(curve(points, size: size), with: .color(.white.opacity(index == 1 ? 0.78 : 0.94)))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func silhouette(_ size: CGSize) -> Path {
        let points = [CGPoint(x: 0.014, y: 0.70), CGPoint(x: 0.004, y: 0.62),
            CGPoint(x: 0.001, y: 0.45), CGPoint(x: 0.009, y: 0.34), CGPoint(x: 0.005, y: 0.28),
            CGPoint(x: 0.018, y: 0.24), CGPoint(x: 0.026, y: 0.16), CGPoint(x: 0.045, y: 0.19), CGPoint(x: 0.073, y: 0.13),
            CGPoint(x: 0.14, y: 0.09), CGPoint(x: 0.24, y: 0.11), CGPoint(x: 0.35, y: 0.08),
            CGPoint(x: 0.46, y: 0.10), CGPoint(x: 0.56, y: 0.13), CGPoint(x: 0.67, y: 0.09),
            CGPoint(x: 0.77, y: 0.12), CGPoint(x: 0.86, y: 0.13), CGPoint(x: 0.91, y: 0.22),
            CGPoint(x: 0.95, y: 0.27), CGPoint(x: 0.985, y: 0.34), CGPoint(x: 0.972, y: 0.42),
            CGPoint(x: 1.0, y: 0.48), CGPoint(x: 0.982, y: 0.60), CGPoint(x: 0.973, y: 0.72),
            CGPoint(x: 0.947, y: 0.83), CGPoint(x: 0.915, y: 0.86),
            CGPoint(x: 0.86, y: 0.89), CGPoint(x: 0.76, y: 0.87), CGPoint(x: 0.66, y: 0.91),
            CGPoint(x: 0.55, y: 0.88), CGPoint(x: 0.44, y: 0.91), CGPoint(x: 0.33, y: 0.88),
            CGPoint(x: 0.22, y: 0.92), CGPoint(x: 0.13, y: 0.87), CGPoint(x: 0.066, y: 0.86),
            CGPoint(x: 0.026, y: 0.79)]
        return curve(points, size: size)
    }

    private func curve(_ normalized: [CGPoint], size: CGSize) -> Path {
        let points = normalized.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        var path = Path()
        guard let first = points.first, points.count > 2 else { return path }
        path.move(to: first)
        for index in points.indices {
            let previous = points[(index + points.count - 1) % points.count]
            let current = points[index], next = points[(index + 1) % points.count]
            let following = points[(index + 2) % points.count]
            path.addCurve(to: next,
                control1: CGPoint(x: current.x + (next.x - previous.x) / 6, y: current.y + (next.y - previous.y) / 6),
                control2: CGPoint(x: next.x - (following.x - current.x) / 6, y: next.y - (following.y - current.y) / 6))
        }
        path.closeSubpath()
        return path
    }
}
