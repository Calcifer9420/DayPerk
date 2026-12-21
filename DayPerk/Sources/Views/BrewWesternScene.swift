import SwiftUI

enum WesternArtwork: String, CaseIterable {
    case frontierTown = "WesternFrontierTown"
    case desertTrail = "WesternDesertTrail"
    case showdown = "WesternShowdown"
}

struct BrewWesternScene: View {
    var artwork: WesternArtwork = .frontierTown
    var tone = BrewArtworkTone.original

    var body: some View {
        BrewCollectionPainting(name: artwork.rawValue, tone: tone,
            crop: BackgroundCrop())
    }
}

struct BrewWesternControlShape: Shape {
    var radius: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let c = min(max(2, radius * 0.65), 6, rect.width / 6, rect.height / 4)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + c))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + c))
        p.closeSubpath()
        return p
    }
}

struct BrewWesternWindowShape: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let c = min(10, rect.width / 14, rect.height / 14)
        let rise = min(5, rect.height / 30)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + c, y: rect.minY + rise))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.25, y: rect.minY + rise))
        p.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.75, y: rect.minY + rise),
            control: CGPoint(x: rect.midX, y: rect.minY - rise))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.minY + rise))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rise + c),
            control: CGPoint(x: rect.maxX - c, y: rect.minY + rise + c))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rise + c))
        p.addQuadCurve(to: CGPoint(x: rect.minX + c, y: rect.minY + rise),
            control: CGPoint(x: rect.minX + c, y: rect.minY + rise + c))
        p.closeSubpath()
        return p
    }
}

enum BrewWesternOrnaments {
    static func surface(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        guard size.width >= 42, size.height >= 30 else { return }
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
        let edge = BrewWesternControlShape(radius: 6).path(in: rect)
        context.stroke(edge, with: .color(p.secondary.opacity(0.25)),
            style: StrokeStyle(lineWidth: 0.7, dash: [2.2, 3.4]))
    }

    static func trim(context: GraphicsContext, size: CGSize, palette p: BrewPalette) {
        guard size.width >= 72, size.height >= 60 else { return }
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
        let outline = BrewWesternWindowShape().path(in: rect)
        context.stroke(outline, with: .color(p.secondary.opacity(0.62)), lineWidth: 1)
        let inner = BrewWesternWindowShape().path(in: rect.insetBy(dx: 4, dy: 4))
        context.stroke(inner, with: .color(p.secondary.opacity(0.36)),
            style: StrokeStyle(lineWidth: 0.7, dash: [2.5, 3.5]))
        for y in [CGFloat(21), size.height - 21] {
            for x in [CGFloat(10), size.width - 10] {
                let stud = CGRect(x: x - 1.9, y: y - 1.9, width: 3.8, height: 3.8)
                context.fill(Path(ellipseIn: stud), with: .color(p.secondary.opacity(0.80)))
                context.stroke(Path(ellipseIn: stud.insetBy(dx: 0.6, dy: 0.6)),
                    with: .color(p.surface.opacity(0.72)), lineWidth: 0.5)
            }
        }
    }
}
