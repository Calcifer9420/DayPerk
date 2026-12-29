import CryptoKit
import Foundation

enum JSONValue: Codable, Hashable {
    case null, bool(Bool), integer(Int64), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Int64.self) { self = .integer(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try container.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case let .bool(value): try container.encode(value)
        case let .integer(value): try container.encode(value)
        case let .number(value): try container.encode(value)
        case let .string(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        }
    }
}

struct QuarantinedRecord: Codable, Hashable {
    var path: String
    var key: String?
    var value: JSONValue
}

final class StorageQuarantine {
    let saved: [QuarantinedRecord]
    private(set) var failed: [QuarantinedRecord] = []
    private(set) var failedInPlace = 0
    private(set) var recovered = 0

    init(saved: [QuarantinedRecord]) { self.saved = saved }

    func reject(_ record: QuarantinedRecord, inPlace: Bool) {
        if inPlace { failedInPlace += 1 }
        if !failed.contains(record) { failed.append(record) }
    }

    func retry<T: Decodable>(_ type: T.Type, at path: String, key: String?, skipping present: (QuarantinedRecord) -> Bool) -> [(QuarantinedRecord, T)] {
        saved.filter { $0.path == path && ($0.key == nil) == (key == nil) && !present($0) }.compactMap { record in
            guard let bytes = try? JSONEncoder().encode(record.value), let value = try? JSONDecoder().decode(T.self, from: bytes) else {
                reject(record, inPlace: false)
                return nil
            }
            recovered += 1
            return (record, value)
        }
    }

    static func path(_ codingPath: [CodingKey]) -> String { codingPath.map(\.stringValue).joined(separator: ".") }
}

extension CodingUserInfoKey {
    static let storageQuarantine = CodingUserInfoKey(rawValue: "app.dayperk.storageQuarantine")!
}

struct StorageCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

struct LossyArray<Element: Codable>: Codable {
    var values: [Element] = []

    init(from decoder: Decoder) throws {
        let quarantine = decoder.userInfo[.storageQuarantine] as? StorageQuarantine
        let path = StorageQuarantine.path(decoder.codingPath)
        var container = try decoder.unkeyedContainer()
        var present: [JSONValue] = []
        while !container.isAtEnd {
            let element = try container.superDecoder()
            let raw = try JSONValue(from: element)
            present.append(raw)
            if let value = try? element.singleValueContainer().decode(Element.self) { values.append(value) }
            else { quarantine?.reject(QuarantinedRecord(path: path, key: nil, value: raw), inPlace: true) }
        }
        values += quarantine?.retry(Element.self, at: path, key: nil) { present.contains($0.value) }.map(\.1) ?? []
    }

    func encode(to encoder: Encoder) throws { try values.encode(to: encoder) }
}

struct LossyDictionary<Value: Codable>: Codable {
    var values: [String: Value] = [:]

    init(from decoder: Decoder) throws {
        let quarantine = decoder.userInfo[.storageQuarantine] as? StorageQuarantine
        let path = StorageQuarantine.path(decoder.codingPath)
        let container = try decoder.container(keyedBy: StorageCodingKey.self)
        for key in container.allKeys {
            let element = try container.superDecoder(forKey: key)
            if let value = try? element.singleValueContainer().decode(Value.self) { values[key.stringValue] = value }
            else { quarantine?.reject(QuarantinedRecord(path: path, key: key.stringValue, value: try JSONValue(from: element)), inPlace: true) }
        }
        let present = Set(container.allKeys.map(\.stringValue))
        for (record, value) in quarantine?.retry(Value.self, at: path, key: "", skipping: { present.contains($0.key ?? "") }) ?? [] {
            if let key = record.key { values[key] = value }
        }
    }

    func encode(to encoder: Encoder) throws { try values.encode(to: encoder) }
}

extension KeyedDecodingContainer {
    func decodeLossyIfPresent<T: Codable>(_: [T].Type, forKey key: Key) throws -> [T]? {
        guard contains(key), try !decodeNil(forKey: key) else { return nil }
        return try LossyArray<T>(from: superDecoder(forKey: key)).values
    }
}

enum StorageKeys {
    static let quarantineSuffix = ".quarantine"
    static let unreadableMarker = ".unreadable"
    static let versions = "dayperkStorageVersions"

    static func base(of key: String) -> String {
        var base = key
        if let range = base.range(of: unreadableMarker) { base = String(base[..<range.lowerBound]) }
        if base.hasSuffix(quarantineSuffix) { base.removeLast(quarantineSuffix.count) }
        if let range = base.range(of: #"\.v[0-9]+$"#, options: .regularExpression) { base = String(base[..<range.lowerBound]) }
        return base
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    static func preserved(_ key: String, _ object: Any) -> String {
        let bytes = object as? Data ?? (try? PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)) ?? Data(String(describing: object).utf8)
        return key + unreadableMarker + "." + digest(bytes)
    }
}

extension UserDataPreferences {
    func stored<T: Codable>(_ type: T.Type, forKey key: String, accept: (T) throws -> Void = { _ in }) -> T? {
        guard let object = object(forKey: key) else { return nil }
        let sidecar = key + StorageKeys.quarantineSuffix
        var saved: [QuarantinedRecord] = []
        if let raw = self.object(forKey: sidecar) {
            if let bytes = raw as? Data, let records = try? JSONDecoder().decode([QuarantinedRecord].self, from: bytes) { saved = records }
            else { preserveUnreadable(raw, of: sidecar) }
        }
        guard let bytes = object as? Data else { preserveUnreadable(object, of: key); return nil }
        let quarantine = StorageQuarantine(saved: saved)
        let decoder = JSONDecoder()
        decoder.userInfo[.storageQuarantine] = quarantine
        let value: T
        do {
            value = try decoder.decode(T.self, from: bytes)
            try accept(value)
        } catch {
            preserveUnreadable(bytes, of: key)
            return nil
        }
        let rewrite = quarantine.recovered > 0 || quarantine.failedInPlace > 0
        guard rewrite || Set(quarantine.failed) != Set(saved) else { return value }
        let encoder = JSONEncoder()
        if rewrite, let union = try? encoder.encode(saved + quarantine.failed.filter { !saved.contains($0) }) {
            set(union, forKey: sidecar)
        }
        if rewrite, let encoded = try? encoder.encode(value) { set(encoded, forKey: key) }
        set(quarantine.failed.isEmpty ? nil : try? encoder.encode(quarantine.failed), forKey: sidecar)
        return value
    }

    func storedList<T: Codable>(_ type: T.Type, forKey key: String, accept: ([T]) throws -> Void = { _ in }) -> [T]? {
        stored(LossyArray<T>.self, forKey: key) { try accept($0.values) }?.values
    }

    func storedMap<T: Codable>(_ type: T.Type, forKey key: String, accept: ([String: T]) throws -> Void = { _ in }) -> [String: T]? {
        stored(LossyDictionary<T>.self, forKey: key) { try accept($0.values) }?.values
    }

    func preserveUnreadable(_ object: Any, of key: String) {
        let name = StorageKeys.preserved(key, object)
        if self.object(forKey: name) == nil { set(object, forKey: name) }
    }
}

struct StorageIssue: Equatable {
    enum Kind: Equatable { case records(Int), unreadable, newerVersion }
    let key: String
    let kind: Kind
}

enum StorageHealth {
    static func issues(in defaults: any UserDataPreferences, lockedKeys: Set<String> = []) -> [StorageIssue] {
        let values = defaults.dictionaryRepresentation()
        var result: [StorageIssue] = []
        for (key, value) in values {
            if key.hasSuffix(StorageKeys.quarantineSuffix) {
                let count = (value as? Data).flatMap { try? JSONDecoder().decode([QuarantinedRecord].self, from: $0) }?.count ?? 1
                result.append(StorageIssue(key: StorageKeys.base(of: key), kind: .records(count)))
            } else if key.contains(StorageKeys.unreadableMarker) {
                result.append(StorageIssue(key: StorageKeys.base(of: key), kind: .unreadable))
            }
        }
        result += lockedKeys.map { StorageIssue(key: $0, kind: .newerVersion) }
        return result.sorted { ($0.key, "\($0.kind)") < ($1.key, "\($1.kind)") }
    }

    static func discardPreservedCopies(in defaults: any UserDataPreferences) {
        for key in defaults.dictionaryRepresentation().keys where key.hasSuffix(StorageKeys.quarantineSuffix) || key.contains(StorageKeys.unreadableMarker) {
            defaults.removeObject(forKey: key)
        }
    }

    static func area(of key: String) -> String {
        let areas: [(String, [String])] = [
            ("storage.area.tracking", ["manualWorkTrackingV1"]),
            ("storage.area.status", [WorkStatusController.storageKey]),
            ("storage.area.income", ["payrollIncomeRecords", "dayperkInternationalIncomeRecords"]),
            ("storage.area.leave", [LeaveLedger.storageKey, LeaveRequests.storageKey, LeaveGainPolicy.key]),
            ("storage.area.goals", [RewardGoalsController.storageKey]),
            ("storage.area.templates", [PayrollTemplateStore.storageKey]),
            ("storage.area.schedule", ["workSchedule_current", "dayperkWorkRhythm", "dayperkBreakPeriods", "dayperkPaydayRule", "dayperkOvertimeDates",
                                       "dayperkWorkdayOverrides", "dayperkAutomationRules", "chinaHolidayCalendarV1", "dayperkRegionalHolidays", "dayperkRegionalDateOverrides"]),
            ("storage.area.payroll", ["userProfile_current", "payrollPolicyV1", "dayperkRegionalPayInput", "dayperkRegionalPolicy", "dayperkWithdrawableBenefits",
                                      "dayperkWithdrawableBenefitsV2", OvertimePayRule.storageKey]),
            ("storage.area.appearance", ["brewBackground", AppDataBackup.backgroundImageKey]),
            ("storage.area.shortcuts", [GlobalShortcutController.storageKey]),
        ]
        let base = StorageKeys.base(of: key)
        return L10n.text(areas.first { $0.1.contains(base) }?.0 ?? "storage.area.other")
    }

    static func summary(_ issues: [StorageIssue]) -> String {
        var lines: [String] = []
        for issue in issues {
            let area = area(of: issue.key)
            let line: String
            switch issue.kind {
            case let .records(count): line = L10n.format("storage.issue.records", area, String(count))
            case .unreadable: line = L10n.format("storage.issue.unreadable", area)
            case .newerVersion: line = L10n.format("storage.issue.newer", area)
            }
            if !lines.contains(line) { lines.append(line) }
        }
        return lines.joined(separator: "\n")
    }
}

struct StorageMigration {
    let key: String
    let from: Int
    let migrate: (Any) throws -> Any

    static let all: [StorageMigration] = []

    static func supportedVersion(of key: String, in migrations: [StorageMigration]) -> Int {
        migrations.filter { $0.key == key }.map { $0.from + 1 }.max() ?? 1
    }
}
