import Foundation

struct DataSchemaVersion: Codable, Equatable {
    var major: Int
    var minor: Int
    static let current = Self(major: 1, minor: 1)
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
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var savedVersion: DataSchemaVersion?
        if FileManager.default.fileExists(atPath: file.path) {
            let raw = try Data(contentsOf: file)
            if let saved = try? JSONDecoder().decode(Self.self, from: raw), let version = try? DataSchemaVersion(saved.schemaVersion) {
                try version.requireReadable()
                guard saved.format == "DayPerkLocalData", saved.layout == "preferences-plist", saved.requiredCapabilities.isEmpty || saved.requiredCapabilities == ["aes-gcm-v1"] else {
                    throw DayPerkInputError(message: L10n.text("schema.invalid"))
                }
                savedVersion = version
            } else {
                try raw.write(to: directory.appendingPathComponent("schema.unreadable-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).json"),
                              options: .withoutOverwriting)
            }
        }
        if let savedVersion, savedVersion.minor >= DataSchemaVersion.current.minor { return }
        let original = directory.appendingPathComponent("settings.plist")
        let backup = directory.appendingPathComponent("before-schema-\(DataSchemaVersion.current.text).plist")
        if FileManager.default.fileExists(atPath: original.path), !FileManager.default.fileExists(atPath: backup.path) {
            try Data(contentsOf: original).write(to: backup, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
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
