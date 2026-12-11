import AppKit
import SwiftUI

struct BrewMaterialTexture: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var strength = 1.0

    nonisolated static func prepare(_ style: BrewVisualStyle) {
        if style == .western { _ = leatherRelief }
        else { _ = relief(for: style) }
    }

    var body: some View {
        ZStack {
            if style == .western, let image = Self.leatherRelief {
                Rectangle().fill(ImagePaint(image: Image(decorative: image, scale: 1), scale: 0.25))
            } else if let image = Self.relief(for: style) {
                Rectangle().fill(ImagePaint(image: Image(decorative: image, scale: 1), scale: 0.5))
                    .opacity(style == .gothic ? 0.42 : style == .persian ? 0.16 : 1)
                    .mask {
                        if style == .gothic {
                            ZStack {
                                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .clear, location: 0.07),
                                    .init(color: .clear, location: 0.93), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom)
                                LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .clear, location: 0.07),
                                    .init(color: .clear, location: 0.93), .init(color: .white, location: 1)], startPoint: .leading, endPoint: .trailing)
                            }
                        } else { Color.white }
                    }
            }
            Canvas { context, size in
                guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
                      size.width <= 32768, size.height <= 32768,
                      size.width * size.height < 1_000_000_000 else { return }
                let w = size.width, h = size.height
                let count = min(900, max(24, Int(w * h / 140)))
                let dark = palette.isDark
                let grain = style == .ukiyoe ? Color(red: 0.48, green: 0.35, blue: 0.18) : dark ? Color.white : palette.color
                func unit(_ index: Int, _ salt: Int) -> CGFloat {
                    var value = UInt64(index + 1) &* 2862933555777941757 &+ UInt64(salt + 1) &* 3037000493
                    value = (value ^ (value >> 17)) &* 3202034522624059733
                    return CGFloat(value & 0xFFFFFF) / CGFloat(0xFFFFFF)
                }
                func line(_ first: CGPoint, _ last: CGPoint, color: Color, width: CGFloat = 0.35) {
                    var path = Path(); path.move(to: first); path.addLine(to: last)
                    context.stroke(path, with: .color(color), lineWidth: width)
                }
                switch style {
                case .custom: break
                case .ink, .ukiyoe, .anime, .bauhaus, .cubism:
                    let fibers = min(4200, max(32, Int(w * h / 110)))
                    for index in 0 ..< fibers {
                        let x = unit(index, 1) * w, y = unit(index, 3) * h
                        let edge = max(abs(x / w - 0.5), abs(y / h - 0.5))
                        let opacity = (style == .anime ? 0.12 : style == .bauhaus ? 0.13 : style == .ink ? 0.14 : 0.10) * (0.55 + edge)
                        let longFiber = index % 14 == 0
                        let length = style == .ink ? (longFiber ? 8 + unit(index, 7) * 10 : 1.5 + unit(index, 7) * 4) : style == .bauhaus ? 0.8 : 1 + unit(index, 7) * 4
                        let vertical = style == .cubism && Int(x / 64) % 2 == 0
                        let angle = unit(index, 9) * .pi * 2
                        let dx = style == .ink ? cos(angle) * length : vertical ? 0.4 : length
                        let dy = style == .ink ? sin(angle) * length : vertical ? length : unit(index, 5) - 0.5
                        if style == .ink {
                            var fiber = Path(); fiber.move(to: CGPoint(x: x, y: y))
                            fiber.addQuadCurve(to: CGPoint(x: x + dx, y: y + dy),
                                control: CGPoint(x: x + dx / 2 - dy * 0.16, y: y + dy / 2 + dx * 0.16))
                            context.stroke(fiber, with: .color(grain.opacity(opacity)), lineWidth: longFiber ? 0.24 : 0.28)
                        } else {
                            line(CGPoint(x: x, y: y), CGPoint(x: x + dx, y: y + dy),
                                 color: grain.opacity(opacity), width: style == .bauhaus ? 0.6 : style == .anime ? 0.45 : 0.35)
                        }
                    }
                case .western:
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
                case .postImpressionism, .persian:
                    let spacing: CGFloat = style == .persian ? 3.6 : 4.5
                    var warp = Path(), weft = Path()
                    for row in 0 ..< min(240, Int(h / spacing) + 1) {
                        let y = CGFloat(row) * spacing
                        warp.move(to: CGPoint(x: 0, y: y)); warp.addLine(to: CGPoint(x: w, y: y))
                    }
                    for column in 0 ..< min(240, Int(w / spacing) + 1) {
                        let x = CGFloat(column) * spacing
                        weft.move(to: CGPoint(x: x, y: 0)); weft.addLine(to: CGPoint(x: x, y: h))
                    }
                    context.stroke(warp, with: .color(grain.opacity(style == .persian ? 0.025 : 0.045)), lineWidth: 0.45)
                    context.stroke(weft, with: .color(palette.secondary.opacity(style == .persian ? 0.035 : 0.085)), lineWidth: 0.5)
                    if style == .postImpressionism {
                        for index in 0 ..< min(90, count / 4) {
                            let x = unit(index, 2) * w, y = unit(index, 6) * h
                            line(CGPoint(x: x, y: y), CGPoint(x: x + 2 + unit(index, 3) * 4, y: y + 0.8),
                                 color: palette.secondary.opacity(0.095), width: 0.7)
                        }
                    }
                case .cyberpunk: break
                case .artDeco:
                    for column in 0 ..< min(240, Int(w / 2.5) + 1) {
                        let x = CGFloat(column) * 2.5
                        line(CGPoint(x: x, y: 0), CGPoint(x: x + 0.4, y: h), color: palette.color.opacity(column % 3 == 0 ? 0.15 : 0.055))
                    }
                case .gothic:
                    for index in 0 ..< min(32, count / 12) {
                        let x = unit(index, 2) * w, y = unit(index, 5) * h
                        guard x < w * 0.07 || x > w * 0.93 || y < h * 0.07 || y > h * 0.93 else { continue }
                        let diameter = 0.5 + unit(index, 8) * 0.7
                        context.stroke(Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter * 1.4)),
                            with: .color(.white.opacity(0.07)), lineWidth: 0.3)
                    }
                case .porcelain:
                    BrewEasternOrnaments.porcelain(&context, size: size, palette: palette)
                    for index in 0 ..< min(260, count) {
                        let point = CGRect(x: unit(index, 2) * w, y: unit(index, 4) * h, width: 0.4, height: 0.4)
                        context.fill(Path(ellipseIn: point), with: .color(palette.color.opacity(0.10)))
                    }
                }
            }
        }.opacity(min(1, max(0, strength)) * ([.anime, .cubism].contains(style) ? 0.55 : 1))
            .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    nonisolated private static func relief(for style: BrewVisualStyle) -> CGImage? {
        switch style {
        case .ink: inkRelief
        case .ukiyoe: washiRelief
        case .anime: cottonRelief
        case .bauhaus: matteRelief
        case .cubism: kraftRelief
        case .persian: silkRelief
        case .artDeco: lacquerRelief
        case .gothic: glassRelief
        case .porcelain: glazeRelief
        case .custom, .western, .postImpressionism, .cyberpunk: nil
        }
    }

    nonisolated private static let inkRelief = makeRelief(.ink)
    nonisolated private static let washiRelief = makeRelief(.ukiyoe)
    nonisolated private static let cottonRelief = makeRelief(.anime)
    nonisolated private static let matteRelief = makeRelief(.bauhaus)
    nonisolated private static let kraftRelief = makeRelief(.cubism)
    nonisolated private static let silkRelief = makeRelief(.persian)
    nonisolated private static let lacquerRelief = makeRelief(.artDeco)
    nonisolated private static let glassRelief = makeRelief(.gothic)
    nonisolated private static let glazeRelief = makeRelief(.porcelain)

    nonisolated private static func makeRelief(_ style: BrewVisualStyle) -> CGImage? {
        let side = 96
        func random(_ x: Int, _ y: Int, columns: Int, rows: Int, salt: UInt64) -> Double {
            let a = (x % columns + columns) % columns, b = (y % rows + rows) % rows
            var value = UInt64(a + b * columns + 1) &* 2862933555777941757 &+ salt
            value = (value ^ (value >> 17)) &* 3202034522624059733
            return Double(value & 0xFFFFFF) / Double(0xFFFFFF)
        }
        func noise(_ x: Int, _ y: Int, _ pitchX: Int, _ pitchY: Int, _ salt: UInt64) -> Double {
            let a = x / pitchX, b = y / pitchY
            let tx = Double(x % pitchX) / Double(pitchX), ty = Double(y % pitchY) / Double(pitchY)
            let u = tx * tx * (3 - 2 * tx), v = ty * ty * (3 - 2 * ty)
            func value(_ dx: Int, _ dy: Int) -> Double {
                random(a + dx, b + dy, columns: side / pitchX, rows: side / pitchY, salt: salt)
            }
            return (value(0, 0) * (1 - u) + value(1, 0) * u) * (1 - v)
                + (value(0, 1) * (1 - u) + value(1, 1) * u) * v
        }
        var height = [Double](repeating: 0, count: side * side)
        for y in 0 ..< side {
            for x in 0 ..< side {
                let fine = noise(x, y, 2, 2, 37)
                let rough = noise(x, y, 8, 8, 113)
                let horizontal = sin(Double(y) * .pi / 2)
                let vertical = sin(Double(x) * .pi / 2)
                let value: Double = switch style {
                case .ink: noise(x, y, 12, 2, 61) * 0.54 + fine * 0.30 + rough * 0.16
                case .ukiyoe: noise(x, y, 24, 24, 79) * 0.72 + fine * 0.08 + rough * 0.30
                case .anime: horizontal * 0.12 + vertical * 0.12 + fine * 0.15 + noise(x, y, 4, 4, 43) * 0.32
                case .bauhaus: fine * 0.48 + rough * 0.22
                case .cubism: sin(Double(y) * .pi / 3) * 0.20 + fine * 0.29 + rough * 0.27
                case .persian: sin(Double(x - y) * .pi / 3) * 0.19 + horizontal * 0.12 + vertical * 0.07 + fine * 0.07
                case .artDeco: noise(x, y, 2, 24, 151) * 0.38 + vertical * 0.07 + fine * 0.025
                case .gothic: noise(x, y, 12, 12, 173) * 0.55 + noise(x, y, 6, 6, 191) * 0.04
                case .porcelain: noise(x, y, 6, 6, 211) * 0.40 + fine * 0.09
                case .custom, .western, .postImpressionism, .cyberpunk: 0
                }
                height[y * side + x] = value
            }
        }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let amplitude: Double = style == .ink ? 38 : style == .ukiyoe ? 32
            : style == .bauhaus ? 40 : style == .gothic ? 28 : style == .porcelain || style == .cubism ? 45 : 65
        for y in 0 ..< side {
            for x in 0 ..< side {
                let dx = height[y * side + (x + 1) % side] - height[y * side + (x + side - 1) % side]
                let dy = height[((y + 1) % side) * side + x] - height[((y + side - 1) % side) * side + x]
                let shade = max(-0.32, min(0.32, -dx * 0.7 - dy * 0.9))
                let offset = (y * side + x) * 4
                if style == .ukiyoe {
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

    nonisolated private static let leatherRelief: CGImage? = {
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
    }()
}

struct BrewDashboardMaterial: View {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var placement: BrewDashboardSurface.Placement
    var reduceTransparency = false

    var body: some View {
        let shape = BrewContour(style: style == .anime ? .custom : style, radius: 16)
        let base = style == .western
            ? Color(nsColor: palette.surfaceNSColor.blended(withFraction: 0.14, of: NSColor(palette.secondary)) ?? palette.surfaceNSColor)
            : palette.surface
        shape.fill(base.opacity(reduceTransparency ? 1 : style == .cubism ? 0.94 : style == .anime ? 0.28 : style == .western ? 0.42 : style == .porcelain ? 0.34 : style == .ink ? 0.30 : palette.isDark ? 0.64 : 0.54))
            .overlay {
                if style != .postImpressionism { BrewMaterialTexture(style: style, palette: palette, strength: style == .western ? 0.45 : style == .anime ? 0.16 : 1).clipShape(shape) }
                shape.fill(LinearGradient(stops: [
                    .init(color: .white.opacity([.porcelain, .gothic, .artDeco].contains(style) ? 0.10 : 0.035), location: 0),
                    .init(color: .clear, location: 0.12),
                    .init(color: .clear, location: 0.86),
                    .init(color: .black.opacity(palette.isDark ? 0.10 : 0.035), location: 1),
                ], startPoint: .top, endPoint: .bottom))
                if style == .bauhaus, placement == .estimate {
                    Rectangle().fill(palette.secondary).frame(width: 2).frame(maxWidth: .infinity, alignment: .leading).clipShape(shape)
                }
                if style == .cubism {
                    Canvas { context, size in
                        BrewArchitecturalOrnaments.surface(style, in: context, size: size, palette: palette)
                    }.clipShape(shape)
                }
                if placement == .card {
                    shape.stroke(style == .bauhaus ? .black.opacity(0.20) : palette.border.opacity(0.6), lineWidth: 0.7)
                    if style == .bauhaus {
                        Rectangle().fill(palette.secondary).frame(width: 3).frame(maxWidth: .infinity, alignment: .leading).clipShape(shape)
                    }
                    if style == .artDeco {
                        Canvas { context, size in
                            BrewArchitecturalOrnaments.surface(style, in: context, size: size, palette: palette)
                        }.opacity(0.5).clipShape(shape)
                    }
                    if [.cyberpunk, .western].contains(style) {
                        Canvas { context, size in
                            BrewPopOrnaments.surface(style, in: context, size: size, palette: palette)
                        }.opacity(0.5).clipShape(shape)
                    }
                }
            }
            .shadow(color: style == .cubism && placement != .heading ? .black.opacity(0.16) : .clear,
                radius: 1.5, x: 2, y: 3)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
