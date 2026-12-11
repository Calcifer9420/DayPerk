import AppKit
import Carbon
import Foundation

struct GlobalShortcutKey: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt
    var characters: String
    static let allowedModifiers: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    init(keyCode: UInt32, modifiers: UInt, characters: String) {
        self.keyCode = keyCode
        self.modifiers = NSEvent.ModifierFlags(rawValue: modifiers).intersection(Self.allowedModifiers).rawValue
        self.characters = characters
    }

    init(event: NSEvent) {
        self.init(keyCode: UInt32(event.keyCode), modifiers: event.modifierFlags.rawValue,
                  characters: event.charactersIgnoringModifiers ?? "")
    }

    var displayName: String {
        let prefix = Self.modifierSymbols(modifiers)
        let special: [UInt32: String] = [36: "↩", 48: "⇥", 49: "␣", 51: "⌫", 53: "⎋", 76: "⌤", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟"]
        let function: [UInt32: Int] = [122: 1, 120: 2, 99: 3, 118: 4, 96: 5, 97: 6, 98: 7, 100: 8, 101: 9, 109: 10, 103: 11, 111: 12, 105: 13, 107: 14, 113: 15, 106: 16, 64: 17, 79: 18, 80: 19, 90: 20]
        return prefix + (special[keyCode] ?? function[keyCode].map { "F\($0)" } ?? characters.uppercased())
    }

    static func modifierSymbols(_ modifiers: UInt) -> String {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        return [(NSEvent.ModifierFlags.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { flags.contains($0.0) }.map(\.1).joined()
    }

    var carbonModifiers: UInt32 {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        return (flags.contains(.command) ? UInt32(cmdKey) : 0)
            | (flags.contains(.option) ? UInt32(optionKey) : 0)
            | (flags.contains(.control) ? UInt32(controlKey) : 0)
            | (flags.contains(.shift) ? UInt32(shiftKey) : 0)
    }

    func validate(checkSystemConflicts: Bool = true) throws {
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        guard keyCode <= 126, ![54, 55, 56, 57, 58, 59, 60, 61, 62, 63].contains(keyCode),
              modifiers == flags.intersection(Self.allowedModifiers).rawValue,
              !characters.isEmpty, characters.count <= 16 else { throw Self.error("invalid_key") }
        guard !flags.intersection([.command, .option, .control]).isEmpty else { throw Self.error("modifier_required") }
        let commandOnly = flags == .command
        let reservedCommand: Set<UInt32> = [0, 1, 4, 6, 7, 8, 9, 12, 13, 43, 46, 48, 49]
        if commandOnly && reservedCommand.contains(keyCode) { throw Self.error("reserved") }
        if flags == [.command, .shift], [20, 21, 23, 22].contains(keyCode) { throw Self.error("reserved") }
        if flags == [.command, .option], keyCode == 53 { throw Self.error("reserved") }
        if checkSystemConflicts, conflictsWithSystem { throw Self.error("reserved") }
    }

    var conflictsWithSystem: Bool {
        var values: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&values) == noErr, let list = values?.takeRetainedValue() as? [[String: Any]] else { return false }
        return list.contains { row in
            (row[kHISymbolicHotKeyEnabled as String] as? NSNumber)?.boolValue == true
                && (row[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value == keyCode
                && (row[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value == carbonModifiers
        }
    }

    static func error(_ key: String) -> DayPerkInputError { DayPerkInputError(message: L10n.text("shortcut.error." + key)) }
}

enum GlobalShortcutTarget: String, CaseIterable {
    case working, caffeine, sensitive, data
}

enum GlobalShortcutAction: String, Codable, CaseIterable, Identifiable {
    case workingOn, workingOff, workingToggle
    case caffeineOn, caffeineOff, caffeineToggle
    case sensitiveShow, sensitiveHide, sensitiveToggle
    case dataLock, dataUnlock, dataToggle
    var id: Self { self }
    var titleKey: String { "shortcut.action." + rawValue }
    var title: String { L10n.text(titleKey) }
    var target: GlobalShortcutTarget {
        switch self {
        case .workingOn, .workingOff, .workingToggle: .working
        case .caffeineOn, .caffeineOff, .caffeineToggle: .caffeine
        case .sensitiveShow, .sensitiveHide, .sensitiveToggle: .sensitive
        case .dataLock, .dataUnlock, .dataToggle: .data
        }
    }

    func value(current: Bool) -> Bool {
        switch self {
        case .workingOn, .caffeineOn, .sensitiveHide, .dataLock: true
        case .workingOff, .caffeineOff, .sensitiveShow, .dataUnlock: false
        case .workingToggle, .caffeineToggle, .sensitiveToggle, .dataToggle: !current
        }
    }
}

struct GlobalShortcutBinding: Codable, Equatable, Identifiable {
    static let statusItemLockPresetID = UUID(uuidString: "F22A089B-4148-4D25-84A9-E4BC28151235")!
    var id = UUID()
    var name: String?
    var shortcut: GlobalShortcutKey?
    var statusItemModifiers: UInt?
    var actions: [GlobalShortcutAction] = []
    var isEnabled = true
    var statusID: String?
    var triggersAutomation = false

    init(id: UUID = UUID(), name: String? = nil, shortcut: GlobalShortcutKey? = nil, actions: [GlobalShortcutAction] = [], isEnabled: Bool = true, statusID: String? = nil, triggersAutomation: Bool = false, statusItemModifiers: UInt? = nil) {
        self.id = id; self.name = name; self.shortcut = shortcut; self.actions = actions; self.isEnabled = isEnabled
        self.statusID = statusID; self.triggersAutomation = triggersAutomation
        self.statusItemModifiers = statusItemModifiers
    }

    static var defaultStatusItemLock: Self {
        Self(id: statusItemLockPresetID, actions: [.dataLock], triggersAutomation: true, statusItemModifiers: NSEvent.ModifierFlags.option.rawValue)
    }

    private enum CodingKeys: String, CodingKey { case id, name, shortcut, actions, isEnabled, statusID, triggersAutomation, statusItemModifiers }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name)
        shortcut = try values.decodeIfPresent(GlobalShortcutKey.self, forKey: .shortcut)
        statusItemModifiers = try values.decodeIfPresent(UInt.self, forKey: .statusItemModifiers)
        actions = try values.decode([GlobalShortcutAction].self, forKey: .actions)
        isEnabled = try values.decode(Bool.self, forKey: .isEnabled)
        statusID = try values.decodeIfPresent(String.self, forKey: .statusID)
        triggersAutomation = try values.decodeIfPresent(Bool.self, forKey: .triggersAutomation) ?? false
    }

    var displayName: String {
        if let name = normalizedName { return name }
        if id == Self.statusItemLockPresetID { return GlobalShortcutAction.dataLock.title }
        let action = statusID != nil ? L10n.text("shortcut.status.enter") : actions.first?.title ?? L10n.text("shortcut.new_name")
        return action + (triggerDisplayName.map { " · " + $0 } ?? "")
    }

    var triggerDisplayName: String? {
        if let modifiers = statusItemModifiers {
            return L10n.format("shortcut.trigger.logo_format", GlobalShortcutKey.modifierSymbols(modifiers))
        }
        return shortcut?.displayName
    }

    var normalizedName: String? {
        let value = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    var normalizedForSaving: Self {
        var value = self
        value.name = normalizedName
        return value
    }

    static func validate(_ bindings: [Self]) throws {
        guard bindings.count <= 33, Set(bindings.map(\.id)).count == bindings.count else { throw GlobalShortcutKey.error("limit") }
        var keys = Set<GlobalShortcutKey>()
        var clicks = Set<UInt>()
        for binding in bindings {
            if let name = binding.normalizedName {
                guard name.count <= 80, !name.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }),
                      name.rangeOfCharacter(from: .newlines) == nil else { throw GlobalShortcutKey.error("invalid_name") }
            }
            guard !binding.actions.isEmpty || binding.statusID != nil else { throw GlobalShortcutKey.error("missing_actions") }
            if let status = binding.statusID {
                guard !status.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, status.count <= 128,
                      !status.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
                    throw GlobalShortcutKey.error("invalid_status")
                }
                guard !binding.actions.contains(where: { $0.target == .working }) else { throw GlobalShortcutKey.error("conflicting_actions") }
            }
            guard Set(binding.actions.map(\.target)).count == binding.actions.count else { throw GlobalShortcutKey.error("conflicting_actions") }
            if let modifiers = binding.statusItemModifiers {
                let flags = NSEvent.ModifierFlags(rawValue: modifiers)
                guard binding.shortcut == nil, modifiers != 0,
                      flags.intersection(GlobalShortcutKey.allowedModifiers).rawValue == modifiers else {
                    throw GlobalShortcutKey.error("invalid_key")
                }
                if binding.isEnabled, !clicks.insert(modifiers).inserted { throw GlobalShortcutKey.error("duplicate_key") }
                continue
            }
            guard let key = binding.shortcut else { throw GlobalShortcutKey.error("missing_key") }
            try key.validate(checkSystemConflicts: false)
            if binding.isEnabled {
                let normalized = GlobalShortcutKey(keyCode: key.keyCode, modifiers: key.modifiers, characters: "key")
                guard keys.insert(normalized).inserted else { throw GlobalShortcutKey.error("duplicate_key") }
            }
        }
    }
}

struct GlobalShortcutState {
    var working: Bool
    var caffeine: Bool
    var sensitive: Bool
    var data: Bool

    func resolving(_ actions: [GlobalShortcutAction]) -> [GlobalShortcutTarget: Bool] {
        let values: [GlobalShortcutTarget: Bool] = [.working: working, .caffeine: caffeine, .sensitive: sensitive, .data: data]
        return Dictionary(uniqueKeysWithValues: actions.map { ($0.target, $0.value(current: values[$0.target] ?? false)) })
    }
}
