import AppKit
import SwiftUI

struct GlobalShortcutSettingsView: View {
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance = AppearanceSettings.shared
    @ObservedObject var controller: GlobalShortcutController
    @ObservedObject var workStatus: WorkStatusController
    var isActive = true
    @Binding var draft: [GlobalShortcutBinding]
    @State private var recordingID: UUID?
    @State private var editingNameID: UUID?
    @FocusState private var focusedNameID: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draggingID: UUID?
    @State private var dragTranslation: CGFloat = 0
    @State private var rowHeights: [UUID: CGFloat] = [:]
    @GestureState private var draggingHandle = false
    @State private var errorMessage = ""
    @State private var rowErrors: [UUID: String] = [:]
    @State private var collapsedIDs: Set<UUID> = []

    init(controller: GlobalShortcutController, workStatus: WorkStatusController = WorkStatusController(), draft: Binding<[GlobalShortcutBinding]>, isActive: Bool = true) {
        self.controller = controller
        self.workStatus = workStatus
        self.isActive = isActive
        _draft = draft
        _rowErrors = State(initialValue: controller.registrationErrors)
    }

    private var hasChanges: Bool { draft != controller.bindings }
    private var reorderAnimation: Animation? { reduceMotion ? nil : .interactiveSpring(response: 0.25, dampingFraction: 0.85) }
    private var dragLayout: DragReorderLayout? {
        guard let source = draft.firstIndex(where: { $0.id == draggingID }) else { return nil }
        return DragReorderLayout(source: source, translation: dragTranslation, heights: draft.map { rowHeights[$0.id] ?? 0 }, spacing: 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    if draft.isEmpty {
                        Text(L10n.text("shortcut.empty")).foregroundStyle(.secondary).padding(.vertical, 12)
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(draft.enumerated()), id: \.element.id) { index, snapshot in
                            bindingEditor(Self.binding(for: snapshot, in: $draft))
                                .overlay(alignment: .bottom) { if index < draft.count - 1 { Divider() } }
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeights[snapshot.id] = $0 }
                                .geometryGroup()
                                .offset(y: dragLayout?.offset(at: index) ?? 0)
                                .zIndex(draggingID == snapshot.id ? 1 : 0)
                                .shadow(color: .black.opacity(draggingID == snapshot.id ? 0.18 : 0), radius: 8, y: 4)
                                .animation(draggingID == snapshot.id ? nil : reorderAnimation, value: dragLayout?.target)
                        }
                    }
                } header: {
                    HStack {
                        Text(L10n.text("shortcut.title"))
                        InfoHelp(text: L10n.text("shortcut.description") + "\n\n" + L10n.text("shortcut.independent_actions"))
                            .frame(width: 18, height: 18).accessibilityIdentifier("shortcut-help")
                        Spacer()
                        Button {
                            finishInput()
                            draft.append(GlobalShortcutBinding())
                            errorMessage = ""
                        } label: { Image(systemName: "plus").frame(width: 14, height: 16) }
                            .help(L10n.text("shortcut.add")).accessibilityLabel(L10n.text("shortcut.add"))
                            .accessibilityIdentifier("shortcut-add")
                    }
                }
                if let loadError = controller.loadError {
                    Section { Text(loadError).foregroundStyle(.red) }
                }
                if !errorMessage.isEmpty {
                    Section { Text(errorMessage).foregroundStyle(.red).textSelection(.enabled) }
                }
            }.formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button(L10n.text("ui.discard_changes.93eab398")) {
                    finishInput(); draft = controller.bindings; rowErrors = [:]; errorMessage = ""
                }.disabled(!hasChanges && recordingID == nil)
                Button(L10n.text("shortcut.save"), systemImage: "checkmark", action: save)
                    .buttonStyle(BrewButtonStyle(prominent: true)).disabled(!hasChanges)
                    .accessibilityIdentifier("shortcut-save")
            }.padding(14)
        }
        .actionFeedback($errorMessage, isError: true)
        .onChange(of: isActive) { _, active in if !active { finishInput(); cancelDrag() } }
        .onChange(of: controller.registrationErrors) { _, errors in if !hasChanges { rowErrors = errors } }
        .onChange(of: draft) { _, _ in errorMessage = "" }
        .onChange(of: editingNameID) { old, current in
            if let old, let index = draft.firstIndex(where: { $0.id == old }) { draft[index].name = draft[index].normalizedName }
            if current != nil { recordingID = nil }
            updateInputSuspension()
        }
        .onChange(of: focusedNameID) { old, current in
            if let old, old == editingNameID, current == nil { finishNameEditing() }
        }
        .onChange(of: draggingHandle) { _, active in
            if !active, draggingID != nil { cancelDrag() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if editingNameID != nil { finishInput() }
            cancelDrag()
        }
        .onDisappear { finishInput(); cancelDrag() }
    }

    static func binding(for snapshot: GlobalShortcutBinding, in draft: Binding<[GlobalShortcutBinding]>) -> Binding<GlobalShortcutBinding> {
        Binding(get: { draft.wrappedValue.first { $0.id == snapshot.id } ?? snapshot }, set: { value in
            guard value.id == snapshot.id, let index = draft.wrappedValue.firstIndex(where: { $0.id == snapshot.id }) else { return }
            draft.wrappedValue[index] = value
        })
    }

    private func bindingEditor(_ binding: Binding<GlobalShortcutBinding>) -> some View {
        let value = binding.wrappedValue
        let expanded = !collapsedIDs.contains(value.id)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button { toggleExpansion(value.id) } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .semibold)).frame(width: 18, height: 24)
                }.buttonStyle(.plain)
                    .accessibilityLabel(L10n.text(expanded ? "shortcut.collapse" : "shortcut.expand") + ": " + value.displayName)
                    .accessibilityIdentifier("shortcut-disclosure-" + value.id.uuidString)
                    .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["shortcut-disclosure-" + value.id.uuidString: $0] }
                if editingNameID == value.id {
                    TextField(value.displayName, text: Binding(get: { binding.wrappedValue.name ?? "" }, set: {
                        binding.wrappedValue.name = $0; rowErrors[value.id] = nil
                    }))
                        .textFieldStyle(.plain).font(.headline).padding(.horizontal, 8).padding(.vertical, 5)
                        .background(BrewFieldSurface(focused: focusedNameID == value.id))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .focused($focusedNameID, equals: value.id)
                        .onAppear {
                            DispatchQueue.main.async {
                                if editingNameID == value.id, isActive { focusedNameID = value.id }
                            }
                        }
                        .onSubmit { finishNameEditing() }
                        .onExitCommand { finishNameEditing() }
                        .accessibilityLabel(L10n.text("shortcut.name"))
                        .accessibilityIdentifier("shortcut-name-" + value.id.uuidString)
                } else {
                    Button { beginNameEditing(value.id) } label: {
                        Text(value.displayName).font(.headline).foregroundStyle(.primary).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain).help(L10n.text("shortcut.rename"))
                        .accessibilityIdentifier("shortcut-title-" + value.id.uuidString)
                }
                Button { beginNameEditing(value.id) } label: { Image(systemName: "pencil").font(.system(size: 18)).frame(width: 28, height: 36).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help(L10n.text("shortcut.rename"))
                    .accessibilityLabel(L10n.text("shortcut.rename"))
                reorderHandle(value)
                Toggle(value.displayName, isOn: binding.isEnabled).labelsHidden()
                    .toggleStyle(BrewToggleStyle(showsLabel: false)).fixedSize()
                    .accessibilityLabel(L10n.format("shortcut.enable_named", value.displayName))
                    .accessibilityIdentifier("shortcut-enabled-" + value.id.uuidString)
                removeButton(value)
            }
            BrewDisclosureContent(fraction: expanded ? 1 : 0) {
                VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        triggerControl(binding).fixedSize()
                        keyControls(binding).fixedSize()
                        Spacer(minLength: 12)
                        automationControls(binding).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) {
                                triggerControl(binding).fixedSize()
                                Spacer(minLength: 12)
                                automationControls(binding).fixedSize()
                            }
                            VStack(alignment: .leading, spacing: 12) {
                                triggerControl(binding)
                                automationControls(binding)
                            }
                        }
                        keyControls(binding)
                    }
                }
                Divider()
                Text(L10n.text("shortcut.actions")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 20) {
                        actionControls(binding).fixedSize(horizontal: true, vertical: false)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 20, alignment: .leading)], alignment: .leading, spacing: 12) {
                        actionControls(binding)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.top, 12)
            }
            if let text = rowErrors[value.id] { Text(text).font(.callout).foregroundStyle(appearance.palette.danger).padding(.top, 12) }
        }.padding(.top, 2).padding(.bottom, 10)
    }

    private func triggerControl(_ binding: Binding<GlobalShortcutBinding>) -> some View {
        HStack(spacing: 8) {
            Text(L10n.text("shortcut.trigger")).font(.caption).foregroundStyle(.secondary)
            BrewMenuPicker(L10n.text("shortcut.trigger"), selection: Binding(get: { binding.wrappedValue.statusItemModifiers != nil }, set: { click in
                finishInput()
                binding.wrappedValue.shortcut = nil
                binding.wrappedValue.statusItemModifiers = click ? NSEvent.ModifierFlags.option.rawValue : nil
                rowErrors[binding.wrappedValue.id] = nil
            })) {
                Text(L10n.text("shortcut.trigger.keyboard")).tag(false)
                Text(L10n.text("shortcut.trigger.logo")).tag(true)
            }.labelsHidden().fixedSize().accessibilityIdentifier("shortcut-trigger-" + binding.wrappedValue.id.uuidString)
        }
    }

    @ViewBuilder private func actionControls(_ binding: Binding<GlobalShortcutBinding>) -> some View {
        ForEach(GlobalShortcutTarget.allCases, id: \.rawValue) { group in
            VStack(alignment: .leading, spacing: 5) {
                Text(group.title).font(.caption).foregroundStyle(.secondary)
                BrewMenuPicker(group.title, selection: actionSelection(binding, group: group)) {
                    Text(L10n.text("shortcut.no_action")).tag(GlobalShortcutAction?.none)
                    ForEach(group.actions) { action in Text(action.title).tag(Optional(action)) }
                }.labelsHidden().disabled(group == .working && binding.wrappedValue.statusID != nil)
                    .accessibilityIdentifier("shortcut-action-" + group.rawValue + "-" + binding.wrappedValue.id.uuidString)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        VStack(alignment: .leading, spacing: 5) {
            Text(L10n.text("shortcut.status.enter")).font(.caption).foregroundStyle(.secondary)
            BrewMenuPicker(L10n.text("shortcut.status.enter"), selection: statusSelection(binding)) {
                Text(L10n.text("shortcut.no_action")).tag(String?.none)
                ForEach(workStatus.data.available) { status in
                    Label {
                        Text(verbatim: status.title)
                    } icon: {
                        Image(nsImage: status.menuSwatch(selected: false)).renderingMode(.original)
                    }.tag(Optional(status.id))
                }
                if let id = binding.wrappedValue.statusID, !workStatus.data.available.contains(where: { $0.id == id }) {
                    Text(L10n.text("shortcut.status.unavailable_label")).tag(Optional(id))
                }
            }.labelsHidden().id(workStatus.data.available.map(\.id))
                .accessibilityIdentifier("shortcut-status-" + binding.wrappedValue.id.uuidString)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggleExpansion(_ id: UUID) {
        if recordingID == id || editingNameID == id { finishInput() }
        cancelDrag()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            if collapsedIDs.contains(id) { collapsedIDs.remove(id) }
            else { collapsedIDs.insert(id) }
        }
    }

    @ViewBuilder private func keyControls(_ binding: Binding<GlobalShortcutBinding>) -> some View {
        let value = binding.wrappedValue
        if value.statusItemModifiers != nil {
            HStack(spacing: 12) {
                ForEach([NSEvent.ModifierFlags.control, .option, .shift, .command], id: \.rawValue) { flag in
                    Toggle(GlobalShortcutKey.modifierSymbols(flag.rawValue), isOn: Binding(get: {
                        (binding.wrappedValue.statusItemModifiers ?? 0) & flag.rawValue != 0
                    }, set: { enabled in
                        let current = binding.wrappedValue.statusItemModifiers ?? 0
                        binding.wrappedValue.statusItemModifiers = enabled ? current | flag.rawValue : current & ~flag.rawValue
                        rowErrors[value.id] = nil
                    })).toggleStyle(BrewToggleStyle(checkbox: true)).fixedSize()
                }
            }
        } else {
            HStack(spacing: 10) {
                shortcutRecorder(binding)
                InfoHelp(text: L10n.text("shortcut.recording_help"), preferredEdge: .maxX).frame(width: 18, height: 18)
                Button {
                    if recordingID == value.id { stopRecording() }
                    binding.wrappedValue.shortcut = nil; rowErrors[value.id] = nil
                } label: { Image(systemName: "delete.left").frame(width: 12, height: 14) }
                    .controlSize(.small).disabled(value.shortcut == nil && recordingID != value.id)
                    .help(L10n.text("shortcut.clear")).accessibilityLabel(L10n.text("shortcut.clear"))
            }
        }
    }

    private func automationControls(_ binding: Binding<GlobalShortcutBinding>) -> some View {
        let value = binding.wrappedValue
        return HStack(spacing: 8) {
            Toggle(L10n.text("shortcut.allow_automation"), isOn: binding.triggersAutomation)
                .toggleStyle(BrewToggleStyle(checkbox: true)).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("shortcut-automation-" + value.id.uuidString)
            InfoHelp(text: L10n.text("shortcut.automation_help"), preferredEdge: .maxX)
                .frame(width: 18, height: 18)
                .accessibilityIdentifier("shortcut-automation-help-" + value.id.uuidString)
        }
    }

    private func removeButton(_ value: GlobalShortcutBinding) -> some View {
        ConfirmDeleteButton(L10n.text("shortcut.remove"), message: value.displayName) {
            if recordingID == value.id { stopRecording() }
            if editingNameID == value.id { finishNameEditing() }
            cancelDrag()
            collapsedIDs.remove(value.id)
            draft.removeAll { $0.id == value.id }; rowErrors[value.id] = nil; rowHeights[value.id] = nil
        } label: { Image(systemName: "trash").font(.system(size: 18)).foregroundStyle(.red).frame(width: 44, height: 36).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .help(L10n.text("shortcut.remove")).accessibilityLabel(L10n.text("shortcut.remove"))
            .accessibilityIdentifier("shortcut-remove-" + value.id.uuidString)
    }

    private func reorderHandle(_ value: GlobalShortcutBinding) -> some View {
        Button {} label: { Image(systemName: "line.3.horizontal").font(.system(size: 18)).frame(width: 40, height: 36).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .highPriorityGesture(DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .updating($draggingHandle) { _, active, _ in active = true }
                .onChanged { drag in
                    if draggingID == nil { finishInput(); draggingID = value.id }
                    dragTranslation = drag.translation.height
                    NSCursor.closedHand.set()
                }
                .onEnded { drag in
                    dragTranslation = drag.translation.height
                    finishDrag()
                    NSCursor.openHand.set()
                })
            .onHover { inside in
                if draggingID == nil { (inside ? NSCursor.openHand : .arrow).set() }
            }
            .help(L10n.text("shortcut.drag_reorder"))
            .accessibilityElement().accessibilityLabel(L10n.text("shortcut.drag_reorder") + ": " + value.displayName)
            .accessibilityIdentifier("shortcut-reorder-" + value.id.uuidString)
            .accessibilityAction(named: Text(L10n.text("workstatus.move_up"))) { move(value.id, by: -1) }
            .accessibilityAction(named: Text(L10n.text("workstatus.move_down"))) { move(value.id, by: 1) }
    }

    private func finishDrag() {
        guard let id = draggingID, let layout = dragLayout, draft.indices.contains(layout.target) else { cancelDrag(); return }
        let target = draft[layout.target].id
        withAnimation(reorderAnimation) {
            let moved = Self.move(id, to: target, in: &draft)
            draggingID = nil; dragTranslation = 0
            if moved { ActionToastCenter.shared.show(L10n.text("shortcut.reordered")) }
        }
    }

    private func cancelDrag() {
        withAnimation(reorderAnimation) { draggingID = nil; dragTranslation = 0 }
        NSCursor.arrow.set()
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = draft.firstIndex(where: { $0.id == id }), draft.indices.contains(index + offset) else { return }
        finishInput()
        let target = draft[index + offset].id
        withAnimation(reorderAnimation) {
            if Self.move(id, to: target, in: &draft) { ActionToastCenter.shared.show(L10n.text("shortcut.reordered")) }
        }
    }

    @discardableResult static func move(_ id: UUID, to targetID: UUID, in bindings: inout [GlobalShortcutBinding]) -> Bool {
        guard let source = bindings.firstIndex(where: { $0.id == id }),
              let target = bindings.firstIndex(where: { $0.id == targetID }), source != target else { return false }
        bindings.insert(bindings.remove(at: source), at: target)
        return true
    }

    private func shortcutRecorder(_ binding: Binding<GlobalShortcutBinding>) -> some View {
        let value = binding.wrappedValue, recording = recordingID == value.id
        return Button {
            if recording { stopRecording() }
            else {
                finishNameEditing(); recordingID = value.id; controller.setRecording(true)
                errorMessage = ""; rowErrors[value.id] = nil
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: recording ? "record.circle" : "keyboard")
                Text(recording ? L10n.text("shortcut.recording") : value.shortcut?.displayName ?? L10n.text("shortcut.record"))
                    .fontDesign(.monospaced).lineLimit(1)
            }.frame(minWidth: 130)
        }.buttonStyle(BrewButtonStyle(prominent: recording))
            .help(L10n.text(recording ? "shortcut.recording_help" : "shortcut.record"))
            .accessibilityIdentifier("shortcut-record-" + value.id.uuidString)
            .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { ["shortcut-record-" + value.id.uuidString: $0] }
            .overlay(alignment: .bottomTrailing) {
                ShortcutKeyCapture(active: recording && isActive, onCapture: { key in
                    do {
                        try key.validate(); binding.wrappedValue.shortcut = key
                        rowErrors[value.id] = nil; stopRecording()
                    } catch { rowErrors[value.id] = L10n.message(error) }
                }, onClear: {
                    binding.wrappedValue.shortcut = nil; stopRecording()
                }, onCancel: {
                    if recordingID == value.id { stopRecording() }
                }).frame(width: 1, height: 1).opacity(0.01)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
    }

    private func actionSelection(_ binding: Binding<GlobalShortcutBinding>, group: GlobalShortcutTarget) -> Binding<GlobalShortcutAction?> {
        Binding(get: { binding.wrappedValue.actions.first { group.actions.contains($0) } }, set: { action in
            binding.wrappedValue.actions.removeAll { group.actions.contains($0) }
            if let action { binding.wrappedValue.actions.append(action) }
            rowErrors[binding.wrappedValue.id] = nil
        })
    }

    private func statusSelection(_ binding: Binding<GlobalShortcutBinding>) -> Binding<String?> {
        Binding(get: { binding.wrappedValue.statusID }, set: { id in
            binding.wrappedValue.statusID = id
            if id != nil { binding.wrappedValue.actions.removeAll { $0.target == .working } }
            rowErrors[binding.wrappedValue.id] = nil
        })
    }

    private func beginNameEditing(_ id: UUID) {
        finishNameEditing(); recordingID = nil; controller.setRecording(true); editingNameID = id
    }

    private func finishNameEditing() {
        if let id = editingNameID, let index = draft.firstIndex(where: { $0.id == id }) {
            draft[index].name = draft[index].normalizedName
        }
        editingNameID = nil; focusedNameID = nil
        updateInputSuspension()
    }

    private func updateInputSuspension() {
        controller.setRecording(isActive && (recordingID != nil || editingNameID != nil))
    }

    private func stopRecording() {
        recordingID = nil
        updateInputSuspension()
    }

    private func finishInput() {
        recordingID = nil; finishNameEditing()
        controller.setRecording(false)
    }

    private func save() {
        finishInput()
        do {
            try controller.save(draft)
            draft = controller.bindings; rowErrors = [:]; errorMessage = ""
            ActionToastCenter.shared.show(L10n.text("shortcut.saved"))
        } catch { rowErrors = controller.registrationErrors; errorMessage = L10n.message(error) }
    }
}

extension GlobalShortcutTarget {
    var title: String { L10n.text("shortcut.target." + rawValue) }
    var actions: [GlobalShortcutAction] { GlobalShortcutAction.allCases.filter { $0.target == self } }
}

private struct ShortcutKeyCapture: NSViewRepresentable {
    var active: Bool
    var onCapture: (GlobalShortcutKey) -> Void
    var onClear: () -> Void
    var onCancel: () -> Void

    func makeNSView(context: Context) -> ShortcutKeyCaptureView { ShortcutKeyCaptureView() }

    func updateNSView(_ view: ShortcutKeyCaptureView, context: Context) {
        view.active = active
        view.onCapture = onCapture; view.onClear = onClear; view.onCancel = onCancel
        if active {
            DispatchQueue.main.async {
                if view.active, let window = view.window, window.firstResponder !== view { window.makeFirstResponder(view) }
            }
        } else if view.window?.firstResponder === view {
            view.window?.makeFirstResponder(nil)
        }
    }

    static func dismantleNSView(_ view: ShortcutKeyCaptureView, coordinator: ()) {
        view.active = false
        if view.window?.firstResponder === view { view.window?.makeFirstResponder(nil) }
    }
}

final class ShortcutKeyCaptureView: NSView {
    var active = false
    var onCapture: (GlobalShortcutKey) -> Void = { _ in }
    var onClear: () -> Void = {}
    var onCancel: () -> Void = {}
    private var windowObserver: NSObjectProtocol?
    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
        windowObserver = window.map { window in
            NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in
                guard let self, self.active else { return }
                self.active = false
                self.onCancel()
            }
        }
    }

    deinit { if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) } }

    override func keyDown(with event: NSEvent) {
        guard active else { super.keyDown(with: event); return }
        capture(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard active else { return super.performKeyEquivalent(with: event) }
        capture(event)
        return true
    }

    override func resignFirstResponder() -> Bool {
        if active {
            active = false
            let cancel = onCancel
            DispatchQueue.main.async { cancel() }
        }
        return super.resignFirstResponder()
    }

    private func capture(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        if event.keyCode == 53 { active = false; onCancel() }
        else if event.keyCode == 51 || event.keyCode == 117 { active = false; onClear() }
        else { onCapture(GlobalShortcutKey(event: event)) }
    }
}
