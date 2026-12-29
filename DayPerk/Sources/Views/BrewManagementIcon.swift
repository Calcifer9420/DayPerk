import SwiftUI

enum BrewManagementAction: CaseIterable {
    case edit, reorder, trash, cancel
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
            case .cancel:
                var symbol = context.resolve(Image(systemName: "xmark.circle"))
                symbol.shading = .color(color)
                context.draw(symbol, in: CGRect(x: 3, y: 3, width: 18, height: 18))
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

struct BrewTitleIcon: View {
    enum Kind { case lock(open: Bool), camera(active: Bool), reset }
    let kind: Kind
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var style
    @Environment(\.brewPaletteOverride) private var palette

    var body: some View {
        let skin = (style ?? appearance.style).skin
        let tint = (palette ?? appearance.palette).color
        Canvas { context, size in
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            let stroke = StrokeStyle(lineWidth: skin.iconLineWidth, lineCap: skin.iconGripCap, lineJoin: skin.iconLineJoin)
            let shade = GraphicsContext.Shading.color(tint)
            var detail = Path()
            var outline = Path()
            var filled = skin.solidIcons
            switch kind {
            case .lock(let open):
                var arch = Path()
                let x: CGFloat = open ? 15 : 8
                arch.move(to: CGPoint(x: x, y: 10))
                arch.addLine(to: CGPoint(x: x, y: 7))
                if skin.iconHandle == .stepped {
                    arch.addLine(to: CGPoint(x: x, y: 3))
                    arch.addLine(to: CGPoint(x: x + 8, y: 3))
                    arch.addLine(to: CGPoint(x: x + 8, y: 7))
                } else {
                    arch.addCurve(to: CGPoint(x: x + 8, y: 7), control1: CGPoint(x: x, y: 1), control2: CGPoint(x: x + 8, y: 1))
                }
                if !open { arch.addLine(to: CGPoint(x: 16, y: 10)) }
                context.stroke(arch, with: shade, style: stroke)
                outline = skin.contourPath(in: CGRect(x: 5, y: 10, width: 14, height: 11), radius: 2)
                detail.move(to: CGPoint(x: 12, y: 14))
                detail.addLine(to: CGPoint(x: 12, y: 17))
            case .camera(let active):
                filled = active
                context.fill(skin.contourPath(in: CGRect(x: 8, y: 4, width: 8, height: 3), radius: 1), with: shade)
                outline = skin.contourPath(in: CGRect(x: 2, y: 7, width: 20, height: 13), radius: 2.5)
                detail.addEllipse(in: CGRect(x: 8.5, y: 10, width: 7, height: 7))
            case .reset:
                filled = false
                detail.addArc(center: CGPoint(x: 12, y: 13), radius: 8, startAngle: .degrees(-90), endAngle: .degrees(160), clockwise: false)
                detail.move(to: CGPoint(x: 15, y: 2))
                detail.addLine(to: CGPoint(x: 11, y: 5))
                detail.addLine(to: CGPoint(x: 15, y: 9))
            }
            if filled {
                context.fill(outline, with: shade)
                context.blendMode = .destinationOut
            } else {
                context.stroke(outline, with: shade, style: stroke)
            }
            context.stroke(detail, with: shade, style: stroke)
        }.frame(width: 20, height: 20)
    }
}

extension View {
    func brewTitleActionSize() -> some View {
        frame(minWidth: 36, minHeight: 30)
    }
}

struct BrewTitleSpacer: View {
    var body: some View {
        BrewTitleIcon(kind: .reset).brewTitleActionSize()
            .hidden().frame(maxWidth: .infinity).accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct BrewTitleActionStyle: ButtonStyle {
    @State private var hovered = false
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var palette
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle((palette ?? appearance.palette).color)
            .brewTitleActionSize()
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.55 : 1) : 0.42)
            .scaleEffect(hovered && enabled ? 1.06 : 1)
            .onHover { hovered = $0 }
    }
}

struct BrewManagementButton: View {
    let action: BrewManagementAction
    let perform: () -> Void

    var body: some View {
        Button(role: action == .trash ? .destructive : nil, action: perform) {
            BrewManagementIcon(action: action).frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension ConfirmDeleteButton where Label == BrewManagementIcon {
    init(_ title: String = L10n.text("ui.remove.c3812fc4"), message: String? = nil, action: @escaping () -> Void) {
        self.init(title, message: message, action: action) { BrewManagementIcon(action: .trash) }
    }
}
