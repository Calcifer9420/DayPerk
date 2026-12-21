import SwiftUI

enum BrewManagementAction: CaseIterable {
    case edit, reorder, trash
}

struct BrewManagementIcon: View {
    var action: BrewManagementAction
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride

    var body: some View {
        let skin = (styleOverride ?? appearance.style).skin
        let palette = paletteOverride ?? appearance.palette
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            let color: Color = action == .trash ? .red : palette.color
            switch action {
            case .edit: pencil(in: context, skin: skin, color: color)
            case .reorder: grip(in: context, skin: skin, color: color)
            case .trash: trash(in: context, skin: skin, color: color)
            }
        }.frame(width: 22, height: 22).accessibilityHidden(true)
    }

    private func grip(in context: GraphicsContext, skin: any BrewSkin, color: Color) {
        for index in 0 ..< 3 {
            let y = 6.5 + CGFloat(index) * 5.5
            if skin.iconStroke == .brush {
                let path = Path { p in
                    p.move(to: CGPoint(x: 3, y: y - 0.6))
                    p.addQuadCurve(to: CGPoint(x: 21, y: y - 0.3), control: CGPoint(x: 11, y: y - 1.2))
                    p.addLine(to: CGPoint(x: 19.7, y: y + 0.9))
                    p.addQuadCurve(to: CGPoint(x: 3.8, y: y + 0.8), control: CGPoint(x: 10, y: y + 1.2))
                    p.closeSubpath()
                }
                context.fill(path, with: .color(color))
            } else if skin.iconStroke == .painted {
                let path = Path { p in
                    p.move(to: CGPoint(x: 3.5, y: y))
                    p.addCurve(to: CGPoint(x: 20.5, y: y), control1: CGPoint(x: 8, y: y - 0.7), control2: CGPoint(x: 16, y: y + 0.7))
                }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.1, lineCap: .round))
            } else {
                let path = Path { p in p.move(to: CGPoint(x: 3.5, y: y)); p.addLine(to: CGPoint(x: 20.5, y: y)) }
                context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: skin.iconGripWidth,
                    lineCap: skin.iconGripCap))
            }
        }
    }

    private func pencil(in context: GraphicsContext, skin: any BrewSkin, color: Color) {
        var drawing = context
        drawing.translateBy(x: 12, y: 12)
        drawing.rotate(by: .degrees(43))
        drawing.translateBy(x: -12, y: -12)
        let body = skin.contourPath(in: CGRect(x: 9, y: 2.5, width: 6, height: 13), radius: 1.1)
        if skin.solidIcons { drawing.fill(body, with: .color(color)) }
        else { drawing.stroke(body, with: .color(color), style: StrokeStyle(lineWidth: skin.iconLineWidth, lineJoin: skin.iconLineJoin)) }
        var tip = Path()
        tip.move(to: CGPoint(x: 9, y: 15.5)); tip.addLine(to: CGPoint(x: 12, y: 21.5))
        tip.addLine(to: CGPoint(x: 15, y: 15.5))
        drawing.stroke(tip, with: .color(color), style: StrokeStyle(lineWidth: skin.iconLineWidth, lineCap: .round, lineJoin: .round))
        let lead = Path { p in
            p.move(to: CGPoint(x: 10.8, y: 19)); p.addLine(to: CGPoint(x: 12, y: 21.5))
            p.addLine(to: CGPoint(x: 13.2, y: 19)); p.closeSubpath()
        }
        drawing.fill(lead, with: .color(color))
        let seam = Path { p in p.move(to: CGPoint(x: 9, y: 6)); p.addLine(to: CGPoint(x: 15, y: 6)) }
        drawing.stroke(seam, with: .color(color), lineWidth: skin.iconLineWidth * 0.7)
        if skin.iconAccent == .grain {
            let grain = Path { p in p.move(to: CGPoint(x: 11.2, y: 7.5)); p.addQuadCurve(to: CGPoint(x: 11.7, y: 14), control: CGPoint(x: 10.9, y: 10.5)) }
            drawing.stroke(grain, with: .color(color.opacity(0.55)), lineWidth: 0.6)
        } else if skin.iconAccent == .facet {
            let facet = Path { p in
                p.move(to: CGPoint(x: 12, y: 6.5)); p.addLine(to: CGPoint(x: 14.5, y: 6.5))
                p.addLine(to: CGPoint(x: 14.5, y: 14.5)); p.addLine(to: CGPoint(x: 12, y: 12)); p.closeSubpath()
            }
            drawing.fill(facet, with: .color(color.opacity(0.35)))
        } else if skin.iconAccent == .inlay {
            let line = Path { p in p.move(to: CGPoint(x: 12, y: 8)); p.addLine(to: CGPoint(x: 12, y: 13.5)) }
            drawing.stroke(line, with: .color(color.opacity(0.8)), lineWidth: 0.65)
        }
    }

    private func trash(in context: GraphicsContext, skin: any BrewSkin, color: Color) {
        let body: Path
        if skin.iconStroke == .brush {
            body = Path { p in
                p.move(to: CGPoint(x: 5.5, y: 8.2)); p.addQuadCurve(to: CGPoint(x: 7.1, y: 20.2), control: CGPoint(x: 5.8, y: 15))
                p.addQuadCurve(to: CGPoint(x: 16.9, y: 20.2), control: CGPoint(x: 12, y: 21.2))
                p.addQuadCurve(to: CGPoint(x: 18.5, y: 8.2), control: CGPoint(x: 18.1, y: 15))
            }
        } else {
            body = skin.contourPath(in: CGRect(x: 5.8, y: 8, width: 12.4, height: 13), radius: skin.iconTrashRadius)
        }
        if skin.solidIcons { context.fill(body, with: .color(color)) }
        else { context.stroke(body, with: .color(color), style: StrokeStyle(lineWidth: skin.iconLineWidth, lineCap: .round, lineJoin: skin.iconLineJoin)) }
        let lid = skin.contourPath(in: CGRect(x: 3.2, y: 5.4, width: 17.6, height: 1.8), radius: 0.8)
        context.fill(lid, with: .color(color))
        var handle = Path()
        handle.move(to: CGPoint(x: 8.5, y: 5.3))
        if skin.iconHandle == .arch {
            handle.addQuadCurve(to: CGPoint(x: 12, y: 1.8), control: CGPoint(x: 8.5, y: 3.6))
            handle.addQuadCurve(to: CGPoint(x: 15.5, y: 5.3), control: CGPoint(x: 15.5, y: 3.6))
        } else if skin.iconHandle == .stepped {
            handle.addLine(to: CGPoint(x: 8.5, y: 3.2)); handle.addLine(to: CGPoint(x: 10, y: 3.2))
            handle.addLine(to: CGPoint(x: 10, y: 2)); handle.addLine(to: CGPoint(x: 14, y: 2))
            handle.addLine(to: CGPoint(x: 14, y: 3.2)); handle.addLine(to: CGPoint(x: 15.5, y: 3.2)); handle.addLine(to: CGPoint(x: 15.5, y: 5.3))
        } else {
            handle.addQuadCurve(to: CGPoint(x: 10, y: 2.5), control: CGPoint(x: 8.5, y: 2.5))
            handle.addLine(to: CGPoint(x: 14, y: 2.5)); handle.addQuadCurve(to: CGPoint(x: 15.5, y: 5.3), control: CGPoint(x: 15.5, y: 2.5))
        }
        context.stroke(handle, with: .color(color), style: StrokeStyle(lineWidth: skin.iconLineWidth, lineCap: .round, lineJoin: skin.iconLineJoin))
        var slots = context
        if skin.solidIcons { slots.blendMode = .destinationOut }
        for x in [9.7, 14.3] {
            let line = Path { p in
                p.move(to: CGPoint(x: x, y: 10.5))
                if skin.iconCurvedSlots {
                    p.addQuadCurve(to: CGPoint(x: x + (x < 12 ? 0.4 : -0.4), y: 18), control: CGPoint(x: x - 0.4, y: 14))
                } else { p.addLine(to: CGPoint(x: x, y: 18)) }
            }
            slots.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: skin.solidIcons ? 1.4 : 0.9, lineCap: .round))
        }
        if skin.iconAccent == .facet {
            let facet = Path { p in
                p.move(to: CGPoint(x: 16, y: 9)); p.addLine(to: CGPoint(x: 17.4, y: 9))
                p.addLine(to: CGPoint(x: 17.4, y: 18.5)); p.addLine(to: CGPoint(x: 15.8, y: 20)); p.closeSubpath()
            }
            context.fill(facet, with: .color(color.opacity(0.4)))
        } else if skin.iconAccent == .rivets {
            for x in [7.5, 16.5] { context.fill(Path(ellipseIn: CGRect(x: x - 0.5, y: 18.5, width: 1, height: 1)), with: .color(color)) }
        }
    }
}
