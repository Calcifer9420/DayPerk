import AppKit
import ImageIO
import SwiftUI

private enum BrewPorcelainArtwork {
    struct Ornaments: @unchecked Sendable {
        var flower, floret, risingBird, glidingBird: NSImage?
    }
    private static let lock = NSLock()
    private static var stored: Ornaments?

    static var ready: Ornaments? {
        lock.lock(); defer { lock.unlock() }
        return stored
    }

    @discardableResult static func prepare() -> Ornaments {
        if let ready { return ready }
        let value = autoreleasepool {
            let floralPattern = rawPattern(resourceName: "ChinesePorcelainPattern")
            let birdPattern = rawPattern(resourceName: "ChinesePorcelainBirds", thumbnail: true)
            return Ornaments(flower: flower(floralPattern), floret: floret(floralPattern),
                risingBird: risingBird(birdPattern), glidingBird: glidingBird(birdPattern))
        }
        lock.lock(); defer { lock.unlock() }
        if stored == nil { stored = value }
        return stored ?? value
    }

    private static func rawPattern(resourceName: String, thumbnail: Bool = false) -> CGImage? {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "heic") else { return nil }
        let image: CGImage?
        if thumbnail {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3072,
            ] as CFDictionary)
        } else {
            image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        guard let image else { return nil }
        return image.cropping(to: CGRect(x: Double(image.width) * 0.03, y: Double(image.height) * 0.059,
            width: Double(image.width) * 0.94, height: Double(image.height) * 0.925))
    }

    private static func makePigment(_ source: CGImage?) -> NSImage? {
        guard let pattern = source,
              let context = CGContext(data: nil, width: pattern.width, height: pattern.height, bitsPerComponent: 8,
                bytesPerRow: pattern.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(pattern, in: CGRect(x: 0, y: 0, width: pattern.width, height: pattern.height))
        for y in 0 ..< pattern.height {
            for x in 0 ..< pattern.width {
                let offset = y * pattern.width * 4 + x * 4

                let density = min(1, max(0, (0.80 - Double(data[offset]) / 255) / 0.67))
                data[offset] = UInt8(25 * density); data[offset + 1] = UInt8(57 * density); data[offset + 2] = UInt8(112 * density)
                data[offset + 3] = UInt8(density * 255)
            }
        }
        guard let result = context.makeImage() else { return nil }
        return NSImage(cgImage: result, size: NSSize(width: pattern.width, height: pattern.height))
    }

    private static func flower(_ floralPattern: CGImage?) -> NSImage? {
        ornament(source: floralPattern, rect: CGRect(x: 800, y: 2440, width: 620, height: 480), outset: 1.04, outline: [
            CGPoint(x: 831, y: 2658),
            CGPoint(x: 865, y: 2606),
            CGPoint(x: 893, y: 2566),
            CGPoint(x: 950, y: 2516),
            CGPoint(x: 1008, y: 2500),
            CGPoint(x: 1067, y: 2470),
            CGPoint(x: 1129, y: 2455),
            CGPoint(x: 1179, y: 2501),
            CGPoint(x: 1248, y: 2505),
            CGPoint(x: 1294, y: 2547),
            CGPoint(x: 1346, y: 2599),
            CGPoint(x: 1383, y: 2632),
            CGPoint(x: 1369, y: 2695),
            CGPoint(x: 1376, y: 2722),
            CGPoint(x: 1337, y: 2771),
            CGPoint(x: 1328, y: 2818),
            CGPoint(x: 1286, y: 2838),
            CGPoint(x: 1242, y: 2869),
            CGPoint(x: 1194, y: 2885),
            CGPoint(x: 1159, y: 2854),
            CGPoint(x: 1101, y: 2871),
            CGPoint(x: 1041, y: 2873),
            CGPoint(x: 1003, y: 2825),
            CGPoint(x: 932, y: 2824),
            CGPoint(x: 901, y: 2805),
            CGPoint(x: 888, y: 2763),
            CGPoint(x: 853, y: 2730),
            CGPoint(x: 831, y: 2703)
        ])
    }
    private static func floret(_ floralPattern: CGImage?) -> NSImage? {
        ornament(source: floralPattern, rect: CGRect(x: 1820, y: 260, width: 440, height: 380), outline: [
            CGPoint(x: 1850, y: 435),
            CGPoint(x: 1875, y: 408),
            CGPoint(x: 1908, y: 402),
            CGPoint(x: 1888, y: 375),
            CGPoint(x: 1890, y: 347),
            CGPoint(x: 1907, y: 326),
            CGPoint(x: 1930, y: 329),
            CGPoint(x: 1955, y: 354),
            CGPoint(x: 1957, y: 313),
            CGPoint(x: 1970, y: 284),
            CGPoint(x: 1994, y: 272),
            CGPoint(x: 2017, y: 277),
            CGPoint(x: 2036, y: 307),
            CGPoint(x: 2035, y: 345),
            CGPoint(x: 2050, y: 366),
            CGPoint(x: 2064, y: 314),
            CGPoint(x: 2084, y: 285),
            CGPoint(x: 2116, y: 276),
            CGPoint(x: 2125, y: 304),
            CGPoint(x: 2115, y: 346),
            CGPoint(x: 2092, y: 379),
            CGPoint(x: 2118, y: 365),
            CGPoint(x: 2140, y: 333),
            CGPoint(x: 2166, y: 319),
            CGPoint(x: 2192, y: 326),
            CGPoint(x: 2203, y: 351),
            CGPoint(x: 2188, y: 382),
            CGPoint(x: 2141, y: 414),
            CGPoint(x: 2164, y: 413),
            CGPoint(x: 2194, y: 398),
            CGPoint(x: 2218, y: 403),
            CGPoint(x: 2234, y: 433),
            CGPoint(x: 2233, y: 452),
            CGPoint(x: 2214, y: 476),
            CGPoint(x: 2174, y: 481),
            CGPoint(x: 2155, y: 472),
            CGPoint(x: 2183, y: 504),
            CGPoint(x: 2186, y: 529),
            CGPoint(x: 2169, y: 555),
            CGPoint(x: 2148, y: 560),
            CGPoint(x: 2122, y: 541),
            CGPoint(x: 2095, y: 514),
            CGPoint(x: 2110, y: 552),
            CGPoint(x: 2103, y: 591),
            CGPoint(x: 2089, y: 609),
            CGPoint(x: 2067, y: 602),
            CGPoint(x: 2051, y: 576),
            CGPoint(x: 2032, y: 536),
            CGPoint(x: 2027, y: 577),
            CGPoint(x: 2015, y: 611),
            CGPoint(x: 1996, y: 624),
            CGPoint(x: 1977, y: 616),
            CGPoint(x: 1964, y: 591),
            CGPoint(x: 1971, y: 548),
            CGPoint(x: 1990, y: 516),
            CGPoint(x: 1961, y: 541),
            CGPoint(x: 1933, y: 559),
            CGPoint(x: 1910, y: 558),
            CGPoint(x: 1891, y: 542),
            CGPoint(x: 1901, y: 517),
            CGPoint(x: 1932, y: 488),
            CGPoint(x: 1949, y: 473),
            CGPoint(x: 1900, y: 486),
            CGPoint(x: 1875, y: 478),
            CGPoint(x: 1854, y: 460)
        ])
    }

    private static func risingBird(_ birdPattern: CGImage?) -> NSImage? {
        ornament(source: birdPattern,
        rect: CGRect(x: 1405, y: 1715, width: 365, height: 405), outline: [
            CGPoint(x: 1512, y: 1721), CGPoint(x: 1542, y: 1763),
            CGPoint(x: 1577, y: 1799), CGPoint(x: 1610, y: 1822),
            CGPoint(x: 1643, y: 1849), CGPoint(x: 1654, y: 1873),
            CGPoint(x: 1651, y: 1890), CGPoint(x: 1634, y: 1907),
            CGPoint(x: 1619, y: 1914), CGPoint(x: 1647, y: 1905),
            CGPoint(x: 1676, y: 1883), CGPoint(x: 1684, y: 1858),
            CGPoint(x: 1690, y: 1832), CGPoint(x: 1708, y: 1835),
            CGPoint(x: 1717, y: 1858), CGPoint(x: 1736, y: 1868),
            CGPoint(x: 1745, y: 1885), CGPoint(x: 1743, y: 1906),
            CGPoint(x: 1726, y: 1931), CGPoint(x: 1717, y: 1967),
            CGPoint(x: 1741, y: 1973), CGPoint(x: 1756, y: 1973),
            CGPoint(x: 1766, y: 1986), CGPoint(x: 1765, y: 2005),
            CGPoint(x: 1748, y: 2022), CGPoint(x: 1716, y: 2031),
            CGPoint(x: 1684, y: 2049), CGPoint(x: 1660, y: 2063),
            CGPoint(x: 1620, y: 2074), CGPoint(x: 1580, y: 2077),
            CGPoint(x: 1544, y: 2080), CGPoint(x: 1503, y: 2088),
            CGPoint(x: 1469, y: 2100), CGPoint(x: 1433, y: 2114),
            CGPoint(x: 1410, y: 2105), CGPoint(x: 1408, y: 2080),
            CGPoint(x: 1452, y: 2053), CGPoint(x: 1480, y: 2032),
            CGPoint(x: 1514, y: 1998), CGPoint(x: 1547, y: 1950),
            CGPoint(x: 1579, y: 1916), CGPoint(x: 1573, y: 1901),
            CGPoint(x: 1568, y: 1877), CGPoint(x: 1556, y: 1865),
            CGPoint(x: 1550, y: 1834), CGPoint(x: 1535, y: 1798),
            CGPoint(x: 1524, y: 1767)
        ])
    }
    private static func glidingBird(_ birdPattern: CGImage?) -> NSImage? {
        ornament(source: birdPattern,
        rect: CGRect(x: 1695, y: 350, width: 355, height: 265), outline: [
            CGPoint(x: 1720, y: 358), CGPoint(x: 1750, y: 373),
            CGPoint(x: 1777, y: 377), CGPoint(x: 1805, y: 394),
            CGPoint(x: 1820, y: 417), CGPoint(x: 1848, y: 421),
            CGPoint(x: 1874, y: 432), CGPoint(x: 1890, y: 434),
            CGPoint(x: 1883, y: 415), CGPoint(x: 1882, y: 400),
            CGPoint(x: 1906, y: 382), CGPoint(x: 1946, y: 380),
            CGPoint(x: 1979, y: 389), CGPoint(x: 2004, y: 410),
            CGPoint(x: 2023, y: 449), CGPoint(x: 1990, y: 441),
            CGPoint(x: 1975, y: 438), CGPoint(x: 1956, y: 439),
            CGPoint(x: 1931, y: 455), CGPoint(x: 1918, y: 466),
            CGPoint(x: 1932, y: 502), CGPoint(x: 1950, y: 532),
            CGPoint(x: 1978, y: 554), CGPoint(x: 2010, y: 578),
            CGPoint(x: 2032, y: 591), CGPoint(x: 2024, y: 608),
            CGPoint(x: 1993, y: 601), CGPoint(x: 1969, y: 590),
            CGPoint(x: 1940, y: 580), CGPoint(x: 1920, y: 572),
            CGPoint(x: 1909, y: 574), CGPoint(x: 1888, y: 583),
            CGPoint(x: 1873, y: 571), CGPoint(x: 1874, y: 562),
            CGPoint(x: 1836, y: 552), CGPoint(x: 1813, y: 537),
            CGPoint(x: 1790, y: 512), CGPoint(x: 1773, y: 508),
            CGPoint(x: 1746, y: 494), CGPoint(x: 1720, y: 481),
            CGPoint(x: 1703, y: 463), CGPoint(x: 1706, y: 440),
            CGPoint(x: 1724, y: 438), CGPoint(x: 1743, y: 448),
            CGPoint(x: 1759, y: 456), CGPoint(x: 1766, y: 462),
            CGPoint(x: 1756, y: 442), CGPoint(x: 1744, y: 408)
        ])
    }

    private static func ornament(source original: CGImage?, rect: CGRect, outset: CGFloat = 1, outline: [CGPoint]) -> NSImage? {
        guard let source = original else { return nil }

        let crop = CGRect(x: (rect.minX / 2460 - 0.03) / 0.94 * Double(source.width),
            y: (rect.minY / 3706 - 0.059) / 0.925 * Double(source.height),
            width: rect.width / 2460 / 0.94 * Double(source.width), height: rect.height / 3706 / 0.925 * Double(source.height)).integral

        guard let detail = source.cropping(to: crop),
              let flower = makePigment(detail)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: flower.width, height: flower.height, bitsPerComponent: 8,
                bytesPerRow: flower.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: flower.width, height: flower.height)
        context.beginPath()
        for (index, point) in outline.enumerated() {
            let x = rect.midX + (point.x - rect.midX) * outset
            let y = rect.midY + (point.y - rect.midY) * outset
            let converted = CGPoint(x: (x - rect.minX) / rect.width * bounds.width,
                y: (1 - (y - rect.minY) / rect.height) * bounds.height)
            if index == 0 { context.move(to: converted) } else { context.addLine(to: converted) }
        }
        context.closePath(); context.clip(); context.draw(flower, in: bounds)
        guard let image = context.makeImage() else { return nil }
        return NSImage(cgImage: image, size: bounds.size)
    }

}

struct BrewPorcelainPatternScene: View {
    var panel = false
    var patternOpacity: Double = 1
    var secondaryLevel = 0
    @State private var ornaments = BrewPorcelainArtwork.ready
    nonisolated static var risingBird: NSImage? { BrewPorcelainArtwork.prepare().risingBird }
    nonisolated static var glidingBird: NSImage? { BrewPorcelainArtwork.prepare().glidingBird }
    nonisolated static func prepareArtwork() { BrewPorcelainArtwork.prepare() }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width, height = geometry.size.height
            let scale = min(1, max(0, patternOpacity))
            ZStack {
                LinearGradient(stops: [
                    .init(color: Color(red: 0.975, green: 0.981, blue: 0.965), location: 0),
                    .init(color: Color(red: 0.947, green: 0.961, blue: 0.945), location: 0.52),
                    .init(color: Color(red: 0.895, green: 0.925, blue: 0.912), location: 1),
                ], startPoint: .topLeading, endPoint: .bottomTrailing)
                if secondaryLevel > 1 {
                    BrewCollectionPainting(name: "ChinesePorcelainRiver").opacity(scale)
                } else if let ornaments = ornaments ?? BrewPorcelainArtwork.ready, secondaryLevel == 1 {
                    if let image = ornaments.risingBird {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                            .frame(width: width * 0.34).opacity(0.36 * scale)
                            .position(x: width * 0.22, y: height * 0.63)
                    }
                    if let image = ornaments.glidingBird {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                            .frame(width: width * 0.32).opacity(0.31 * scale)
                            .position(x: width * 0.77, y: height * 0.29)
                    }
                } else if let ornaments = ornaments ?? BrewPorcelainArtwork.ready {
                    if let image = ornaments.floret {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                            .frame(width: width * (panel ? 0.64 : 0.38))
                            .rotationEffect(.degrees(-12)).opacity(0.52 * scale)
                            .position(x: width * 0.64, y: height * (panel ? 0.65 : 0.57))
                    }
                    if let image = ornaments.flower {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                            .frame(width: width * (panel ? 0.29 : 0.19))
                            .rotationEffect(.degrees(14)).opacity(0.42 * scale)
                            .position(x: width * (panel ? 0.27 : 0.25), y: height * (panel ? 0.22 : 0.26))
                    }
                }

                BrewPorcelainSurfaceTexture(strength: secondaryLevel > 0 ? 0.50 : panel ? 0.65 : 0.42)
            }.frame(width: width, height: height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
            .task {
                guard ornaments == nil else { return }
                if let value = await BrewArtworkQueue.run({ BrewPorcelainArtwork.prepare() }), !Task.isCancelled { ornaments = value }
            }
    }

}

struct BrewPorcelainSurfaceTexture: View {
    var strength: Double = 0.65
    @State private var shown = BrewCeramicCrackle.Shown()
    @State private var generated: CGSize?

    var body: some View {
        GeometryReader { geometry in
            canvas.task(id: geometry.size) {
                let size = geometry.size
                guard size != shown.size, BrewCeramicCrackle.cached(size: size) == nil else { return }
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled else { return }
                _ = await BrewArtworkQueue.run { BrewCeramicCrackle.make(size: size) }
                if !Task.isCancelled { generated = size }
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private var canvas: some View {
        let shown = shown, generated = generated
        return Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            guard size.width > 0, size.height > 0 else { return }
            let power = min(1, max(0, strength))
            _ = generated
            for crack in shown.cracks(for: size) {
                guard let first = crack.points.first, let last = crack.points.last else { continue }
                var path = Path(); path.move(to: first)
                for index in 1 ..< crack.points.count {
                    let point = crack.points[index]
                    let next = crack.points[min(index + 1, crack.points.count - 1)]
                    path.addQuadCurve(to: CGPoint(x: (point.x + next.x) / 2, y: (point.y + next.y) / 2), control: point)
                }
                let color = Color(red: 0.36, green: 0.43, blue: 0.45)
                let tone = crack.tone * power
                var reflection = context
                reflection.translateBy(x: -0.32, y: -0.38)
                reflection.stroke(path, with: .color(.white.opacity(tone * 0.60)),
                    style: StrokeStyle(lineWidth: crack.width * 0.72, lineCap: .round, lineJoin: .round))
                context.stroke(path, with: .linearGradient(
                    Gradient(stops: [.init(color: color.opacity(tone * 0.82), location: 0),
                        .init(color: color.opacity(tone), location: 0.38),
                        .init(color: color.opacity(tone * 0.74), location: 1)]),
                    startPoint: first, endPoint: last),
                    style: StrokeStyle(lineWidth: crack.width, lineCap: .round, lineJoin: .round))
            }

            context.fill(Path(bounds), with: .linearGradient(Gradient(stops: [
                .init(color: .white.opacity(0.13 * power), location: 0),
                .init(color: .clear, location: 0.25),
                .init(color: .clear, location: 0.88),
                .init(color: Color(red: 0.36, green: 0.43, blue: 0.45).opacity(0.035 * power), location: 1),
            ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        }
    }
}

struct BrewCeramicCrack: Equatable {
    var points: [CGPoint]
    var depth: Int
    var width: CGFloat
    var tone: Double
}

enum BrewCeramicCrackle {
    private final class CachedCracks {
        let value: [BrewCeramicCrack]
        init(_ value: [BrewCeramicCrack]) { self.value = value }
    }
    private static let cache: NSCache<NSString, CachedCracks> = {
        let value = NSCache<NSString, CachedCracks>()
        value.countLimit = 24; value.totalCostLimit = 4 * 1024 * 1024
        return value
    }()

    final class Shown {
        private(set) var size: CGSize?
        private var value: [BrewCeramicCrack] = []

        func cracks(for size: CGSize) -> [BrewCeramicCrack] {
            if size != self.size {
                if let cached = BrewCeramicCrackle.cached(size: size) { value = cached; self.size = size }
                else if self.size == nil { value = BrewCeramicCrackle.make(size: size); self.size = size }
            }
            return value
        }
    }

    static func cached(size: CGSize) -> [BrewCeramicCrack]? {
        cache.object(forKey: key(size))?.value
    }

    private static func key(_ size: CGSize) -> NSString {
        "\(Double(size.width).bitPattern):\(Double(size.height).bitPattern)" as NSString
    }

    static func make(size: CGSize) -> [BrewCeramicCrack] {
        let w = size.width, h = size.height, area = size.width * size.height
        guard w.isFinite, h.isFinite, w > 0, h > 0, area.isFinite,
              w <= 32768, h <= 32768 else { return [] }
        let key = key(size)
        if let cached = cache.object(forKey: key) { return cached.value }
        let result = generate(size: size)
        let cost = result.reduce(0) { $0 + $1.points.count * MemoryLayout<CGPoint>.stride + 64 }
        cache.setObject(CachedCracks(result), forKey: key, cost: cost)
        return result
    }

    private static func generate(size: CGSize) -> [BrewCeramicCrack] {
        let w = size.width, h = size.height, area = size.width * size.height
        let bounds = CGRect(origin: .zero, size: size)
        let pitch = max(40, sqrt(area / 160), w / 160, h / 160)
        struct Node: Hashable, Comparable {
            var x: Int; var y: Int
            static func < (a: Self, b: Self) -> Bool { a.x == b.x ? a.y < b.y : a.x < b.x }
            var point: CGPoint { CGPoint(x: CGFloat(x) / 10000, y: CGFloat(y) / 10000) }
        }
        struct Edge {
            var a: CGPoint; var b: CGPoint
            var depth: Int; var width: CGFloat; var tone: Double
            var junctions: [CGPoint] = []
        }
        struct Cell { var polygon: [CGPoint]; var x: Int; var y: Int }
        func noise(_ x: Int, _ y: Int, _ salt: UInt64) -> Double {
            var n = UInt64(bitPattern: Int64(x)) &* 0x9E3779B185EBCA87
            n ^= UInt64(bitPattern: Int64(y)) &* 0xC2B2AE3D27D4EB4F
            n ^= salt; n ^= n >> 30; n &*= 0xBF58476D1CE4E5B9
            n ^= n >> 27; n &*= 0x94D049BB133111EB; n ^= n >> 31
            return Double(n >> 11) / Double(UInt64(1) << 53)
        }
        func node(_ p: CGPoint) -> Node { Node(x: Int((p.x * 10000).rounded()), y: Int((p.y * 10000).rounded())) }
        func key(_ a: CGPoint, _ b: CGPoint) -> String {
            let x = node(a), y = node(b), lo = min(x, y), hi = max(x, y)
            return "\(lo.x),\(lo.y):\(hi.x),\(hi.y)"
        }
        func site(_ x: Int, _ y: Int) -> CGPoint {
            CGPoint(x: (CGFloat(x) + 0.06 + 0.88 * noise(x, y, 11)) * pitch,
                    y: (CGFloat(y) + 0.06 + 0.88 * noise(x, y, 29)) * pitch)
        }
        func stressWeight(_ x: Int, _ y: Int) -> CGFloat {
            (CGFloat(noise(x, y, 41)) - 0.5) * pitch * pitch * 0.7
        }
        func clip(_ polygon: [CGPoint], normal: CGPoint, offset: CGFloat) -> [CGPoint] {
            guard let last = polygon.last else { return [] }
            var result: [CGPoint] = [], a = last
            var da = a.x * normal.x + a.y * normal.y - offset
            for b in polygon {
                let db = b.x * normal.x + b.y * normal.y - offset
                if (da <= 0) != (db <= 0) {
                    let t = da / (da - db)
                    result.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                }
                if db <= 0 { result.append(b) }
                a = b; da = db
            }
            return result
        }
        func polygonArea(_ polygon: [CGPoint]) -> CGFloat {
            guard let last = polygon.last else { return 0 }
            var a = last, sum: CGFloat = 0
            for b in polygon { sum += a.x * b.y - b.x * a.y; a = b }
            return abs(sum) / 2
        }
        func center(_ polygon: [CGPoint]) -> CGPoint {
            let sum = polygon.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
            return CGPoint(x: sum.x / CGFloat(polygon.count), y: sum.y / CGFloat(polygon.count))
        }
        var edges: [String: Edge] = [:], cells: [Cell] = []
        @discardableResult
        func addEdge(_ a: CGPoint, _ b: CGPoint, depth: Int) -> String {
            let na = node(a), nb = node(b), lo = min(na, nb), hi = max(na, nb)
            let name = key(a, b)
            if edges[name] == nil {
                let r = noise(lo.x ^ hi.y, lo.y ^ hi.x, UInt64(depth + 71))
                edges[name] = Edge(a: lo.point, b: hi.point, depth: depth,
                    width: depth == 0 ? 0.57 + 0.24 * r : 0.30 + 0.20 * r,
                    tone: depth == 0 ? 0.39 + 0.14 * r : (depth == 1 ? 0.30 : 0.26) + 0.13 * r)
            }
            return name
        }
        let interest = bounds.insetBy(dx: -6, dy: -6)
        for y in -1 ... Int(ceil(h / pitch)) {
            for x in -1 ... Int(ceil(w / pitch)) {
                let p = site(x, y), r = pitch * 2
                var polygon = [CGPoint(x: p.x - r, y: p.y - r), CGPoint(x: p.x + r, y: p.y - r),
                    CGPoint(x: p.x + r, y: p.y + r), CGPoint(x: p.x - r, y: p.y + r)]
                for dy in -3 ... 3 {
                    for dx in -3 ... 3 where dx != 0 || dy != 0 {
                        let q = site(x + dx, y + dy)
                        polygon = clip(polygon, normal: CGPoint(x: q.x - p.x, y: q.y - p.y),
                            offset: (q.x * q.x + q.y * q.y - p.x * p.x - p.y * p.y
                                + stressWeight(x, y) - stressWeight(x + dx, y + dy)) / 2)
                    }
                }
                guard polygon.count >= 3 else { continue }
                polygon = polygon.map { node($0).point }
                let xs = polygon.map(\.x), ys = polygon.map(\.y)
                let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
                guard box.intersects(interest) else { continue }
                cells.append(Cell(polygon: polygon, x: x, y: y))
                for i in polygon.indices {
                    let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                    if hypot(b.x - a.x, b.y - a.y) > 0.01 { addEdge(a, b, depth: 0) }
                }
            }
        }
        func belongs(_ p: CGPoint, to edge: Edge) -> Bool {
            let dx = edge.b.x - edge.a.x, dy = edge.b.y - edge.a.y, length2 = dx * dx + dy * dy
            guard length2 > 0 else { return false }
            let t = ((p.x - edge.a.x) * dx + (p.y - edge.a.y) * dy) / length2
            return t >= -0.0001 && t <= 1.0001 && abs((p.x - edge.a.x) * dy - (p.y - edge.a.y) * dx) / sqrt(length2) < 0.002
        }
        func divide(_ polygon: [CGPoint], angle: CGFloat, parents: [String], depth: Int, bias: CGFloat) -> ([CGPoint], [CGPoint], String)? {
            let c = center(polygon), normal = CGPoint(x: -sin(angle), y: cos(angle))
            let whole = polygonArea(polygon)
            let offset = c.x * normal.x + c.y * normal.y + sqrt(whole) * bias
            let left = clip(polygon, normal: normal, offset: offset).map { node($0).point }
            let right = clip(polygon, normal: CGPoint(x: -normal.x, y: -normal.y), offset: -offset).map { node($0).point }
            guard left.count >= 3, right.count >= 3,
                  polygonArea(left) > whole * 0.11, polygonArea(right) > whole * 0.11 else { return nil }
            var ends: [CGPoint] = []
            for p in left where abs(p.x * normal.x + p.y * normal.y - offset) < 0.002 {
                if !ends.contains(where: { hypot($0.x - p.x, $0.y - p.y) < 0.002 }) { ends.append(p) }
            }
            guard ends.count == 2,
                  let first = parents.first(where: { edges[$0].map { belongs(ends[0], to: $0) } ?? false }),
                  let last = parents.first(where: { edges[$0].map { belongs(ends[1], to: $0) } ?? false }) else { return nil }
            for (name, point) in [(first, ends[0]), (last, ends[1])] {
                if var edge = edges[name] {
                    edge.junctions.append(point); edges[name] = edge
                }
            }
            return (left, right, addEdge(ends[0], ends[1], depth: depth))
        }

        for cell in cells where noise(cell.x, cell.y, 101) < 0.84 {
            let polygon = cell.polygon
            var parents = polygon.indices.map { key(polygon[$0], polygon[($0 + 1) % polygon.count]) }
            let angle = CGFloat(noise(cell.x, cell.y, 113) * .pi * 2)
            guard let first = divide(polygon, angle: angle, parents: parents, depth: 1,
                bias: CGFloat(noise(cell.x, cell.y, 119) - 0.5) * 0.36) else { continue }
            var pieces = [first.0, first.1]
            parents.append(first.2)
            for depth in 2 ... 3 {
                let chance = depth == 2 ? 0.78 : 0.50
                guard noise(cell.x, cell.y, UInt64(127 + depth)) < chance,
                      let index = pieces.indices.max(by: { polygonArea(pieces[$0]) < polygonArea(pieces[$1]) }) else { break }
                let part = pieces[index], c = center(part)
                var anchor: CGPoint?
                for name in parents.reversed() {
                    guard let old = edges[name], old.depth > 0 else { continue }
                    for i in part.indices {
                        let a = part[i], b = part[(i + 1) % part.count]
                        if belongs(a, to: old), belongs(b, to: old) {
                            let t = CGFloat(0.25 + 0.5 * noise(cell.x, cell.y, UInt64(151 + depth)))
                            anchor = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                            break
                        }
                    }
                    if anchor != nil { break }
                }
                guard let anchor,
                      let next = divide(part, angle: atan2(anchor.y - c.y, anchor.x - c.x), parents: parents,
                        depth: depth, bias: CGFloat(noise(cell.x, cell.y, UInt64(163 + depth)) - 0.5) * 0.28) else { break }
                pieces[index] = next.0; pieces.append(next.1); parents.append(next.2)
            }
        }
        func field(_ p: CGPoint, scale: CGFloat, salt: UInt64) -> CGFloat {
            let x = p.x / scale, y = p.y / scale, ix = Int(floor(x)), iy = Int(floor(y))
            let fx = x - floor(x), fy = y - floor(y), u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
            let a = CGFloat(noise(ix, iy, salt)), b = CGFloat(noise(ix + 1, iy, salt))
            let c = CGFloat(noise(ix, iy + 1, salt)), d = CGFloat(noise(ix + 1, iy + 1, salt))
            return (a + (b - a) * u) * (1 - v) + (c + (d - c) * u) * v - 0.5
        }
        func warped(_ p: CGPoint) -> CGPoint {
            var q = p
            for _ in 0 ..< 4 {
                let dx = field(q, scale: 23, salt: 151) * 11 + field(q, scale: 7.5, salt: 157) * 1.7
                let dy = field(q, scale: 27, salt: 163) * 11 + field(q, scale: 9, salt: 173) * 1.7
                q = CGPoint(x: q.x + dx / 4, y: q.y + dy / 4)
            }
            return q
        }
        func clippedSegment(_ a: CGPoint, _ b: CGPoint) -> (CGPoint, CGPoint)? {
            let dx = b.x - a.x, dy = b.y - a.y
            var lo: CGFloat = 0, hi: CGFloat = 1
            for (p, q) in [(-dx, a.x), (dx, w - a.x), (-dy, a.y), (dy, h - a.y)] {
                if abs(p) < 0.0000001 { if q < 0 { return nil }; continue }
                let t = q / p
                if p < 0 { lo = max(lo, t) } else { hi = min(hi, t) }
                if lo > hi { return nil }
            }
            func point(_ t: CGFloat) -> CGPoint { CGPoint(x: min(w, max(0, a.x + t * dx)), y: min(h, max(0, a.y + t * dy))) }
            return (point(lo), point(hi))
        }
        var result: [BrewCeramicCrack] = [], segments = 0
        func append(_ points: [CGPoint], edge: Edge) {
            guard points.count >= 2, result.count < 1800, segments + points.count - 1 <= 36000 else { return }
            result.append(BrewCeramicCrack(points: points, depth: edge.depth, width: edge.width, tone: edge.tone))
            segments += points.count - 1
        }
        for name in edges.keys.sorted() {
            guard result.count < 1800, let edge = edges[name] else { break }
            let dx = edge.b.x - edge.a.x, dy = edge.b.y - edge.a.y, length2 = dx * dx + dy * dy
            let ordered = ([edge.a] + edge.junctions + [edge.b]).sorted {
                ($0.x - edge.a.x) * dx + ($0.y - edge.a.y) * dy < ($1.x - edge.a.x) * dx + ($1.y - edge.a.y) * dy
            }
            guard length2 > 0 else { continue }
            for (a, b) in zip(ordered, ordered.dropFirst()) {
                let distance = hypot(b.x - a.x, b.y - a.y)
                guard distance > 0.002 else { continue }

                let count = max(1, Int(ceil(distance / max(1.75, pitch / 24))))
                let points = (0 ... count).map { index in
                    let t = CGFloat(index) / CGFloat(count)
                    return warped(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
                }
                var fragment: [CGPoint] = []
                for (p, q) in zip(points, points.dropFirst()) {
                    guard let clipped = clippedSegment(p, q) else { append(fragment, edge: edge); fragment = []; continue }
                    guard hypot(clipped.1.x - clipped.0.x, clipped.1.y - clipped.0.y) > 0.0001 else { continue }
                    if let last = fragment.last, hypot(last.x - clipped.0.x, last.y - clipped.0.y) > 0.0001 {
                        append(fragment, edge: edge); fragment = []
                    }
                    if fragment.isEmpty { fragment.append(clipped.0) }
                    fragment.append(clipped.1)
                }
                append(fragment, edge: edge)
            }
        }
        return result
    }
}
