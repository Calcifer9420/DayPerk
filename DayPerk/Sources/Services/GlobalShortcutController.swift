import AppKit
import Carbon
import Combine
import Foundation

protocol GlobalShortcutRegistering: AnyObject {
    func install(_ bindings: [GlobalShortcutBinding], trigger: @escaping (UUID) -> Void) -> [UUID: OSStatus]
    func removeAll()
}

final class CarbonGlobalShortcutRegistrar: GlobalShortcutRegistering {
    private var eventHandler: EventHandlerRef?
    private var references: [EventHotKeyRef] = []
    private var identifiers: [UInt32: UUID] = [:]
    private var pressed = Set<UInt32>()
    private var trigger: ((UUID) -> Void)?
    private var handlerStatus: OSStatus = noErr
    private let signature = OSType.random(in: 1 ... UInt32.max)

    init() {
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        handlerStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<CarbonGlobalShortcutRegistrar>.fromOpaque(context).takeUnretainedValue()
            var identifier = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard result == noErr, identifier.signature == owner.signature else { return OSStatus(eventNotHandledErr) }
            if GetEventKind(event) == UInt32(kEventHotKeyReleased) { owner.pressed.remove(identifier.id) }
            else if owner.pressed.insert(identifier.id).inserted, let id = owner.identifiers[identifier.id] { owner.trigger?(id) }
            return noErr
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
    }

    func install(_ bindings: [GlobalShortcutBinding], trigger: @escaping (UUID) -> Void) -> [UUID: OSStatus] {
        removeAll()
        self.trigger = trigger
        var failures: [UUID: OSStatus] = [:]
        for (index, binding) in bindings.enumerated() where binding.isEnabled {
            guard let key = binding.shortcut else { continue }
            guard handlerStatus == noErr else { failures[binding.id] = handlerStatus; continue }
            if key.conflictsWithSystem { failures[binding.id] = OSStatus(eventHotKeyExistsErr); continue }
            var reference: EventHotKeyRef?
            let identifier = EventHotKeyID(signature: signature, id: UInt32(index + 1))
            let status = RegisterEventHotKey(key.keyCode, key.carbonModifiers, identifier, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &reference)
            if status == noErr, let reference {
                references.append(reference); identifiers[identifier.id] = binding.id
            } else { failures[binding.id] = status }
        }
        return failures
    }

    func removeAll() {
        references.forEach { UnregisterEventHotKey($0) }
        references.removeAll(); identifiers.removeAll(); pressed.removeAll(); trigger = nil
    }

    deinit {
        removeAll()
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}

final class GlobalShortcutController: ObservableObject {
    static let storageKey = "dayperkGlobalShortcuts"
    static let presetSeedKey = "dayperkDefaultShortcutsSeeded"
    @Published private(set) var bindings: [GlobalShortcutBinding] = []
    @Published private(set) var registrationErrors: [UUID: String] = [:]
    @Published private(set) var isRecording = false
    @Published private(set) var loadError: String?
    private let defaults: any UserDataPreferences
    private let registrar: any GlobalShortcutRegistering
    private var action: ((GlobalShortcutBinding) -> Void)?

    init(defaults: any UserDataPreferences = UserDataStore.shared, registrar: (any GlobalShortcutRegistering)? = nil) {
        self.defaults = defaults
        self.registrar = registrar ?? CarbonGlobalShortcutRegistrar()
        if let data = defaults.data(forKey: Self.storageKey) {
            do {
                let values = try JSONDecoder().decode([GlobalShortcutBinding].self, from: data)
                try GlobalShortcutBinding.validate(values)
                bindings = values
            } catch { loadError = L10n.text("shortcut.error.invalid_data") }
        }
        if loadError == nil, !defaults.bool(forKey: Self.presetSeedKey) {
            let preset = GlobalShortcutBinding.defaultStatusItemLock
            let values = bindings.contains(where: { $0.id == preset.id || $0.statusItemModifiers == preset.statusItemModifiers }) ? bindings : [preset] + bindings
            do {
                try GlobalShortcutBinding.validate(values)
                try defaults.persist([Self.storageKey: JSONEncoder().encode(values), Self.presetSeedKey: true])
                bindings = values
            } catch { loadError = L10n.text("shortcut.error.invalid_data") }
        }
    }

    func activate(_ action: @escaping (GlobalShortcutBinding) -> Void) {
        self.action = action
        refreshRegistration()
    }

    func stop() {
        registrar.removeAll(); action = nil
    }

    func setRecording(_ recording: Bool) {
        guard recording != isRecording else { return }
        isRecording = recording
        if recording { registrar.removeAll() } else { refreshRegistration() }
    }

    func save(_ values: [GlobalShortcutBinding]) throws {
        let values = values.map(\.normalizedForSaving)
        try GlobalShortcutBinding.validate(values)
        let previous = bindings
        if isRecording { setRecording(false) }
        if action != nil {
            let failures = register(values)
            if !failures.isEmpty {
                _ = register(previous)
                registrationErrors = messages(failures)
                throw DayPerkInputError(message: failures.values.first.map(Self.message) ?? L10n.text("shortcut.error.invalid_data"))
            }
        }
        do { try defaults.persist([Self.storageKey: JSONEncoder().encode(values), Self.presetSeedKey: true]) }
        catch {
            if action != nil { registrationErrors = messages(register(previous)) }
            throw error
        }
        bindings = values
        loadError = nil; registrationErrors = [:]
    }

    @discardableResult func performStatusItemClick(modifiers: NSEvent.ModifierFlags) -> Bool {
        let modifiers = modifiers.intersection(GlobalShortcutKey.allowedModifiers).rawValue
        guard let action, !isRecording,
              let binding = bindings.first(where: { $0.isEnabled && $0.statusItemModifiers == modifiers }) else { return false }
        action(binding)
        return true
    }

    private func register(_ values: [GlobalShortcutBinding]) -> [UUID: OSStatus] {
        registrar.install(values) { [weak self] id in
            guard let self, !self.isRecording, let binding = self.bindings.first(where: { $0.id == id && $0.isEnabled }) else { return }
            self.action?(binding)
        }
    }

    private func refreshRegistration() {
        guard action != nil, !isRecording else { return }
        registrationErrors = messages(register(bindings))
    }

    private func messages(_ failures: [UUID: OSStatus]) -> [UUID: String] { failures.mapValues(Self.message) }
    private static func message(_ code: OSStatus) -> String { L10n.format("shortcut.error.unavailable", String(code)) }
    deinit { registrar.removeAll() }
}
