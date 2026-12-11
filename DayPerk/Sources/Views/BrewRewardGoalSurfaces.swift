import SwiftUI

struct BrewRewardGoalSurfaceTheme: ViewModifier {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride

    func body(content: Content) -> some View {
        let style = styleOverride ?? appearance.style
        let palette = paletteOverride ?? appearance.palette
        content.environment(\.rewardGoalSurfaceRenderer, RewardGoalSurfaceRenderer { role in
            AnyView(BrewRewardGoalSurface(style: style, palette: palette, role: role))
        }).environment(\.rewardGoalControlsRenderer, RewardGoalControlsRenderer { view in
            AnyView(view.buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())
                .toggleStyle(BrewToggleStyle(checkbox: true))
                .preferredColorScheme(palette.scheme).tint(palette.color).foregroundStyle(.primary)
                .fontDesign(style.fontDesign)
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette))
        })
    }
}

struct BrewRewardGoalSurface: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var role: RewardGoalSurfaceRole
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            switch role {
            case .editor:
                BrewSecondarySurface(radius: 18, visualStyle: style, providedPalette: palette)
                    .overlay {
                        LinearGradient(stops: [
                            .init(color: palette.surface.opacity(palette.isDark ? 0.74 : 0.64), location: 0),
                            .init(color: palette.surface.opacity(palette.isDark ? 0.76 : 0.68), location: 0.65),
                            .init(color: palette.surface.opacity(0.38), location: 1)
                        ], startPoint: .topLeading, endPoint: .bottomTrailing)
                            .clipShape(BrewContour(style: style, radius: 18))
                    }
                    .overlay(BrewGoalSurfaceOrnaments(style: style, palette: palette, role: role).padding(8))
            case .card:
                material(opacity: palette.isDark ? 0.78 : style == .ink ? 0.48 : 0.58, radius: 12)
                    .overlay(BrewGoalSurfaceOrnaments(style: style, palette: palette, role: role).padding(8))
            case .badge:
                material(opacity: palette.isDark ? 0.96 : 0.86, radius: 8)
                    .overlay(BrewGoalSurfaceOrnaments(style: style, palette: palette, role: role).padding(2))
                    .shadow(color: style == .cyberpunk ? palette.color.opacity(0.18) : .clear, radius: 3)
            case .metadata:
                material(opacity: palette.isDark ? 0.62 : 0.60, radius: 6)
            case .toolbar:
                Color.clear
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func material(opacity: Double, radius: CGFloat) -> some View {
        let shape = BrewContour(style: style, radius: radius)
        return shape.fill(palette.surface.opacity(reduceTransparency ? 1 : opacity))
            .overlay {
                if style == .ink {
                    BrewInkWash(palette: palette, darkFill: false).opacity(0.62).clipShape(shape)
                } else if style != .postImpressionism && style != .custom {
                    BrewMaterialTexture(style: style, palette: palette, strength: role == .badge ? 0.26 : 0.10).clipShape(shape)
                }
            }
            .overlay {
                if [.porcelain, .gothic].contains(style) {
                    shape.fill(LinearGradient(colors: [.white.opacity(palette.isDark ? 0.08 : 0.52), .clear, palette.color.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .overlay(shape.stroke(palette.color.opacity(role == .badge ? 0.56 : role == .metadata ? 0.18 : 0.30), lineWidth: style == .ink ? 0.65 : 0.85))
    }
}

private struct BrewGoalSurfaceOrnaments: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var role: RewardGoalSurfaceRole

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            guard size.width > 12, size.height > 10 else { return }
            if role == .badge {
                badge(context, bounds)
            } else if role == .editor || role == .card {
                corners(context, bounds)
            }
        }.allowsHitTesting(false)
    }

    private func corners(_ context: GraphicsContext, _ rect: CGRect) {
        guard [.gothic, .artDeco, .cyberpunk, .western, .persian].contains(style) else { return }
        var path = Path()
        let length: CGFloat = role == .editor ? 23 : 12
        for (x, y, direction) in [(rect.minX, rect.minY, CGFloat(1)), (rect.maxX, rect.maxY, CGFloat(-1))] {
            path.move(to: CGPoint(x: x, y: y + length * direction))
            path.addLine(to: CGPoint(x: x, y: y + 4 * direction))
            path.addLine(to: CGPoint(x: x + 4 * direction, y: y))
            path.addLine(to: CGPoint(x: x + length * direction, y: y))
            if style == .gothic || style == .artDeco {
                path.move(to: CGPoint(x: x + 3 * direction, y: y + length * 0.7 * direction))
                path.addLine(to: CGPoint(x: x + 3 * direction, y: y + 5 * direction))
                path.addLine(to: CGPoint(x: x + length * 0.7 * direction, y: y + 3 * direction))
            }
        }
        context.stroke(path, with: .color(palette.color.opacity(0.48)), lineWidth: 0.8)
    }

    private func badge(_ context: GraphicsContext, _ rect: CGRect) {
        switch style {
        case .cyberpunk:
            for x in [rect.minX + 1, rect.maxX - 3] {
                context.fill(Path(CGRect(x: x, y: rect.midY - 2.5, width: 2, height: 5)), with: .color(palette.color.opacity(0.82)))
            }
        case .gothic, .persian, .artDeco:
            for x in [rect.minX + 3, rect.maxX - 3] {
                var facet = Path()
                facet.addLines([CGPoint(x: x, y: rect.midY - 2), CGPoint(x: x + 1.4, y: rect.midY), CGPoint(x: x, y: rect.midY + 2), CGPoint(x: x - 1.4, y: rect.midY)])
                facet.closeSubpath()
                context.fill(facet, with: .color(palette.color.opacity(0.55)))
            }
        case .western:
            let inset = rect.insetBy(dx: 2, dy: 2)
            context.stroke(Path(roundedRect: inset, cornerRadius: 3), with: .color(palette.color.opacity(0.38)), style: StrokeStyle(lineWidth: 0.6, dash: [1.5, 2.5]))
        case .porcelain:
            let highlight = CGRect(x: rect.minX + 5, y: rect.minY + 1.5, width: max(0, rect.width - 10), height: 1)
            context.fill(Path(roundedRect: highlight, cornerRadius: 1), with: .color(.white.opacity(0.72)))
        default:
            break
        }
    }
}
