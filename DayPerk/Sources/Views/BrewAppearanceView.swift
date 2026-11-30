import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct BrewButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        BrewButtonBody(configuration: configuration, prominent: prominent)
    }
}

private struct BrewButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.isEnabled) private var enabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hovered = false

    var body: some View {
        let compact = controlSize == .small || controlSize == .mini
        let style = appearance.style, palette = paletteOverride ?? appearance.palette
        let shape = BrewContour(style: style)
        let artworkControl = ![.custom, .cyberpunk, .gothic].contains(style)
        configuration.label.font(.system(size: compact ? 12 : 13, weight: .medium, design: style.fontDesign))
            .foregroundStyle(configuration.role == .destructive ? palette.danger : prominent ? palette.onAccent : style == .bauhaus ? palette.secondary : artworkControl ? Color.primary : palette.color)
            .frame(minHeight: compact ? 16 : nil)
            .padding(.horizontal, compact ? 8 : 12).padding(.vertical, compact ? 6 : 7)
            .background {
                shape.fill(prominent ? palette.color : palette.fieldColor.opacity(artworkControl && style != .porcelain && !reduceTransparency ? style == .bauhaus ? 0.96 : palette.fieldOpacity : 1))
                if style == .ink {
                    BrewInkWash(palette: palette, darkFill: prominent).clipShape(shape)
                    shape.fill((prominent ? Color.white : palette.color).opacity(configuration.isPressed ? 0.12 : hovered ? 0.06 : 0))
                } else {
                    shape.fill((style == .bauhaus ? palette.secondary : palette.color).opacity(prominent ? 0 : configuration.isPressed ? 0.24 : hovered ? 0.17 : style == .bauhaus ? 0.025 : 0.08))
                    if style == .porcelain {
                        shape.fill(LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    if style == .gothic || style == .postImpressionism {
                        shape.fill(LinearGradient(colors: [.white.opacity(0.13), palette.secondary.opacity(0.07), .clear], startPoint: .top, endPoint: .bottom))
                    }
                }
            }
            .overlay {
                if style != .ink {
                    shape.stroke((style == .bauhaus ? palette.secondary : palette.color).opacity(prominent ? 0.6 : hovered ? (style == .bauhaus ? 0.85 : 0.65) : style == .bauhaus ? 0.75 : 0.3), lineWidth: style.borderWidth)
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
                if style == .ukiyoe {
                    Rectangle().fill((prominent ? palette.onAccent : palette.secondary).opacity(0.7)).frame(width: 14, height: 1)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(4)
                }
            }
            .shadow(color: style.hasOffsetShadow ? palette.color.opacity(configuration.isPressed ? 0.1 : 0.25) : .clear,
                radius: 0, x: configuration.isPressed ? 1 : 2, y: configuration.isPressed ? 1 : 2)
            .shadow(color: style == .cyberpunk && hovered ? palette.color.opacity(0.3) : .clear, radius: 5)
            .contentShape(shape).opacity(enabled ? 1 : 0.4)
            .onHover { hovered = $0 && enabled }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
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

private struct BrewFieldSurface: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    var focused = false
    var body: some View {
        let palette = paletteOverride ?? appearance.palette, style = appearance.style
        let shape = BrewContour(style: style, radius: 5)
        shape.fill(palette.fieldColor.opacity(style == .custom || reduceTransparency ? 1 : style == .bauhaus ? 0.92 : min(1, palette.fieldOpacity + (focused ? 0.12 : 0))))
            .overlay(shape.stroke((style == .bauhaus ? palette.secondary : palette.color).opacity(focused ? (style == .bauhaus ? 0.90 : 0.80) : style == .bauhaus ? 0.55 : 0.23), lineWidth: focused ? 1.5 : 0.65))
            .overlay(alignment: .bottom) {
                if style == .bauhaus, focused { Rectangle().fill(palette.secondary).frame(height: 2) }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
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
                .background(BrewFieldSurface())
        }
    }
}

private struct BrewTextFieldBody<Label: View>: View {
    let field: TextField<Label>
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        field.textFieldStyle(.plain).focused($focused).foregroundStyle(.primary)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(BrewFieldSurface(focused: focused))
            .opacity(enabled ? 1 : 0.5)
    }
}

struct BrewToggleStyle: ToggleStyle {
    var checkbox = false
    var showsLabel = true
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let style = appearance.style, palette = paletteOverride ?? appearance.palette
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                if checkbox {
                    if style == .bauhaus {
                        ZStack {
                            Rectangle().fill(configuration.isOn ? palette.color : palette.surface)
                            Rectangle().stroke(palette.secondary, lineWidth: 1)
                            if configuration.isOn {
                                Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                            }
                        }.frame(width: 17, height: 17)
                    } else {
                        Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                            .font(.system(size: 17)).foregroundStyle(configuration.isOn ? palette.color : .secondary)
                    }
                    if showsLabel { configuration.label }
                } else {
                    if showsLabel {
                        configuration.label
                        Spacer(minLength: 12)
                    }
                    ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                        if style == .bauhaus {
                            Rectangle().fill(configuration.isOn ? palette.color : palette.muted)
                            Rectangle().stroke(palette.secondary.opacity(0.65), lineWidth: 1)
                            Circle().fill(configuration.isOn ? palette.surface : palette.secondary)
                                .frame(width: 18, height: 18).padding(3)
                        } else if style == .ink {
                            Capsule().fill(configuration.isOn ? palette.color : palette.muted)
                            BrewInkWash(palette: palette, darkFill: configuration.isOn).clipShape(Capsule())
                            Circle().fill(configuration.isOn ? palette.onAccent : palette.surface)
                                .frame(width: 18, height: 18).padding(3)
                        } else {
                            BrewContour(style: style, radius: 12).fill(configuration.isOn ? palette.color : palette.muted)
                            if style == .porcelain {
                                BrewContour(style: style, radius: 12).fill(LinearGradient(colors: [.white.opacity(0.16), .clear, palette.color.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                            }
                            BrewContour(style: style, radius: 12).stroke(palette.color.opacity(0.35), lineWidth: style == .custom ? 0 : style.borderWidth)
                            if style == .gothic {
                                RoundedRectangle(cornerRadius: 1).fill(configuration.isOn ? palette.onAccent : palette.surface)
                                    .frame(width: 13, height: 13).rotationEffect(.degrees(45)).padding(5.5)
                            } else {
                                BrewContour(style: style, radius: 10).fill(style == .custom ? .white : configuration.isOn ? palette.onAccent : palette.surface)
                                    .frame(width: 18, height: 18).padding(3)
                            }
                        }
                    }.frame(width: 44, height: 24)
                }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).opacity(enabled ? 1 : 0.4)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isOn)
            .accessibilityValue(configuration.isOn ? L10n.text("ui.on.8da97ddd") : L10n.text("ui.off.3fd47edc"))
            .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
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

struct BrewBackground: View {
    @ObservedObject var appearance: AppearanceSettings
    var panel = false
    var artwork: PostImpressionistArtwork? = nil
    var body: some View {
        let palette = appearance.style.palette(custom: appearance.theme)
        ZStack {
            palette.canvas
            if appearance.usesBackgroundImage, let image = appearance.backgroundImage {
                CroppedBackgroundImage(image: image, crop: panel ? appearance.background.panelCrop : appearance.background.windowCrop)
                Color.black.opacity(appearance.background.dimming)
            } else {
                if appearance.style != .bauhaus {
                    LinearGradient(colors: [appearance.palette.sidebar.opacity(0.6), .clear, appearance.palette.surface.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                if appearance.style != .custom {
                    BrewStyleBackdrop(style: appearance.style, palette: palette, panel: panel, artwork: artwork, inkOpacity: panel ? 0.62 : 0.52, inkMountainScene: !panel)
                    if appearance.style == .bauhaus {
                        Color.clear
                    } else if panel {
                        palette.canvas.opacity(palette.isDark ? 0.10 : 0.08)
                    } else if ![.ink, .cyberpunk, .gothic].contains(appearance.style) {
                        appearance.palette.surface.opacity([.bauhaus, .cubism, .western].contains(appearance.style) ? 0.28 : palette.isDark ? 0.12 : 0.14)
                        if [.anime, .ukiyoe].contains(appearance.style) {
                            LinearGradient(stops: [
                                .init(color: palette.surface.opacity(0.40), location: 0.20),
                                .init(color: palette.surface.opacity(0.28), location: 0.43),
                                .init(color: .clear, location: 0.72),
                            ], startPoint: .leading, endPoint: .trailing)
                        }
                    }
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false)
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
        .sheet(isPresented: $editing) { BackgroundCropEditor(appearance: appearance) }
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
