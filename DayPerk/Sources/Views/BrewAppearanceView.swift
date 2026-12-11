import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BrewButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        BrewButtonBody(configuration: configuration, prominent: prominent)
    }
}

enum BrewButtonInteraction {
    case normal, hovered, pressed
}

private struct BrewButtonInteractionKey: EnvironmentKey {
    static let defaultValue: BrewButtonInteraction? = nil
}

extension EnvironmentValues {
    var brewButtonInteractionOverride: BrewButtonInteraction? {
        get { self[BrewButtonInteractionKey.self] }
        set { self[BrewButtonInteractionKey.self] = newValue }
    }
}

private struct BrewButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.brewButtonInteractionOverride) private var interaction
    @Environment(\.rewardGoalStatusColor) private var statusColor
    @State private var hovered = false
    @State private var pointer: CGPoint?
    @State private var controlBounds = CGSize(width: 44, height: 30)
    @State private var click: BrewButtonClick?

    var body: some View {
        let pressed = enabled && (interaction == .pressed || configuration.isPressed)
        let isHovered = enabled && (interaction == .hovered || hovered)
        let compact = controlSize == .small || controlSize == .mini
        let style = styleOverride ?? appearance.style
        let basePalette = paletteOverride ?? appearance.palette
        let palette = statusColor.map {
            BrewPalette(accent: NSColor($0), canvas: basePalette.canvasNSColor, surface: basePalette.surfaceNSColor,
                sidebar: basePalette.sidebarNSColor, secondary: NSColor($0), dark: basePalette.isDark)
        } ?? basePalette
        let shape = BrewContour(style: style)
        let artworkControl = ![.custom, .cyberpunk, .gothic].contains(style)
        configuration.label.font(.system(size: compact ? 12 : 13, weight: .medium, design: style.fontDesign))
            .foregroundStyle(configuration.role == .destructive ? palette.danger : prominent ? palette.onAccent : style == .bauhaus ? palette.secondary : artworkControl ? Color.primary : palette.color)
            .frame(minHeight: compact ? 16 : nil)
            .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 6 : 7)
            .background {
                if style.hasOffsetShadow {
                    shape.fill(palette.color.opacity(pressed ? 0.1 : 0.25))
                        .offset(x: pressed ? 1 : isHovered ? 3 : 2, y: pressed ? 1 : isHovered ? 3 : 2)
                }
                if style == .ink && !prominent {
                    shape.fill(palette.color.opacity(0.10))
                } else {
                    shape.fill(prominent ? palette.color : palette.fieldColor.opacity(artworkControl && !reduceTransparency ? style == .bauhaus || style == .cubism ? 0.96 : style == .anime ? 0.30 : [.western, .porcelain].contains(style) ? 0.38 : palette.fieldOpacity : 1))
                }
                if style == .cubism {
                    Canvas { context, size in
                        BrewArchitecturalOrnaments.surface(style, in: context, size: size, palette: palette)
                    }.clipShape(shape)
                }
                if style == .ink {
                    BrewInkWash(palette: palette, darkFill: prominent).clipShape(shape)
                    shape.fill((prominent ? Color.white : palette.color).opacity(pressed ? 0.12 : isHovered ? 0.06 : 0))
                } else {
                    shape.fill((prominent ? palette.onAccent : style == .bauhaus ? palette.secondary : palette.color)
                        .opacity(style == .porcelain ? pressed ? 0.065 : isHovered ? 0.035 : 0.015
                            : prominent ? pressed ? 0.14 : isHovered ? 0.075 : 0 : pressed ? 0.24 : isHovered ? 0.17 : style == .bauhaus ? 0.025 : 0.08))
                    if style == .porcelain {
                        shape.fill(LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    if style == .gothic {
                        shape.fill(LinearGradient(colors: [.white.opacity(0.13), palette.secondary.opacity(0.07), .clear], startPoint: .top, endPoint: .bottom))
                    }
                }
                if let click {
                    TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { time in
                        BrewButtonClickFeedback(style: style, palette: palette, origin: click.origin,
                            progress: reduceMotion ? 0.65 : time.date.timeIntervalSince(click.started) / 0.62,
                            reducedMotion: reduceMotion).clipShape(shape)
                    }
                    .task(id: click.id) {
                        try? await Task.sleep(for: .milliseconds(reduceMotion ? 160 : 660))
                        if self.click?.id == click.id { self.click = nil }
                    }
                }
            }
            .overlay {
                BrewButtonInteractionAccent(style: style, palette: palette,
                    active: isHovered || pressed, pressed: pressed, prominent: prominent).clipShape(shape)
                if style != .ink {
                    shape.stroke((style == .bauhaus ? palette.secondary : palette.color).opacity(prominent ? 0.6 : isHovered ? (style == .bauhaus ? 0.85 : 0.65) : style == .bauhaus ? 0.75 : 0.3), lineWidth: style.borderWidth)
                }
                if [.artDeco, .western, .gothic, .persian].contains(style) {
                    shape.stroke((prominent ? palette.onAccent : palette.color).opacity(0.4), lineWidth: 0.6).padding(3)
                }
                if style == .porcelain {
                    shape.stroke(LinearGradient(stops: [
                        .init(color: .white.opacity(prominent ? 0.35 : 0.90), location: 0),
                        .init(color: .clear, location: 0.28),
                        .init(color: .clear, location: 0.72),
                        .init(color: palette.color.opacity(0.18), location: 1),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1).padding(0.5)
                }
                if style == .gothic { BrewGothicTracery(color: prominent ? palette.onAccent : palette.color) }
            }
            .shadow(color: style == .cyberpunk && isHovered ? palette.color.opacity(0.3) : .clear, radius: 5)
            .shadow(color: style == .porcelain && (isHovered || pressed) ? palette.color.opacity(pressed ? 0.08 : 0.13) : .clear,
                radius: pressed ? 0.7 : 2, x: 0, y: pressed ? 0.3 : 1)
            .scaleEffect(style == .anime && !reduceMotion ? pressed ? 0.98 : isHovered ? 1.025 : 1 : 1)
            .contentShape(shape).opacity(enabled ? 1 : 0.4)
            .onHover { hovered = $0 && enabled }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { controlBounds = $0 }
            .onContinuousHover { phase in
                guard enabled && [.ink, .porcelain, .cyberpunk].contains(style) else { pointer = nil; return }
                switch phase {
                case let .active(location): pointer = location
                case .ended: pointer = nil
                }
            }
            .onChange(of: pressed) { _, down in
                guard down, enabled, [.ink, .porcelain, .cyberpunk].contains(style) else { return }
                click = BrewButtonClick(origin: pointer ?? CGPoint(x: controlBounds.width / 2, y: controlBounds.height / 2), started: Date())
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: pressed)
    }
}

struct BrewTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View { BrewTextFieldBody(field: configuration) }
}

extension BrewPalette {
    var fieldColor: Color {
        Color(nsColor: surfaceNSColor.blended(withFraction: 0.035, of: nsColor) ?? surfaceNSColor)
    }
    var fieldOpacity: Double { isDark ? 0.78 : 0.58 }
}

struct BrewFieldSurface: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    var focused = false
    var hovered = false
    var body: some View {
        let palette = paletteOverride ?? appearance.palette, style = styleOverride ?? appearance.style
        let focused = focused && enabled, hovered = hovered && enabled
        let shape = BrewFormFieldShape(style: style)
        shape.fill(palette.fieldColor.opacity(style == .custom || reduceTransparency ? 1 : style == .ink ? 0.92 : style == .bauhaus || style == .cubism ? 0.96 : min(1, (style == .anime ? 0.30 : [.western, .porcelain].contains(style) ? 0.38 : palette.fieldOpacity) + (focused ? 0.12 : 0))))
            .overlay {
                if style == .cubism {
                    Canvas { context, size in
                        BrewArchitecturalOrnaments.surface(style, in: context, size: size, palette: palette)
                    }.opacity(0.65).clipShape(shape)
                }
            }
            .overlay(BrewMaterialTexture(style: style, palette: palette, strength: style == .postImpressionism ? 0 : 0.18).clipShape(shape))
            .overlay(shape.stroke((style == .bauhaus ? palette.secondary : palette.color).opacity(focused ? (style == .bauhaus ? 0.90 : 0.80) : hovered ? (style == .ink ? 0.76 : 0.48) : style == .bauhaus ? 0.55 : style == .ink ? 0.66 : 0.23), lineWidth: focused ? 1.5 : style == .ink ? 1.1 : 0.65))
            .overlay(BrewFormFieldAccent(style: style, palette: palette, active: focused || hovered).clipShape(shape))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewScheduleRowSurface: View {
    var field = false

    var body: some View { Color.clear }
}

struct BrewMenuPicker<Value: Hashable, Options: View, Label: View>: View {
    @Binding var selection: Value
    var options: Options
    var label: Label
    private var showsLabel = true

    init(_ title: String, selection: Binding<Value>, @ViewBuilder content: () -> Options) where Label == Text {
        _selection = selection; options = content(); label = Text(title)
    }

    init(selection: Binding<Value>, @ViewBuilder content: () -> Options, @ViewBuilder label: () -> Label) {
        _selection = selection; options = content(); self.label = label()
    }

    func labelsHidden() -> Self {
        var copy = self; copy.showsLabel = false; return copy
    }

    var body: some View {
        HStack(spacing: 12) {
            if showsLabel { label; Spacer(minLength: 12) }
            Picker(selection: $selection) { options } label: { label }
                .pickerStyle(.menu).labelsHidden().buttonStyle(.plain).menuIndicator(.visible)
                .tint(.primary).foregroundStyle(.primary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(BrewFieldSurface()).brewMenuTheme()
        }
    }
}

private struct BrewTextFieldBody<Label: View>: View {
    let field: TextField<Label>
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    var body: some View {
        field.textFieldStyle(.plain).focused($focused).foregroundStyle(.primary)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(BrewFieldSurface(focused: focused, hovered: hovered))
            .opacity(enabled ? 1 : 0.5)
            .onHover { hovered = $0 && enabled }
    }
}

struct BrewToggleStyle: ToggleStyle {
    var checkbox = false
    var showsLabel = true
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false
    @State private var pointer: CGPoint?
    @State private var rowSize = CGSize(width: 44, height: 24)

    func makeBody(configuration: Configuration) -> some View {
        let style = styleOverride ?? appearance.style, palette = paletteOverride ?? appearance.palette
        Button { configuration.isOn.toggle() } label: {
            BrewToggleRow(progress: configuration.isOn ? 1 : 0, style: style, palette: palette,
                checkbox: checkbox, showsLabel: showsLabel, hovered: hovered, enabled: enabled, label: configuration.label)
                .environment(\.brewTogglePointer, pointer)
        }.buttonStyle(BrewToggleButtonStyle(style: style, palette: palette, checkbox: checkbox))
            .opacity(enabled ? 1 : 0.4)
            .onHover { hovered = $0 && enabled }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { rowSize = $0 }
            .onContinuousHover { phase in
                guard style == .ink, !checkbox, enabled else { pointer = nil; return }
                switch phase {
                case let .active(location):
                    let point = CGPoint(x: location.x - rowSize.width + 44, y: location.y - (rowSize.height - 24) / 2)
                    pointer = CGRect(x: 0, y: 0, width: 44, height: 24).contains(point) ? point : nil
                case .ended:
                    pointer = nil
                }
            }
            .accessibilityValue(configuration.isOn ? L10n.text("ui.on.8da97ddd") : L10n.text("ui.off.3fd47edc"))
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

struct BrewToggleRow<Label: View>: View {
    var progress: Double
    var style: BrewVisualStyle
    var palette: BrewPalette
    var checkbox = false
    var showsLabel = true
    var hovered = false
    var enabled = true
    var label: Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            if checkbox {
                indicator
                if showsLabel { label.transaction { $0.animation = nil }.transition(.identity) }
            } else {
                if showsLabel {
                    label.transaction { $0.animation = nil }.transition(.identity)
                    Spacer(minLength: 12)
                }
                indicator
            }
        }.contentShape(Rectangle())
    }

    @ViewBuilder private var indicator: some View {
        if checkbox && progress > 0 && progress < 1 {
            BrewToggleIndicator(progress: progress, style: style, palette: palette,
                checkbox: true, hovered: hovered, enabled: enabled)
        } else if checkbox {
            BrewCheckboxIndicator(checked: progress >= 0.5, style: style, palette: palette, hovered: hovered, enabled: enabled)
        } else {
            BrewToggleIndicator(progress: progress, style: style, palette: palette,
                hovered: hovered, enabled: enabled)
                .animation(reduceMotion || style == .ink ? nil : .easeOut(duration: style == .porcelain ? 0.38 : style == .custom || style == .cyberpunk ? 0.16 : 0.28), value: progress)
        }
    }
}

private struct BrewCheckboxIndicator: View {
    let checked: Bool
    let style: BrewVisualStyle
    let palette: BrewPalette
    var hovered = false
    var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.brewTogglePressed) private var pressed
    @State private var motion: BrewCheckboxMotion

    init(checked: Bool, style: BrewVisualStyle, palette: BrewPalette, hovered: Bool, enabled: Bool) {
        self.checked = checked; self.style = style; self.palette = palette
        self.hovered = hovered; self.enabled = enabled
        _motion = State(initialValue: BrewCheckboxMotion(checked: checked))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: motion.started == nil || reduceMotion)) { timeline in
            let frame = motion.frame(at: timeline.date)
            artwork(progress: reduceMotion ? checked ? 1 : 0 : frame.progress,
                opacity: reduceMotion ? checked ? 1 : 0 : frame.opacity)
                .onChange(of: frame.finished) { _, finished in
                    if finished { motion = BrewCheckboxMotion(checked: checked) }
                }
        }
        .onChange(of: checked) { _, value in
            withTransaction(Transaction(animation: nil)) {
                motion = reduceMotion ? BrewCheckboxMotion(checked: value) : motion.toggling(to: value, at: Date())
            }
        }
        .onChange(of: reduceMotion) { _, value in
            if value { motion = BrewCheckboxMotion(checked: checked) }
        }
    }

    private func artwork(progress: Double, opacity: Double) -> some View {
        BrewCheckboxArtwork(style: style, palette: palette, progress: progress,
            hovered: enabled && hovered, pressed: enabled && pressed, selectionOpacity: opacity)
            .transaction { $0.animation = nil; $0.disablesAnimations = true }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct BrewCheckboxMotion {
    var checked: Bool
    var started: Date?
    var initialProgress: Double
    var initialOpacity: Double

    init(checked: Bool) {
        self.checked = checked; initialProgress = checked ? 1 : 0; initialOpacity = initialProgress
    }

    func frame(at date: Date) -> (progress: Double, opacity: Double, finished: Bool) {
        guard let started else { return (initialProgress, initialOpacity, true) }
        let duration = checked ? 0.38 : 0.16
        let elapsed = min(1, max(0, date.timeIntervalSince(started) / duration))
        let eased = checked ? elapsed * elapsed * (3 - 2 * elapsed) : 1 - pow(1 - elapsed, 3)
        let appearing = min(1, max(0, date.timeIntervalSince(started) / 0.09))
        return (checked ? initialProgress + (1 - initialProgress) * eased : initialProgress,
            checked ? initialOpacity + (1 - initialOpacity) * appearing : initialOpacity * (1 - eased), elapsed >= 1)
    }

    func toggling(to value: Bool, at date: Date) -> Self {
        let presented = frame(at: date)
        var next = Self(checked: value)
        next.started = date; next.initialProgress = presented.progress; next.initialOpacity = presented.opacity
        return next
    }
}

struct BrewToggleIndicator: View, Animatable {
    var progress: Double
    var style: BrewVisualStyle
    var palette: BrewPalette
    var checkbox = false
    var hovered = false
    var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.brewTogglePressed) private var pressed
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    private var phase: Double { min(1, max(0, progress)) }
    private var thumbFrame: CGRect {
        style == .cyberpunk ? BrewCyberToggleGeometry.thumbFrame(progress: phase)
            : CGRect(x: 3 + 20 * phase, y: 3, width: 18, height: 18)
    }

    var body: some View {
        Group {
            if checkbox { checkmark.frame(width: 17, height: 17) }
            else if style != .custom && style != .cyberpunk {
                BrewCraftToggle(style: style, progress: phase, palette: palette, hovered: hovered, enabled: enabled, pressed: pressed)
            } else {
                ZStack(alignment: .topLeading) {
                    track
                    thumb.frame(width: thumbFrame.width, height: thumbFrame.height)
                        .offset(x: thumbFrame.minX, y: thumbFrame.minY)
                }.frame(width: 44, height: 24)
                    .overlay {
                        if style == .cyberpunk {
                            ZStack {
                                BrewContour(style: style, radius: 12)
                                    .stroke(palette.color.opacity(enabled ? hovered ? 0.9 : 0.35 + phase * 0.2 : 0), lineWidth: hovered ? 1.2 : 0.7)
                                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
                                BrewCyberToggleDecoration(palette: palette)
                                BrewContour(style: style, radius: 12)
                                    .stroke(palette.color.opacity(enabled && pressed ? 0.95 : 0), lineWidth: 1.4)
                            }
                        }
                    }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private var checkmark: some View {
        BrewCheckboxArtwork(style: style, palette: palette, progress: phase,
            hovered: enabled && hovered, pressed: enabled && pressed)
    }

    @ViewBuilder private var track: some View {
        BrewContour(style: style, radius: 12).fill(mix(palette.muted, palette.color))
            .overlay(BrewContour(style: style, radius: 12).stroke(palette.color.opacity(0.35), lineWidth: style == .custom ? 0 : style.borderWidth))
    }

    @ViewBuilder private var thumb: some View {
        BrewContour(style: style, radius: 10).fill(style == .custom ? .white : mix(palette.surface, palette.onAccent))
    }

    private func mix(_ from: Color, _ to: Color) -> Color {
        Color(nsColor: NSColor(from).blended(withFraction: phase, of: NSColor(to)) ?? NSColor(to))
    }
}

enum BrewCyberToggleGeometry {
    static var decorationStroke: StrokeStyle { StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round) }
    static func thumbFrame(progress: Double) -> CGRect {
        CGRect(x: 3 + 20 * min(1, max(0, progress)), y: 5, width: 18, height: 14)
    }

    static var cyanLine: Path {
        Path { path in
            path.move(to: CGPoint(x: 6, y: 6))
            path.addLine(to: CGPoint(x: 10, y: 2))
            path.addLine(to: CGPoint(x: 28, y: 2))
        }
    }

    static var pinkLine: Path {
        Path { path in
            path.move(to: CGPoint(x: 21, y: 22))
            path.addLine(to: CGPoint(x: 32, y: 22))
            path.addLine(to: CGPoint(x: 35, y: 21))
        }
    }
}

private struct BrewCyberToggleDecoration: View {
    var palette: BrewPalette

    var body: some View {
        ZStack {
            line(BrewCyberToggleGeometry.cyanLine, color: palette.color)
            line(BrewCyberToggleGeometry.pinkLine, color: palette.secondary)
        }.frame(width: 44, height: 24)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func line(_ path: Path, color: Color) -> some View {
        path.stroke(palette.onAccent.opacity(0.85), style: BrewCyberToggleGeometry.decorationStroke)
            .overlay(path.stroke(color, style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round)))
    }
}

private struct BrewToggleButtonStyle: ButtonStyle {
    var style: BrewVisualStyle
    var palette: BrewPalette
    var checkbox: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.environment(\.brewTogglePressed, configuration.isPressed)
    }
}

struct CroppedBackgroundImage: View {
    let image: NSImage
    let crop: BackgroundCrop
    var body: some View {
        GeometryReader { geometry in
            let frame = crop.imageFrame(image: image.size, viewport: geometry.size)
            Image(nsImage: image).resizable().interpolation(.high)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
        }.clipped().accessibilityHidden(true)
    }
}

private struct BrewBackgroundKey: Equatable {
    var style: BrewVisualStyle
    var panel: Bool
    var artwork: PostImpressionistArtwork?
    var theme: BrewTheme?
    var background: BackgroundPreferences?
    var image: ObjectIdentifier?
}

private struct BrewBackgroundFrame: Identifiable {
    let id = UUID()
    let key: BrewBackgroundKey
    let content: AnyView
}

struct BrewBackground: View {
    @ObservedObject var appearance: AppearanceSettings
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frames: [BrewBackgroundFrame] = []
    var panel = false
    var artwork: PostImpressionistArtwork? = nil
    var body: some View {
        let style = styleOverride ?? appearance.style
        let palette = paletteOverride ?? style.palette(custom: appearance.theme)
        let custom = styleOverride == nil && style == .custom
        let key = BrewBackgroundKey(style: style, panel: panel, artwork: artwork, theme: custom ? appearance.theme : nil,
            background: custom ? appearance.background : nil,
            image: custom ? appearance.backgroundImage.map(ObjectIdentifier.init) : nil)
        ZStack {
            palette.canvas
            if frames.isEmpty { completeBackground(style: style, palette: palette) }
            ForEach(frames) { frame in frame.content.transition(.opacity) }
        }.ignoresSafeArea().allowsHitTesting(false)
            .onAppear { replaceBackground(key: key, palette: palette, animated: false) }
            .onChange(of: key) { _, value in replaceBackground(key: value, palette: palette, animated: !reduceMotion) }
            .onChange(of: reduceMotion) { _, reduced in
                if reduced, let last = frames.last {
                    var transaction = Transaction(); transaction.disablesAnimations = true
                    withTransaction(transaction) { frames = [last] }
                }
            }
    }

    private func completeBackground(style: BrewVisualStyle, palette: BrewPalette) -> some View {
        ZStack {
            palette.canvas
            backgroundLayers(style: style, palette: palette)
        }.compositingGroup()
    }

    private func replaceBackground(key: BrewBackgroundKey, palette: BrewPalette, animated: Bool) {
        guard frames.last?.key != key else { return }
        let frame = BrewBackgroundFrame(key: key, content: AnyView(completeBackground(style: key.style, palette: palette)))
        guard animated, !frames.isEmpty else {
            var transaction = Transaction(); transaction.disablesAnimations = true
            withTransaction(transaction) { frames = [frame] }
            return
        }
        withAnimation(.easeInOut(duration: 0.2), completionCriteria: .logicallyComplete) {
            frames.append(frame)
        } completion: {
            guard let index = frames.firstIndex(where: { $0.id == frame.id }), index > 0 else { return }
            var transaction = Transaction(); transaction.disablesAnimations = true
            withTransaction(transaction) { frames.removeFirst(index) }
        }
    }

    private func backgroundLayers(style: BrewVisualStyle, palette: BrewPalette) -> some View {
        ZStack {
            if styleOverride == nil, style == .custom, appearance.background.enabled, let image = appearance.backgroundImage {
                CroppedBackgroundImage(image: image, crop: panel ? appearance.background.panelCrop : appearance.background.windowCrop)
                Color.black.opacity(appearance.background.dimming)
            } else {
                if style != .bauhaus {
                    LinearGradient(colors: [palette.sidebar.opacity(0.6), .clear, palette.surface.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                if style != .custom {
                    BrewStyleBackdrop(style: style, palette: palette, panel: panel, artwork: artwork, inkOpacity: panel ? 0.62 : 0.52, inkMountainScene: !panel)
                    if style == .bauhaus {
                        Color.clear
                    } else if [.cubism, .western].contains(style) {
                        Color.clear
                    } else if panel {
                        palette.canvas.opacity([.anime, .cubism, .western, .porcelain].contains(style) ? 0.025 : palette.isDark ? 0.10 : 0.08)
                    } else if ![.ink, .cyberpunk, .gothic].contains(style) {
                        palette.surface.opacity([.anime, .cubism, .western, .porcelain].contains(style) ? 0.035 : style == .bauhaus ? 0.28 : palette.isDark ? 0.12 : 0.14)
                        if style == .porcelain {
                            LinearGradient(stops: [
                                .init(color: palette.surface.opacity(style == .cubism ? 0.55 : style == .western ? 0.50 : style == .porcelain ? 0.20 : 0.40), location: 0.20),
                                .init(color: palette.surface.opacity(style == .cubism ? 0.30 : style == .western ? 0.25 : style == .porcelain ? 0.08 : 0.28), location: 0.43),
                                .init(color: .clear, location: style == .ukiyoe ? 0.72 : 0.62),
                            ], startPoint: .leading, endPoint: .trailing)
                        }
                    }
                }
            }
            if style != .custom && style != .anime {
                BrewMaterialTexture(style: style, palette: palette, strength: style == .western ? 0.30 : panel ? 0.60 : 0.75)
            }
        }
    }
}

struct BackgroundImageSettingsView: View {
    @ObservedObject var appearance: AppearanceSettings
    @State private var editing = false
    @State private var error = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(L10n.text("ui.choose_background_image.1a250eda"), systemImage: "photo.badge.plus") { chooseImage() }
                InfoHelp(text: L10n.text("ui.settings_and_the_menu_panel_keep_se.3220adc7"))
                    .frame(width: 18, height: 18)
                if appearance.backgroundImage != nil {
                    Button(L10n.text("ui.adjust_visible_area.7424df57"), systemImage: "crop") { editing = true }
                        .labelStyle(.iconOnly).help(L10n.text("ui.adjust_visible_area.7424df57"))
                }
                Spacer()
                Toggle(L10n.text("ui.use_image_background.bf07114a"), isOn: Binding(get: { appearance.usesBackgroundImage }, set: {
                    var next = appearance.background; next.enabled = $0; appearance.updateBackground(next)
                })).disabled(appearance.backgroundImage == nil).fixedSize()
            }
            if let image = appearance.backgroundImage {
                HStack(spacing: 16) {
                    preview(image, title: L10n.text("ui.settings_window.fd768769"), panel: false, size: CGSize(width: 220, height: 166))
                    preview(image, title: L10n.text("ui.menu_bar_panel.abaa8536"), panel: true, size: CGSize(width: 127, height: 166))
                    Spacer()
                }
                HStack {
                    Text(L10n.text("ui.background_dimming.f4700509"))
                    Slider(value: Binding(get: { appearance.background.dimming }, set: {
                        var next = appearance.background; next.dimming = $0; appearance.updateBackground(next)
                    }), in: 0 ... 0.8)
                    Text("\(Int(appearance.background.dimming * 100))%").monospacedDigit().frame(width: 40)
                }
            }
        }
        .actionFeedback($error, isError: true)
        .sheet(isPresented: $editing) { BackgroundCropEditor(appearance: appearance).background(GoalSheetOutsideDismissal()) }
    }

    private func preview(_ image: NSImage, title: String, panel: Bool, size: CGSize) -> some View {
        VStack(spacing: 5) {
            CroppedBackgroundImage(image: image, crop: panel ? appearance.background.panelCrop : appearance.background.windowCrop)
                .frame(width: size.width, height: size.height).clipShape(RoundedRectangle(cornerRadius: 8))
            Text(LocalizedStringKey(title)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func chooseImage() {
        let picker = NSOpenPanel()
        picker.title = L10n.text("ui.choose_background_image.1a250eda")
        picker.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .webP]
        picker.allowsMultipleSelection = false; picker.canChooseDirectories = false
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.identifier?.rawValue == "DayPerk-preferences" && $0.isVisible }) else {
            error = L10n.text("ui.open_the_settings_window_first.c97f1aee"); return
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        picker.beginSheetModal(for: window) { response in
            guard response == .OK, let url = picker.url else { return }
            do {
                try appearance.importBackground(from: url)
                error = ""
                DispatchQueue.main.async { editing = true }
            } catch { self.error = error.localizedDescription }
        }
    }
}

struct BackgroundCropEditor: View {
    @ObservedObject var appearance: AppearanceSettings
    @Environment(\.dismiss) private var dismiss
    @State private var panel = false
    @State private var draft: BackgroundPreferences
    @State private var dragStart: BackgroundCrop?

    init(appearance: AppearanceSettings, panel: Bool = false) {
        self.appearance = appearance
        _panel = State(initialValue: panel)
        _draft = State(initialValue: appearance.background)
    }

    private var crop: Binding<BackgroundCrop> {
        Binding(get: { panel ? draft.panelCrop : draft.windowCrop }, set: {
            if panel { draft.panelCrop = $0 } else { draft.windowCrop = $0 }
        })
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text(L10n.text("ui.choose_the_visible_background_area.b40fd5f2")).font(.title2.weight(.semibold))
                Spacer()
                BrewSegmentedControl(title: L10n.text("ui.preview_window.b9b25340"), selection: $panel, options: [
                    .init(value: false, title: L10n.text("ui.settings_window.fd768769")),
                    .init(value: true, title: L10n.text("ui.menu_bar_panel.abaa8536")),
                ], showsLabel: false).frame(width: 240)
            }
            if let image = appearance.backgroundImage {
                let size = panel ? CGSize(width: 292, height: 380) : CGSize(width: 503, height: 380)
                CroppedBackgroundImage(image: image, crop: crop.wrappedValue)
                    .frame(width: size.width, height: size.height).contentShape(Rectangle())
                    .gesture(DragGesture().onChanged { gesture in
                        let start = dragStart ?? crop.wrappedValue
                        dragStart = start
                        let frame = start.imageFrame(image: image.size, viewport: size)
                        var next = start
                        if frame.width > size.width { next.x -= gesture.translation.width / (frame.width - size.width) }
                        if frame.height > size.height { next.y -= gesture.translation.height / (frame.height - size.height) }
                        crop.wrappedValue = next.sanitized
                    }.onEnded { _ in dragStart = nil })
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(appearance.palette.color, lineWidth: 2))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack {
                    Text(L10n.text("ui.zoom.b762aec7"))
                    Slider(value: crop.zoom, in: 1 ... 3).accessibilityLabel(L10n.text("ui.zoom.b762aec7"))
                    Text(String(format: "%.1f×", crop.wrappedValue.zoom)).monospacedDigit().frame(width: 42)
                }
                HStack {
                    Text(L10n.text("ui.horizontal_position.d4360b58"))
                    Slider(value: crop.x, in: 0 ... 1).accessibilityLabel(L10n.text("ui.horizontal_position.d4360b58"))
                    Text(L10n.text("ui.vertical_position.63e59c9a"))
                    Slider(value: crop.y, in: 0 ... 1).accessibilityLabel(L10n.text("ui.vertical_position.63e59c9a"))
                }
            }
            HStack {
                Button(L10n.text("ui.reset_to_center.83a47278")) { crop.wrappedValue = BackgroundCrop() }
                Spacer()
                Button(L10n.text("ui.cancel.2cd0f3be"), systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly).help(L10n.text("ui.cancel.2cd0f3be")).keyboardShortcut(.cancelAction)
                Button(L10n.text("ui.apply_framing.d1665174"), systemImage: "checkmark") { appearance.updateBackground(draft); dismiss() }
                    .labelStyle(.iconOnly).help(L10n.text("ui.apply_framing.d1665174"))
                    .buttonStyle(BrewButtonStyle(prominent: true)).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 650, height: 610)
            .preferredColorScheme(appearance.palette.scheme).tint(appearance.palette.color).buttonStyle(BrewButtonStyle())
            .background(appearance.palette.canvas)
    }
}
