import AppKit
import SwiftUI

struct BrewFiberGrain {
    var opacity: CGFloat
    var lineWidth: CGFloat = 0.35
    var fixedLength: CGFloat? = nil
    var verticalColumns = false
    var brush = false
    var tint: Color? = nil
}

enum BrewMaterialGrain {
    case none
    case fibers(BrewFiberGrain)
    case leather
    case weave(spacing: CGFloat, warp: Double, weft: Double, brushstrokes: Bool)
    case pinstripe
    case glassSpecks
    case glaze
}

struct BrewReliefSample {
    static let side = 96
    let x: Int
    let y: Int

    private func random(_ x: Int, _ y: Int, columns: Int, rows: Int, salt: UInt64) -> Double {
        let a = (x % columns + columns) % columns, b = (y % rows + rows) % rows
        var value = UInt64(a + b * columns + 1) &* 2862933555777941757 &+ salt
        value = (value ^ (value >> 17)) &* 3202034522624059733
        return Double(value & 0xFFFFFF) / Double(0xFFFFFF)
    }

    func noise(_ pitchX: Int, _ pitchY: Int, _ salt: UInt64) -> Double {
        let side = Self.side
        let a = x / pitchX, b = y / pitchY
        let tx = Double(x % pitchX) / Double(pitchX), ty = Double(y % pitchY) / Double(pitchY)
        let u = tx * tx * (3 - 2 * tx), v = ty * ty * (3 - 2 * ty)
        func value(_ dx: Int, _ dy: Int) -> Double {
            random(a + dx, b + dy, columns: side / pitchX, rows: side / pitchY, salt: salt)
        }
        return (value(0, 0) * (1 - u) + value(1, 0) * u) * (1 - v)
            + (value(0, 1) * (1 - u) + value(1, 1) * u) * v
    }

    var fine: Double { noise(2, 2, 37) }
    var rough: Double { noise(8, 8, 113) }
    var horizontal: Double { sin(Double(y) * .pi / 2) }
    var vertical: Double { sin(Double(x) * .pi / 2) }
}

enum BrewMaterialRelief {
    case leather(CGImage?)
    case embossed(CGImage?, opacity: Double = 1, framed: Bool = false)

    static func emboss(amplitude: Double, washi: Bool = false, height sample: (BrewReliefSample) -> Double) -> CGImage? {
        let side = BrewReliefSample.side
        var height = [Double](repeating: 0, count: side * side)
        for y in 0 ..< side {
            for x in 0 ..< side {
                height[y * side + x] = sample(BrewReliefSample(x: x, y: y))
            }
        }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0 ..< side {
            for x in 0 ..< side {
                let dx = height[y * side + (x + 1) % side] - height[y * side + (x + side - 1) % side]
                let dy = height[((y + 1) % side) * side + x] - height[((y + side - 1) % side) * side + x]
                let shade = max(-0.32, min(0.32, -dx * 0.7 - dy * 0.9))
                let offset = (y * side + x) * 4
                if washi {
                    let age = min(1, max(0, height[y * side + x]))
                    pixels[offset] = 164; pixels[offset + 1] = 118; pixels[offset + 2] = 58
                    pixels[offset + 3] = UInt8(min(36, 10 + age * 18 + abs(shade) * 100).rounded())
                    continue
                }
                let color: UInt8 = shade > 0 ? 255 : 0
                pixels[offset] = color; pixels[offset + 1] = color; pixels[offset + 2] = color
                pixels[offset + 3] = UInt8((abs(shade) * amplitude).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func leatherImage() -> CGImage? {
        let side = 96
        func random(_ x: Int, _ y: Int, period: Int, salt: UInt64) -> Double {
            let a = (x % period + period) % period, b = (y % period + period) % period
            var value = UInt64(a + b * period + 1) &* 2862933555777941757 &+ salt
            value = (value ^ (value >> 17)) &* 3202034522624059733
            return Double(value & 0xFFFFFF) / Double(0xFFFFFF)
        }
        func noise(_ x: Int, _ y: Int, pitch: Int, salt: UInt64) -> Double {
            let a = x / pitch, b = y / pitch
            let tx = Double(x % pitch) / Double(pitch), ty = Double(y % pitch) / Double(pitch)
            let u = tx * tx * (3 - 2 * tx), v = ty * ty * (3 - 2 * ty)
            let first = random(a, b, period: side / pitch, salt: salt) * (1 - u)
                + random(a + 1, b, period: side / pitch, salt: salt) * u
            let second = random(a, b + 1, period: side / pitch, salt: salt) * (1 - u)
                + random(a + 1, b + 1, period: side / pitch, salt: salt) * u
            return first * (1 - v) + second * v
        }
        var height = [Double](repeating: 0, count: side * side)
        for y in 0 ..< side {
            for x in 0 ..< side {
                let broad = 1 - abs(noise(x, y, pitch: 12, salt: 137) * 2 - 1)
                height[y * side + x] = broad * 0.78 + noise(x, y, pitch: 3, salt: 947) * 0.22
            }
        }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0 ..< side {
            for x in 0 ..< side {
                let dx = height[y * side + (x + 1) % side] - height[y * side + (x + side - 1) % side]
                let dy = height[((y + 1) % side) * side + x] - height[((y + side - 1) % side) * side + x]
                let shade = max(-0.2, min(0.2, -dx * 0.8 - dy * 1.1 + (random(x, y, period: side, salt: 31) - 0.5) * 0.025))
                let offset = (y * side + x) * 4
                let value: UInt8 = shade > 0 ? 255 : 0
                pixels[offset] = value; pixels[offset + 1] = value; pixels[offset + 2] = value
                pixels[offset + 3] = UInt8((abs(shade) * 110).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

struct BrewMaterialTexture: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var strength = 1.0

    nonisolated static func prepare(_ style: BrewVisualStyle) {
        _ = style.skin.materialRelief
    }

    var body: some View {
        let skin = style.skin
        ZStack {
            switch skin.materialRelief {
            case .leather(let image?):
                Rectangle().fill(ImagePaint(image: Image(decorative: image, scale: 1), scale: 0.25))
            case .embossed(let image?, let opacity, let framed):
                Rectangle().fill(ImagePaint(image: Image(decorative: image, scale: 1), scale: 0.5))
                    .opacity(opacity)
                    .mask {
                        if framed {
                            ZStack {
                                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .clear, location: 0.07),
                                    .init(color: .clear, location: 0.93), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
                                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .clear, location: 0.07),
                                    .init(color: .clear, location: 0.93), .init(color: .white, location: 1)], startPoint: .leading, endPoint: .trailing)
                            }
                        } else { Color.white }
                    }
            default:
                EmptyView()
            }
            Canvas { context, size in
                guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
                      size.width <= 32768, size.height <= 32768,
                      size.width * size.height < 1_000_000_000 else { return }
                let w = size.width, h = size.height
                let count = min(900, max(24, Int(w * h / 140)))
                let dark = palette.isDark
                func unit(_ index: Int, _ salt: Int) -> CGFloat {
                    var value = UInt64(index + 1) &* 2862933555777941757 &+ UInt64(salt + 1) &* 3037000493
                    value = (value ^ (value >> 17)) &* 3202034522624059733
                    return CGFloat(value & 0xFFFFFF) / CGFloat(0xFFFFFF)
                }
                func line(_ first: CGPoint, _ last: CGPoint, color: Color, width: CGFloat = 0.35) {
                    var path = Path(); path.move(to: first); path.addLine(to: last)
                    context.stroke(path, with: .color(color), lineWidth: width)
                }
                switch skin.materialGrain {
                case .none: break
                case .fibers(let fiber):
                    let grain = fiber.tint ?? (dark ? Color.white : palette.color)
                    let fibers = min(4200, max(32, Int(w * h / 110)))
                    for index in 0 ..< fibers {
                        let x = unit(index, 1) * w, y = unit(index, 3) * h
                        let edge = max(abs(x / w - 0.5), abs(y / h - 0.5))
                        let opacity = fiber.opacity * (0.55 + edge)
                        let longFiber = index % 14 == 0
                        let length = fiber.brush ? (longFiber ? 8 + unit(index, 7) * 10 : 1.5 + unit(index, 7) * 4) : fiber.fixedLength ?? 1 + unit(index, 7) * 4
                        let vertical = fiber.verticalColumns && Int(x / 64) % 2 == 0
                        let angle = unit(index, 9) * .pi * 2
                        let dx = fiber.brush ? cos(angle) * length : vertical ? 0.4 : length
                        let dy = fiber.brush ? sin(angle) * length : vertical ? length : unit(index, 5) - 0.5
                        if fiber.brush {
                            var stroke = Path(); stroke.move(to: CGPoint(x: x, y: y))
                            stroke.addQuadCurve(to: CGPoint(x: x + dx, y: y + dy),
                                control: CGPoint(x: x + dx / 2 - dy * 0.16, y: y + dy / 2 + dx * 0.16))
                            context.stroke(stroke, with: .color(grain.opacity(opacity)), lineWidth: longFiber ? 0.24 : 0.28)
                        } else {
                            line(CGPoint(x: x, y: y), CGPoint(x: x + dx, y: y + dy),
                                 color: grain.opacity(opacity), width: fiber.lineWidth)
                        }
                    }
                case .leather:
                    for index in 0 ..< min(260, count) {
                        let x = unit(index, 1) * w, y = unit(index, 4) * h
                        let radius = 0.35 + unit(index, 9) * 0.65
                        let pore = CGRect(x: x, y: y, width: radius * 1.3, height: radius)
                        context.fill(Path(ellipseIn: pore), with: .color(palette.secondary.opacity(0.16)))
                        let length = index % 7 == 0 ? 2.5 + unit(index, 8) * 3 : radius * 1.6
                        var crease = Path(); crease.move(to: CGPoint(x: x - length / 2, y: y + radius))
                        crease.addQuadCurve(to: CGPoint(x: x + length / 2, y: y + radius * 0.6),
                            control: CGPoint(x: x, y: y - radius * 0.5))
                        context.stroke(crease, with: .color(palette.secondary.opacity(0.13)), lineWidth: 0.4)
                        var reflection = context; reflection.translateBy(x: 0.2, y: 0.5)
                        reflection.stroke(crease, with: .color(.white.opacity(0.13)), lineWidth: 0.35)
                    }
                case .weave(let spacing, let warpOpacity, let weftOpacity, let brushstrokes):
                    let grain = dark ? Color.white : palette.color
                    var warp = Path(), weft = Path()
                    for row in 0 ..< min(240, Int(h / spacing) + 1) {
                        let y = CGFloat(row) * spacing
                        warp.move(to: CGPoint(x: 0, y: y)); warp.addLine(to: CGPoint(x: w, y: y))
                    }
                    for column in 0 ..< min(240, Int(w / spacing) + 1) {
                        let x = CGFloat(column) * spacing
                        weft.move(to: CGPoint(x: x, y: 0)); weft.addLine(to: CGPoint(x: x, y: h))
                    }
                    context.stroke(warp, with: .color(grain.opacity(warpOpacity)), lineWidth: 0.45)
                    context.stroke(weft, with: .color(palette.secondary.opacity(weftOpacity)), lineWidth: 0.5)
                    if brushstrokes {
                        for index in 0 ..< min(90, count / 4) {
                            let x = unit(index, 2) * w, y = unit(index, 6) * h
                            line(CGPoint(x: x, y: y), CGPoint(x: x + 2 + unit(index, 3) * 4, y: y + 0.8),
                                 color: palette.secondary.opacity(0.095), width: 0.7)
                        }
                    }
                case .pinstripe:
                    for column in 0 ..< min(240, Int(w / 2.5) + 1) {
                        let x = CGFloat(column) * 2.5
                        line(CGPoint(x: x, y: 0), CGPoint(x: x + 0.4, y: h), color: palette.color.opacity(column % 3 == 0 ? 0.15 : 0.055))
                    }
                case .glassSpecks:
                    for index in 0 ..< min(32, count / 12) {
                        let x = unit(index, 2) * w, y = unit(index, 5) * h
                        guard x < w * 0.07 || x > w * 0.93 || y < h * 0.07 || y > h * 0.93 else { continue }
                        let diameter = 0.5 + unit(index, 8) * 0.7
                        context.stroke(Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter * 1.4)),
                            with: .color(.white.opacity(0.07)), lineWidth: 0.3)
                    }
                case .glaze:
                    BrewEasternOrnaments.porcelain(&context, size: size, palette: palette)
                    for index in 0 ..< min(260, count) {
                        let point = CGRect(x: unit(index, 2) * w, y: unit(index, 4) * h, width: 0.4, height: 0.4)
                        context.fill(Path(ellipseIn: point), with: .color(palette.color.opacity(0.10)))
                    }
                }
            }
        }.opacity(min(1, max(0, strength)) * skin.materialOpacity)
            .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewDashboardMaterial: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var placement: BrewDashboardSurface.Placement
    var reduceTransparency = false

    var body: some View {
        let skin = style.skin
        let shape = BrewContour(style: skin.dashboardUsesPlainContour ? .custom : style, radius: 16)
        shape.fill(skin.dashboardBase(palette).opacity(reduceTransparency ? 1 : skin.dashboardOpacity(palette)))
            .overlay {
                if let strength = skin.surfaceTextureStrength { BrewMaterialTexture(style: style, palette: palette, strength: strength).clipShape(shape) }
                shape.fill(LinearGradient(stops: [
                    .init(color: .white.opacity(skin.dashboardSheen), location: 0),
                    .init(color: .clear, location: 0.12),
                    .init(color: .clear, location: 0.86),
                    .init(color: .black.opacity(palette.isDark ? 0.10 : 0.035), location: 1),
                ], startPoint: .top, endPoint: .bottom))
                if skin.dashboardAccentBar, placement == .estimate {
                    Rectangle().fill(palette.secondary).frame(width: 2).frame(maxWidth: .infinity, alignment: .leading).clipShape(shape)
                }
                if skin.dashboardOrnament == .base {
                    Canvas { context, size in
                        skin.drawSurfaceOrnament(in: context, size: size, palette: palette)
                    }.clipShape(shape)
                }
                if placement == .card {
                    shape.stroke(skin.dashboardCardStroke(palette), lineWidth: 0.7)
                    if skin.dashboardAccentBar {
                        Rectangle().fill(palette.secondary).frame(width: 3).frame(maxWidth: .infinity, alignment: .leading).clipShape(shape)
                    }
                    if skin.dashboardOrnament == .card {
                        Canvas { context, size in
                            skin.drawSurfaceOrnament(in: context, size: size, palette: palette)
                        }.opacity(0.5).clipShape(shape)
                    }
                }
            }
            .shadow(color: skin.hasDropShadow && placement != .heading ? .black.opacity(0.16) : .clear,
                radius: 1.5, x: 2, y: 3)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
