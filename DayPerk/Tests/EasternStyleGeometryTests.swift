import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct EasternStyleGeometryTests {
    @Test func ceramicCracksStayStableAndInsideTheMaterialBounds() {
        for size in [CGSize(width: 18, height: 18), CGSize(width: 130, height: 32), CGSize(width: 386, height: 112), CGSize(width: 430, height: 700), CGSize(width: 1100, height: 820)] {
            let cracks = BrewCeramicCrackle.make(size: size)
            #expect(!cracks.isEmpty)
            #expect(cracks == BrewCeramicCrackle.make(size: size))
            #expect(cracks.count <= 1800)
            #expect(cracks.reduce(0) { $0 + $1.points.count - 1 } <= 36000)
            #expect(cracks.allSatisfy { crack in
                crack.width > 0 && crack.width < 1 && crack.points.count >= 2 && crack.points.allSatisfy { point in
                    point.x.isFinite && point.y.isFinite && point.x >= 0 && point.y >= 0 && point.x <= size.width && point.y <= size.height
                }
            })
        }
        #expect(BrewCeramicCrackle.make(size: .zero).isEmpty)
        #expect(BrewCeramicCrackle.make(size: CGSize(width: -1, height: 20)).isEmpty)
        #expect(BrewCeramicCrackle.make(size: CGSize(width: CGFloat.infinity, height: 20)).isEmpty)
        #expect(BrewCeramicCrackle.make(size: CGSize(width: CGFloat.nan, height: 20)).isEmpty)
        #expect(BrewCeramicCrackle.make(size: CGSize(width: CGFloat.greatestFiniteMagnitude, height: 2)).isEmpty)
        let large = BrewCeramicCrackle.make(size: CGSize(width: 12000, height: 16000))
        #expect(large.count <= 1800)
        #expect(large.reduce(0) { $0 + $1.points.count - 1 } <= 36000)
    }

    @Test func ceramicCracksKeepVisibleWeightAndConnectedGlazeIslands() {
        for size in [CGSize(width: 386, height: 112), CGSize(width: 386, height: 180), CGSize(width: 430, height: 700), CGSize(width: 720, height: 112), CGSize(width: 1100, height: 820), CGSize(width: 12000, height: 16000)] {
            let cracks = BrewCeramicCrackle.make(size: size)
            #expect(cracks.contains { $0.depth == 0 } && cracks.contains { $0.depth > 0 })
            #expect(cracks.allSatisfy { $0.depth == 0 ? (0.57 ... 0.81).contains($0.width) : (0.30 ... 0.50).contains($0.width) })
            var endpoints: [String: (CGPoint, Int)] = [:]
            var tiles: Set<Int> = []
            for crack in cracks {
                for point in crack.points {
                    tiles.insert(min(3, Int(point.y / size.height * 4)) * 6 + min(5, Int(point.x / size.width * 6)))
                }
                for point in [crack.points[0], crack.points[crack.points.count - 1]] {
                    let key = "\(Int((point.x * 1000).rounded())),\(Int((point.y * 1000).rounded()))"
                    endpoints[key] = (point, (endpoints[key]?.1 ?? 0) + 1)
                }
            }
            let interior = endpoints.values.filter { point, _ in
                point.x > 0.001 && point.y > 0.001 && point.x < size.width - 0.001 && point.y < size.height - 0.001
            }

            #expect(interior.count > 12 && interior.allSatisfy { $0.1 >= 3 })
            #expect(cracks.count - endpoints.count + 1 > 10)
            #expect(tiles.count == 24)
        }
    }

    @Test func ceramicGlazeScaleDoesNotStretchWithCardAspectRatio() {
        var densities: [CGFloat] = []
        for size in [CGSize(width: 386, height: 112), CGSize(width: 386, height: 180), CGSize(width: 720, height: 112), CGSize(width: 1100, height: 224)] {
            let cracks = BrewCeramicCrackle.make(size: size)
            var length: CGFloat = 0, xTravel: CGFloat = 0, yTravel: CGFloat = 0
            for crack in cracks {
                for (a, b) in zip(crack.points, crack.points.dropFirst()) {
                    length += hypot(b.x - a.x, b.y - a.y)
                    xTravel += abs(b.x - a.x); yTravel += abs(b.y - a.y)
                }

                let xs = crack.points.map(\.x), ys = crack.points.map(\.y)
                #expect((xs.max() ?? 0) - (xs.min() ?? 0) < 160)
                #expect((ys.max() ?? 0) - (ys.min() ?? 0) < 160)
            }
            let density = length / (size.width * size.height)
            densities.append(density)
            #expect(density.isFinite && density > 0)
            #expect(xTravel / (xTravel + yTravel) > 0.4 && xTravel / (xTravel + yTravel) < 0.6)
        }
        #expect((densities.max() ?? 0) / (densities.min() ?? 1) < 1.35)
    }

    @Test func ceramicRefinementBranchesTerminateAtExistingNetwork() {
        let size = CGSize(width: 386, height: 180)
        let cracks = BrewCeramicCrackle.make(size: size), branches = cracks.filter { $0.depth >= 2 }
        #expect(branches.contains { $0.depth == 3 })
        for branch in branches {
            for point in [branch.points[0], branch.points[branch.points.count - 1]] {
                if point.x <= 0.001 || point.y <= 0.001 || point.x >= size.width - 0.001 || point.y >= size.height - 0.001 { continue }
                let connected = cracks.filter { other in
                    other != branch && [other.points[0], other.points[other.points.count - 1]].contains {
                        hypot($0.x - point.x, $0.y - point.y) < 0.002
                    }
                }

                #expect(connected.contains { $0.depth < branch.depth }
                    || (connected.contains { $0.depth == branch.depth } && connected.contains { $0.depth > branch.depth }))
            }
        }
    }

    @Test func ceramicGlazeEdgesKeepVisibleBendsAndMultipleRefinementLevels() {
        for size in [CGSize(width: 386, height: 112), CGSize(width: 386, height: 180), CGSize(width: 430, height: 700)] {
            let cracks = BrewCeramicCrackle.make(size: size)
            var eligible = 0, curved = 0
            for crack in cracks where crack.depth == 0 {
                let a = crack.points[0], b = crack.points[crack.points.count - 1]
                let dx = b.x - a.x, dy = b.y - a.y, distance = hypot(dx, dy)
                guard distance > 12 else { continue }
                eligible += 1
                var deviation: CGFloat = 0
                for point in crack.points {
                    deviation = max(deviation, abs((point.x - a.x) * dy - (point.y - a.y) * dx) / distance)
                }
                if deviation > 0.45 { curved += 1 }
            }
            #expect(eligible > 10 && curved > eligible / 3)
            #expect(cracks.contains { $0.depth == 1 } && cracks.contains { $0.depth == 2 } && cracks.contains { $0.depth == 3 })
        }
    }

    @Test func ceramicCracksDoNotCrossWithoutAJunction() {
        let cracks = BrewCeramicCrackle.make(size: CGSize(width: 386, height: 112))
        let segments = cracks.flatMap { Array(zip($0.points, $0.points.dropFirst())) }
        var crossings = 0
        for i in segments.indices {
            let (a, b) = segments[i], rx = b.x - a.x, ry = b.y - a.y
            for j in segments.indices where j > i {
                let (c, d) = segments[j], sx = d.x - c.x, sy = d.y - c.y
                let denominator = rx * sy - ry * sx
                guard abs(denominator) > 0.000001 else { continue }
                let qx = c.x - a.x, qy = c.y - a.y
                let t = (qx * sy - qy * sx) / denominator, u = (qx * ry - qy * rx) / denominator
                if t > 0.0001 && t < 0.9999 && u > 0.0001 && u < 0.9999 { crossings += 1 }
            }
        }
        #expect(crossings == 0)
    }

    @Test func inkKeepsNeutralInkPrimaryAndReservesVermilionForSmallAccents() throws {
        let palette = BrewVisualStyle.ink.palette()
        let ink = try #require(palette.nsColor.usingColorSpace(.sRGB))
        let vermilion = try #require(palette.secondaryNSColor.usingColorSpace(.sRGB))
        let paper = try #require(palette.surfaceNSColor.usingColorSpace(.sRGB))
        #expect(max(ink.redComponent, ink.greenComponent, ink.blueComponent) < 0.2)
        #expect(abs(ink.redComponent - ink.greenComponent) < 0.03)
        #expect(vermilion.redComponent > vermilion.greenComponent * 1.5)
        #expect(paper.redComponent > 0.95 && paper.greenComponent > 0.95 && paper.blueComponent > 0.9)
    }

    @Test func easternContoursPreserveControlCentersAndDrawingBounds() {
        for style in [BrewVisualStyle.ink, .ukiyoe, .porcelain] {
            for size in [CGSize(width: 18, height: 18), CGSize(width: 44, height: 24), CGSize(width: 130, height: 32), CGSize(width: 386, height: 180), CGSize(width: 980, height: 820)] {
                let rect = CGRect(origin: CGPoint(x: 7, y: 11), size: size)
                let path = BrewContour(style: style, radius: 12).path(in: rect)
                #expect(!path.isEmpty)
                #expect(path.contains(CGPoint(x: rect.midX, y: rect.midY)))
                #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
            }
        }
    }
}
