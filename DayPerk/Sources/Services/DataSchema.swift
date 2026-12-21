import Foundation

struct DataSchemaVersion: Codable, Equatable {
    var major: Int
    var minor: Int
    static let current = Self(major: 1, minor: 0)
    var text: String { "\(major).\(minor)" }

    init(major: Int, minor: Int) { self.major = major; self.minor = minor }
    init(_ text: String) throws {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, let major = Int(parts[0]), let minor = Int(parts[1]),
              major >= 1, minor >= 0, minor <= 9999, "\(major).\(minor)" == text else {
            throw DayPerkInputError(message: L10n.text("schema.invalid"))
        }
        self.init(major: major, minor: minor)
    }
    func requireReadable() throws {
        guard major == Self.current.major else { throw DayPerkInputError(message: L10n.format("schema.unsupported", text)) }
    }
}

struct LocalDataSchema: Codable {
    var format = "DayPerkLocalData"
    var schemaVersion = DataSchemaVersion.current.text
    var layout = "preferences-plist"
    var requiredCapabilities: [String] = []

    static func prepare(directory: URL) throws {
        let file = directory.appendingPathComponent("schema.json")
        if FileManager.default.fileExists(atPath: file.path) {
            let saved = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
            try DataSchemaVersion(saved.schemaVersion).requireReadable()
            guard saved.format == "DayPerkLocalData", saved.layout == "preferences-plist", saved.requiredCapabilities.isEmpty else {
                throw DayPerkInputError(message: L10n.text("schema.invalid"))
            }
            return
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let original = directory.appendingPathComponent("settings.plist")
        if FileManager.default.fileExists(atPath: original.path) {
            let raw = try Data(contentsOf: original)
            guard try PropertyListSerialization.propertyList(from: raw, format: nil) is [String: Any] else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            let backup = directory.appendingPathComponent("before-schema-1.0.plist")
            if !FileManager.default.fileExists(atPath: backup.path) {
                try raw.write(to: backup, options: .withoutOverwriting)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
            }
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(Self()).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

extension LocalDataSchema {
    private enum CodingKeys: String, CodingKey { case format, schemaVersion, layout, requiredCapabilities }
    init(from decoder: Decoder) throws {
        let v = try decoder.container(keyedBy: CodingKeys.self)
        format = try v.decodeIfPresent(String.self, forKey: .format) ?? "DayPerkLocalData"
        schemaVersion = try v.decodeIfPresent(String.self, forKey: .schemaVersion) ?? "1.0"
        layout = try v.decodeIfPresent(String.self, forKey: .layout) ?? "preferences-plist"
        requiredCapabilities = try v.decodeIfPresent([String].self, forKey: .requiredCapabilities) ?? []
    }
}
