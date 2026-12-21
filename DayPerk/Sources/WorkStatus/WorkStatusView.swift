import AppKit
import SwiftUI

extension WorkStatusDefinition {
    var color: Color {
        let value = UInt64(colorHex, radix: 16) ?? 0x2ACDEB
        let rgb = colorHex.count == 8 ? value >> 8 : value
        let opacity = colorHex.count == 8 ? Double(value & 255) / 255 : 1
        return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255, opacity: opacity)
    }
    static func hex(_ color: Color) -> String {
        let rgb = NSColor(color).usingColorSpace(.sRGB) ?? .systemCyan
        func byte(_ value: CGFloat) -> Int { Int((min(1, max(0, value)) * 255).rounded()) }
        let value = String(format: "%02X%02X%02X", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent))
        return byte(rgb.alphaComponent) == 255 ? value : value + String(format: "%02X", byte(rgb.alphaComponent))
    }
    func menuSwatch(selected: Bool) -> NSImage {
        let fill = NSColor(color)
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            fill.setFill()
            NSBezierPath(ovalIn: NSRect(x: 1, y: 1, width: 14, height: 14)).fill()
            if selected {
                NSColor.white.setStroke()
                let check = NSBezierPath()
                check.move(to: NSPoint(x: 4.5, y: 8)); check.line(to: NSPoint(x: 7, y: 5.5)); check.line(to: NSPoint(x: 11.5, y: 10.5))
                check.lineWidth = 1.8; check.lineCapStyle = .round; check.lineJoinStyle = .round; check.stroke()
            }
            return true
        }

        image.isTemplate = false
        return image
    }
}

struct WorkStatusMenu: View {
    @ObservedObject var controller: WorkStatusController
    var body: some View {
        Menu {
            ForEach(controller.data.available) { status in
                Button { controller.select(status.id) } label: {
                    Label {
                        Text(verbatim: status.title)
                    } icon: { Image(nsImage: status.menuSwatch(selected: controller.currentStatusActive && status.id == controller.data.selectedID)).renderingMode(.original) }
                }
                .accessibilityLabel(status.title + " · " + L10n.text(status.isWorking ? "workstatus.working" : "workstatus.nonworking"))
            }
        } label: {
            HStack(spacing: 4) {
                Circle().fill(controller.currentStatusActive ? controller.data.selected.color : .secondary).frame(width: 7, height: 7)
                Text(verbatim: controller.currentStatusActive ? controller.data.selected.title : L10n.text("ui.clocked_out.c437314b")).lineLimit(1).truncationMode(.tail)
            }.frame(maxWidth: 94)
        }.fixedSize(horizontal: false, vertical: true).brewMenuTheme()
            .accessibilityLabel(L10n.text("workstatus.current"))
            .accessibilityValue(Text(verbatim: controller.currentStatusActive ? controller.data.selected.title : L10n.text("ui.clocked_out.c437314b")))
            .help(L10n.text("workstatus.help"))
    }
}

struct WorkStatusSettingsView: View {
    @ObservedObject var controller: WorkStatusController
    @ObservedObject private var appearance = AppearanceSettings.shared
    @ObservedObject private var language = LocalizationManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editingID: String?
    @State private var name = ""
    @State private var originalEditingName = ""
    @State private var color: Color = .cyan
    @State private var showsColorPicker = false
    @State private var isWorking = true
    @State private var error = ""
    @State private var handoffText = ""
    @FocusState private var handoffFocused: Bool
    @FocusState private var nameFocused: Bool
    @State private var draggingID: String?
    @State private var dragTranslation: CGFloat = 0
    @State private var rowHeights: [String: CGFloat] = [:]
    @GestureState private var draggingHandle = false
    private var statuses: [WorkStatusDefinition] { controller.data.available }
    private var editingDefault: Bool { statuses.first(where: { $0.id == editingID })?.isDefault == true }
    private var reorderAnimation: Animation? { reduceMotion ? nil : .interactiveSpring(response: 0.25, dampingFraction: 0.85) }
    private var dragLayout: DragReorderLayout? {
        guard let source = statuses.firstIndex(where: { $0.id == draggingID }) else { return nil }
        return DragReorderLayout(source: source, translation: dragTranslation, heights: statuses.map { rowHeights[$0.id] ?? 0 }, spacing: 0)
    }
    var body: some View {
        Form {
            BrewSection {
                HStack {
                    Text(L10n.text("workstatus.enable"))
                    InfoHelp(text: L10n.text("workstatus.help"), preferredEdge: .maxX).frame(width: 18, height: 18)
                    Spacer()
                    Toggle(L10n.text("workstatus.enable"), isOn: Binding(get: { controller.data.enabled }, set: { controller.setEnabled($0) }))
                        .labelsHidden().toggleStyle(BrewToggleStyle(showsLabel: false))
                        .accessibilityLabel(L10n.text("workstatus.enable"))
                }
                HStack(spacing: 6) {
                    Text(L10n.text("workstatus.handoff_seconds"))
                    InfoHelp(text: L10n.text("workstatus.handoff_help"), preferredEdge: .maxX).frame(width: 18, height: 18)
                    Spacer()
                    TextField(L10n.text("workstatus.handoff_seconds"), text: $handoffText)
                        .labelsHidden().textFieldStyle(BrewTextFieldStyle()).multilineTextAlignment(.trailing).frame(width: 80)
                        .focused($handoffFocused).onSubmit(commitHandoff)
                        .accessibilityLabel(L10n.text("workstatus.handoff_seconds"))
                    Text(L10n.text("automation.seconds_unit"))
                }
                HStack {
                    Text(L10n.text("workstatus.direct_work_toggle"))
                    InfoHelp(text: L10n.text("workstatus.direct_work_toggle_help"), preferredEdge: .maxX).frame(width: 18, height: 18)
                    Spacer()
                    Toggle(L10n.text("workstatus.direct_work_toggle"), isOn: Binding(get: { controller.data.effectiveAllowsDirectWorkToggle }, set: { controller.setAllowsDirectWorkToggle($0) }))
                        .labelsHidden().toggleStyle(BrewToggleStyle(showsLabel: false))
                        .accessibilityLabel(L10n.text("workstatus.direct_work_toggle"))
                }
            }
            BrewSection(L10n.text("workstatus.options")) {
                VStack(spacing: 0) {
                    ForEach(Array(statuses.enumerated()), id: \.element.id) { index, status in
                        statusRow(status, index: index)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeights[status.id] = $0 }
                            .offset(y: dragLayout?.offset(at: index) ?? 0)
                            .zIndex(draggingID == status.id ? 1 : 0)
                            .animation(draggingID == status.id ? nil : reorderAnimation, value: dragLayout?.target)
                    }
                }
            }
            BrewSection {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(L10n.text("workstatus.name")).frame(minWidth: 72, alignment: .leading)
                    TextField("", text: $name).labelsHidden().textFieldStyle(BrewTextFieldStyle())
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity)
                        .focused($nameFocused).accessibilityLabel(L10n.text("workstatus.name"))
                        .accessibilityIdentifier("workstatus.name")
                }
                HStack(spacing: 10) {
                    Text(L10n.text("workstatus.kind"))
                    BrewSegmentedControl(title: L10n.text("workstatus.kind"), selection: $isWorking, options: [
                        .init(value: true, title: L10n.text("workstatus.working")),
                        .init(value: false, title: L10n.text("workstatus.nonworking")),
                    ], showsLabel: false).fixedSize()
                        .disabled(editingDefault)
                    Spacer(minLength: 24)
                    Text(L10n.text("workstatus.color"))
                    Button { showsColorPicker.toggle() } label: {
                        StatusColorSample(color: color).frame(width: 38, height: 20)
                    }.buttonStyle(.plain).accessibilityLabel(L10n.text("workstatus.color"))
                        .popover(isPresented: $showsColorPicker, arrowEdge: .trailing) {
                            StatusColorPalette(color: $color) { showsColorPicker = false }
                        }
                }
                if editingID != nil { HStack {
                    Spacer()
                    if let editingID {
                        ConfirmDeleteButton(message: name) {
                            do { try controller.remove(editingID); reset(); ActionToastCenter.shared.show(L10n.text("workstatus.removed")) }
                            catch { self.error = error.localizedDescription }
                        } label: { Image(systemName: "trash") }
                            .disabled(!canRemove(editingID))
                            .accessibilityLabel(L10n.format("workstatus.remove", name))
                            .help(defaultHint(editingID) ?? L10n.format("workstatus.remove", name))
                        Button(L10n.text("ui.cancel.2cd0f3be"), systemImage: "xmark", action: reset)
                            .labelStyle(.iconOnly).help(L10n.text("ui.cancel.2cd0f3be"))
                    }
                    saveButton
                } }
            } header: {
                HStack {
                    Text(L10n.text(editingID == nil ? "workstatus.add" : "workstatus.edit"))
                    Spacer()
                    if editingID == nil { saveButton }
                }
            }
        }.formStyle(.grouped).modifier(BrewFormSurface()).actionFeedback($error, isError: true)
            .onAppear(perform: refreshHandoff)
            .onChange(of: handoffFocused) { _, focused in if !focused { commitHandoff() } }
            .onChange(of: controller.data.effectiveHandoffSeconds) { _, _ in if !handoffFocused { refreshHandoff() } }
            .onChange(of: language.currentLanguage) { _, _ in
                if !handoffFocused { refreshHandoff() }
                if let definition = statuses.first(where: { $0.id == editingID }),
                   definition.usesPresetName, name == originalEditingName {
                    name = definition.title; originalEditingName = name
                }
            }
            .onChange(of: draggingHandle) { _, active in
                if !active, draggingID != nil { cancelDrag() }
            }
            .onDisappear { showsColorPicker = false; cancelDrag() }
    }

    private var saveButton: some View {
        Button(L10n.text(editingID == nil ? "workstatus.add" : "workstatus.save"), systemImage: editingID == nil ? "plus" : "checkmark") {
            do { try controller.saveDefinition(id: editingID, name: name, colorHex: WorkStatusDefinition.hex(color), isWorking: isWorking); reset(); ActionToastCenter.shared.show(L10n.text("action.saved")) }
            catch { self.error = error.localizedDescription }
        }.labelStyle(.iconOnly).help(L10n.text(editingID == nil ? "workstatus.add" : "workstatus.save"))
            .buttonStyle(BrewButtonStyle(prominent: true)).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("workstatus.save")
    }

    private func statusRow(_ status: WorkStatusDefinition, index: Int) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Circle().fill(status.color).frame(width: 12, height: 12)
                Text(verbatim: status.title).lineLimit(2)
                Text(L10n.text(status.isWorking ? "workstatus.working" : "workstatus.nonworking"))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("ui.edit.05183656"), systemImage: "square.and.pencil") {
                    showsColorPicker = false; editingID = status.id; name = status.title; originalEditingName = name; color = status.color; isWorking = status.isWorking; error = ""; nameFocused = true
                }.labelStyle(.iconOnly).help(L10n.text("ui.edit.05183656") + " · " + status.title)
                    .accessibilityIdentifier("workstatus.edit." + status.id)
                if status.isDefault {
                    Button {} label: { Image(systemName: "lock.fill").frame(width: 16, height: 16) }
                        .disabled(true).accessibilityLabel(defaultHint(status.id) ?? status.title)
                        .help(defaultHint(status.id) ?? status.title)
                } else {
                    ConfirmDeleteButton(message: status.title) {
                        do { try controller.remove(status.id); if editingID == status.id { reset() }; ActionToastCenter.shared.show(L10n.text("workstatus.removed")) }
                        catch { self.error = error.localizedDescription }
                    } label: { Image(systemName: "trash").frame(width: 16, height: 16) }
                        .disabled(!canRemove(status.id))
                        .accessibilityLabel(L10n.format("workstatus.remove", status.title))
                        .help(L10n.format("workstatus.remove", status.title))
                }
                Button {} label: { Image(systemName: "line.3.horizontal").frame(width: 18, height: 20) }
                    .buttonStyle(BrewButtonStyle())
                    .highPriorityGesture(LongPressGesture(minimumDuration: 0.25).sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .global))
                        .updating($draggingHandle) { value, active, _ in
                            if case .second(true, _) = value { active = true }
                        }
                        .onChanged { value in
                            guard case let .second(true, drag) = value else { return }
                            if draggingID == nil { draggingID = status.id; showsColorPicker = false }
                            dragTranslation = drag?.translation.height ?? 0
                            NSCursor.closedHand.set()
                        }
                        .onEnded { value in
                            if case let .second(true, drag) = value { dragTranslation = drag?.translation.height ?? 0; finishDrag() }
                            else { cancelDrag() }
                            NSCursor.openHand.set()
                        })
                    .onHover { inside in
                        if draggingID == nil { (inside ? NSCursor.openHand : .arrow).set() }
                    }
                    .help(L10n.text("workstatus.drag_reorder"))
                    .accessibilityElement().accessibilityLabel(L10n.text("workstatus.drag_reorder") + ": " + status.title)
                    .accessibilityAction(named: Text(L10n.text("workstatus.move_up"))) { move(status, by: -1) }
                    .accessibilityAction(named: Text(L10n.text("workstatus.move_down"))) { move(status, by: 1) }
            }.padding(.vertical, 10).padding(.horizontal, 6)
            if index < statuses.count - 1 { Divider() }
        }
        .background(draggingID == status.id ? appearance.palette.surface : .clear, in: BrewContour(style: appearance.style, radius: 10))
        .overlay(BrewContour(style: appearance.style, radius: 10).stroke(appearance.palette.color.opacity(draggingID == status.id ? 0.9 : 0), lineWidth: 2))
        .shadow(color: .black.opacity(draggingID == status.id ? 0.18 : 0), radius: 8, y: 4)
    }

    private func finishDrag() {
        guard let id = draggingID, let layout = dragLayout else { cancelDrag(); return }
        let target = statuses[layout.target].id
        withAnimation(reorderAnimation) {
            if controller.move(id, to: target) { ActionToastCenter.shared.show(L10n.text("workstatus.reordered")) }
            draggingID = nil; dragTranslation = 0
        }
    }

    private func cancelDrag() {
        withAnimation(reorderAnimation) { draggingID = nil; dragTranslation = 0 }
        NSCursor.arrow.set()
    }

    private func move(_ status: WorkStatusDefinition, by offset: Int) {
        guard let index = statuses.firstIndex(where: { $0.id == status.id }), statuses.indices.contains(index + offset) else { return }
        withAnimation(reorderAnimation) {
            if controller.move(status.id, to: statuses[index + offset].id) { ActionToastCenter.shared.show(L10n.text("workstatus.reordered")) }
        }
    }
    private func canRemove(_ id: String) -> Bool {
        controller.data.available.contains { $0.id == id && !$0.isDefault }
    }
    private func defaultHint(_ id: String) -> String? {
        id == WorkStatusDefinition.work.id ? L10n.text("workstatus.default_work") : id == WorkStatusDefinition.rest.id ? L10n.text("workstatus.default_rest") : nil
    }
    static func handoffSeconds(_ text: String, locale: Locale) -> Double? {
        guard let value = LocalizedNumberInput.value(text, locale: locale), value.isFinite, (0 ... 3600).contains(value) else { return nil }
        return value
    }
    private func refreshHandoff() {
        handoffText = controller.data.effectiveHandoffSeconds.formatted(.number.grouping(.never).precision(.fractionLength(0 ... 6)).locale(LocalizationManager.shared.currentLocale))
    }
    private func commitHandoff() {
        guard let value = Self.handoffSeconds(handoffText, locale: LocalizationManager.shared.currentLocale) else {
            error = L10n.text("workstatus.handoff_invalid"); refreshHandoff(); return
        }
        controller.setHandoffSeconds(value); refreshHandoff()
    }
    private func reset() { nameFocused = false; showsColorPicker = false; editingID = nil; name = ""; originalEditingName = ""; color = .cyan; isWorking = true; error = "" }
}

struct WorkStatusStatisticsView: View {
    @ObservedObject var controller: WorkStatusController
    @ObservedObject private var appearance = AppearanceSettings.shared
    var interval: DateInterval
    var plan: WorkPlan
    var days: [WorkDayTotal]
    var calendar: Calendar
    var day: Date? = nil
    var daySelection: Binding<Date?>? = nil
    var selectionBounds: ClosedRange<Date>? = nil
    var maskDurations = false
    var snapshotDate: Date? = nil
    @Environment(\.locale) private var locale
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    var body: some View {
        Group {
            if let snapshotDate { content(at: snapshotDate) }
            else { TimelineView(.periodic(from: Date(), by: 1)) { context in content(at: context.date) } }
        }
    }
    private func content(at date: Date) -> some View {
            let segments = controller.recordedSegments(at: date)
            let timeline = day == nil ? nil : WorkStatusTimeline.make(segments: segments, days: days, plan: plan, interval: interval, calendar: calendar, now: date)
            let totals = WorkStatusReport.totals(segments, definitions: controller.data.definitions, interval: timeline?.interval ?? interval)
            return VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) {
                    Text(title).font(.headline)
                    if snapshotDate == nil { InfoHelp(text: L10n.text("workstatus.report_help"), preferredEdge: .maxX).frame(width: 18, height: 18) }
                    Spacer()
                    if let daySelection {
                        if daySelection.wrappedValue != nil {
                            Button(L10n.text("workstatus.all_days"), systemImage: "xmark") { daySelection.wrappedValue = nil }
                                .labelStyle(.iconOnly).help(L10n.text("workstatus.all_days"))
                        }
                        BrewDatePicker(title: L10n.text("workstatus.choose_day"), selection: Binding(
                            get: { daySelection.wrappedValue ?? interval.start }, set: { daySelection.wrappedValue = $0 }),
                            calendar: calendar, bounds: selectionBounds, showsLabel: false, iconOnly: true)
                            .help(L10n.text("workstatus.choose_day"))
                    }
                }
                if totals.isEmpty {
                    Text(L10n.text("workstatus.empty")).foregroundStyle(.secondary).padding(.vertical, 16)
                }
                WorkStatusDistributionView(totals: totals, timeline: maskDurations ? nil : timeline,
                    definitions: controller.data.definitions, calendar: calendar, maskDurations: maskDurations)
                    .id(interval)
            }.padding(18)
                .background {
                    if (styleOverride ?? appearance.style).skin.isPlain && !appearance.usesBackgroundImage {
                        RoundedRectangle(cornerRadius: 12).fill((paletteOverride ?? appearance.palette).surface)
                    } else {
                        BrewSurface(appearance: appearance)
                            .opacity((paletteOverride ?? appearance.palette).isDark ? 0.54 : 0.62)
                    }
                }
        }

    private var title: String {
        guard let day else { return L10n.text("workstatus.distribution") }
        let formatter = DateFormatter(); formatter.calendar = calendar; formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MM.dd"
        return L10n.format("workstatus.day_distribution", formatter.string(from: day))
    }
}
