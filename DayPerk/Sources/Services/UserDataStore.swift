import Foundation

protocol UserDataPreferences: AnyObject {
    func object(forKey: String) -> Any?
    func set(_ value: Any?, forKey: String)
    func removeObject(forKey: String)
    func dictionaryRepresentation() -> [String: Any]
    func persistentDomain(forName: String) -> [String: Any]?
    func setPersistentDomain(_ domain: [String: Any], forName: String)
    @discardableResult func synchronize() -> Bool
}

extension UserDefaults: UserDataPreferences {}

extension UserDataPreferences {
    func string(forKey key: String) -> String? { object(forKey: key) as? String }
    func data(forKey key: String) -> Data? { object(forKey: key) as? Data }
    func bool(forKey key: String) -> Bool { (object(forKey: key) as? NSNumber)?.boolValue ?? false }
    func integer(forKey key: String) -> Int { (object(forKey: key) as? NSNumber)?.intValue ?? 0 }
    func double(forKey key: String) -> Double { (object(forKey: key) as? NSNumber)?.doubleValue ?? 0 }

    func persist(_ changes: [String: Any]) throws {
        if let store = self as? UserDataStore {
            try store.merge(changes)
        } else {
            let previous = dictionaryRepresentation()
            for (key, value) in changes { set(value, forKey: key) }
            guard synchronize() else {
                for key in changes.keys { set(previous[key], forKey: key) }
                _ = synchronize()
                throw CocoaError(.fileWriteUnknown)
            }
        }
    }
}

final class UserDataStore: UserDataPreferences, @unchecked Sendable {
    static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DayPerk/UserData", isDirectory: true)
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.dayperk.mac", isDirectory: true)
    static let shared = UserDataStore(directory: directory, legacy: UserDefaults.standard)

    let directory: URL
    private let file: URL
    private var previousFile: URL { directory.appendingPathComponent("settings.previous.plist") }
    var domainsDirectory: URL { directory.appendingPathComponent("Domains", isDirectory: true) }
    private var values: [String: Any] = [:]
    private var mirrored: [String: Any] = [:]
    private let migrations: [StorageMigration]
    private let lock = NSRecursiveLock()
    private var writingDeferred = false
    private(set) var lockedKeys: Set<String> = []
    private(set) var readError: Error?
    private(set) var recoveredUnreadableFile: URL?
    private(set) var writeError: Error?

    init(directory: URL, legacy: UserDefaults? = nil, migrations: [StorageMigration] = StorageMigration.all) {
        self.directory = directory
        self.migrations = migrations
        file = directory.appendingPathComponent("settings.plist")
        do {
            try LocalDataSchema.prepare(directory: directory)
            let mirrors = readMirrors()
            mirrored = mirrors.values
            if FileManager.default.fileExists(atPath: file.path) {
                let data = try Data(contentsOf: file)
                if let saved = Self.settings(from: data) {
                    values = saved
                    try? data.write(to: previousFile, options: .atomic)
                    syncMirrors()
                } else {
                    let stamp = "\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8))"
                    let preserved = directory.appendingPathComponent("settings.unreadable-\(stamp).plist")
                    try FileManager.default.copyItem(at: file, to: preserved)
                    for damaged in mirrors.damaged {
                        try FileManager.default.copyItem(at: damaged, to: directory.appendingPathComponent(
                            "domain-" + damaged.deletingPathExtension().lastPathComponent + ".unreadable-\(stamp).plist"))
                    }
                    let previous = (try? Data(contentsOf: previousFile)).flatMap(Self.settings(from:)) ?? [:]
                    values = previous.merging(mirrors.values) { _, mirror in mirror }
                    recoveredUnreadableFile = preserved
                    try flush()
                }
            } else if !mirrors.values.isEmpty {
                values = mirrors.values
                try flush()
            } else {
                values = legacy?.dictionaryRepresentation().filter { AppDataBackup.keys.contains($0.key) } ?? [:]
                let oldImage = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("DayPerk/Appearance/background.png")
                let image = directory.appendingPathComponent("Appearance/background.png")
                if legacy != nil, FileManager.default.fileExists(atPath: oldImage.path), !FileManager.default.fileExists(atPath: image.path) {
                    try FileManager.default.createDirectory(at: image.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: oldImage, to: image)
                }
                try flush()
            }
            applyMigrations()
        } catch { readError = error }
    }

    private static func settings(from data: Data) -> [String: Any]? {
        (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }

    func object(forKey key: String) -> Any? { lock.lock(); defer { lock.unlock() }; return values[key] }
    func dictionaryRepresentation() -> [String: Any] { lock.lock(); defer { lock.unlock() }; return values }
    func persistentDomain(forName: String) -> [String: Any]? { dictionaryRepresentation() }
    func set(_ value: Any?, forKey key: String) {
        lock.lock(); defer { lock.unlock() }
        guard !lockedKeys.contains(key) else { return }
        values[key] = value
        stampVersion(of: key)
        _ = synchronize()
    }
    func removeObject(forKey key: String) { set(nil, forKey: key) }
    func setPersistentDomain(_ domain: [String: Any], forName: String) {
        lock.lock(); defer { lock.unlock() }
        values = domain
        _ = synchronize()
        applyMigrations()
    }
    func replace(with replacement: [String: Any]) throws {
        lock.lock(); defer { lock.unlock() }
        let previous = values
        values = replacement
        do { try flush(); writeError = nil }
        catch { values = previous; throw error }
        applyMigrations()
    }
    func merge(_ changes: [String: Any]) throws {
        lock.lock(); defer { lock.unlock() }
        let previous = values
        for (key, value) in changes where !lockedKeys.contains(key) {
            values[key] = value
            stampVersion(of: key)
        }
        do { try flush(); writeError = nil }
        catch { values = previous; throw error }
    }
    @discardableResult func synchronize() -> Bool {
        do { try flush(); writeError = nil; return true }
        catch {
            let firstFailure = writeError == nil
            writeError = error
            if firstFailure {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .dayPerkStorageFailed, object: error)
                }
            }
            return false
        }
    }
    func performAtomicUpdate(_ update: () throws -> Void, rollback: () -> Void) throws {
        lock.lock(); defer { lock.unlock() }
        let previous = values
        writingDeferred = true
        do {
            try update()
            writingDeferred = false
            try flush()
        } catch {
            values = previous; writingDeferred = true
            rollback()
            values = previous; writingDeferred = false
            throw error
        }
    }
    func flush() throws {
        lock.lock(); defer { lock.unlock() }
        if writingDeferred { return }
        if let readError { throw readError }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try Self.write(PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0), to: file)
        syncMirrors()
    }

    private static func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func mirrorURL(for key: String) -> URL {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return domainsDirectory.appendingPathComponent((key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key) + ".plist")
    }

    private func readMirrors() -> (values: [String: Any], damaged: [URL]) {
        guard let files = try? FileManager.default.contentsOfDirectory(at: domainsDirectory, includingPropertiesForKeys: nil) else { return ([:], []) }
        var result: [String: Any] = [:], damaged: [URL] = []
        for url in files where url.pathExtension == "plist" {
            if let entry = (try? Data(contentsOf: url)).flatMap(Self.settings(from:)), entry.count == 1, let (key, value) = entry.first,
               mirrorURL(for: key).lastPathComponent == url.lastPathComponent {
                result[key] = value
            } else { damaged.append(url) }
        }
        return (result, damaged)
    }

    private func syncMirrors() {
        guard (try? FileManager.default.createDirectory(at: domainsDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])) != nil else { return }
        for (key, value) in values where !((mirrored[key] as AnyObject?)?.isEqual(value) ?? false) {
            guard let data = try? PropertyListSerialization.data(fromPropertyList: [key: value], format: .binary, options: 0),
                  (try? Self.write(data, to: mirrorURL(for: key))) != nil else { continue }
            mirrored[key] = value
        }
        for key in Array(mirrored.keys) where values[key] == nil {
            let url = mirrorURL(for: key)
            if FileManager.default.fileExists(atPath: url.path), (try? FileManager.default.removeItem(at: url)) == nil { continue }
            mirrored[key] = nil
        }
    }

    private func stampVersion(of key: String) {
        guard values[key] != nil else { return }
        let version = StorageMigration.supportedVersion(of: key, in: migrations)
        var versions = values[StorageKeys.versions] as? [String: Int] ?? [:]
        guard versions[key] ?? 1 != version else { return }
        versions[key] = version
        values[StorageKeys.versions] = versions
    }

    private func applyMigrations() {
        var versions = values[StorageKeys.versions] as? [String: Int] ?? [:]
        lockedKeys = Set(versions.filter { values[$0.key] != nil && $0.value > StorageMigration.supportedVersion(of: $0.key, in: migrations) }.map(\.key))
        for key in Set(migrations.map(\.key)).subtracting(lockedKeys) {
            guard var value = values[key] else { continue }
            let original = versions[key] ?? 1
            var version = original, changes: [String: Any] = [:]
            do {
                while let step = migrations.first(where: { $0.key == key && $0.from == version }) {
                    let backup = key + ".v\(version)"
                    if values[backup] == nil { changes[backup] = value }
                    value = try step.migrate(value)
                    version += 1
                }
            } catch { continue }
            guard version != original else { continue }
            versions[key] = version
            changes[key] = value
            changes[StorageKeys.versions] = versions
            try? merge(changes)
        }
    }
}

extension Notification.Name {
    static let dayPerkStorageFailed = Notification.Name("DayPerkStorageFailed")
}
