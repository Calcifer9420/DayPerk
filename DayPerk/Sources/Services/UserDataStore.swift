import Foundation
import CryptoKit
import Security

struct LocalVault {
    static let magic = Data("DayPerk.GCM.1:".utf8)
    let key: SymmetricKey

    static func load(create: Bool) throws -> LocalVault {
        let service = (Bundle.main.bundleIdentifier ?? "app.dayperk.mac") + ".data.v1"
        var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "local"]
        #if DAYPERK_APP_STORE && !DAYPERK_LOCAL_PREVIEW
        if Bundle.main.bundleIdentifier == "app.dayperk.mac" { query[kSecUseDataProtectionKeychain] = true }
        #endif
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query.merging([kSecReturnData: true]) { _, v in v } as CFDictionary, &item)
        if status == errSecItemNotFound && create {
            let raw = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            let result = SecItemAdd(query.merging([kSecValueData: raw, kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { _, v in v } as CFDictionary, nil)
            guard result == errSecSuccess || result == errSecDuplicateItem else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(result)) }
            return try load(create: false)
        }
        guard status == errSecSuccess, let data = item as? Data, data.count == 32 else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status == errSecSuccess ? errSecDecode : status))
        }
        return LocalVault(key: SymmetricKey(data: data))
    }

    func seal(_ bytes: Data, purpose: String) throws -> Data {
        let box = try AES.GCM.seal(bytes, using: key, authenticating: Data(purpose.utf8))
        guard let combined = box.combined else { throw CocoaError(.fileWriteUnknown) }
        return Self.magic + combined
    }

    func open(_ bytes: Data, purpose: String) throws -> Data {
        guard bytes.starts(with: Self.magic) else { throw CocoaError(.fileReadCorruptFile) }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: bytes.dropFirst(Self.magic.count)), using: key, authenticating: Data(purpose.utf8))
    }

    static func imageData(_ bytes: Data, vault: LocalVault?) throws -> Data {
        try vault?.seal(bytes, purpose: "image") ?? bytes
    }

    static func readImage(_ url: URL, vault: LocalVault?) throws -> Data {
        let attributes = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
              (attributes.fileSize ?? Int.max) <= 51 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
        let bytes = try Data(contentsOf: url)
        guard bytes.starts(with: magic) else { return bytes }
        guard let vault else { throw CocoaError(.fileReadNoPermission) }
        return try vault.open(bytes, purpose: "image")
    }

    func migrate(_ url: URL, purpose: String) throws {
        let attrs = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink != true else { throw CocoaError(.fileReadNoPermission) }
        let bytes = try Data(contentsOf: url)
        if bytes.starts(with: Self.magic) { return }
        let encrypted = try seal(bytes, purpose: purpose)
        guard try open(encrypted, purpose: purpose) == bytes else { throw CocoaError(.fileWriteUnknown) }
        try encrypted.write(to: url, options: .atomic)
    }
}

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
    static let isTestHost: Bool = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil ||
            ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil { return true }
        if let id = Bundle.main.bundleIdentifier,
           id.hasPrefix("app.dayperk.tests.") || id.hasPrefix("app.dayperk.documentation.") {
            return true
        }
        #endif
        return false
    }()
    private static let testVault = isTestHost ? LocalVault(key: SymmetricKey(size: .bits256)) : nil
    static let directory: URL = {
        if testVault != nil {
            return FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DayPerk/UserData", isDirectory: true)
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "app.dayperk.mac", isDirectory: true)
    }()
    static let shared = UserDataStore(directory: directory, legacy: isTestHost ? nil : UserDefaults.standard, protected: true, vault: testVault)
    private(set) var vault: LocalVault?

    let directory: URL
    private let file: URL
    private var previousFile: URL { directory.appendingPathComponent("settings.previous.plist") }
    var domainsDirectory: URL { directory.appendingPathComponent("Domains", isDirectory: true) }
    private var values: [String: Any] = [:]
    private var mirrored: [String: Any] = [:]
    private let migrations: [StorageMigration]
    private let lock = NSRecursiveLock()
    private let writer = DispatchQueue(label: "app.dayperk.storage.writer", qos: .utility)
    private var writeTicket = 0
    private var writingDeferred = false
    private(set) var lockedKeys: Set<String> = []
    private(set) var readError: Error?
    private(set) var recoveredUnreadableFile: URL?
    private(set) var writeError: Error?

    init(directory: URL, legacy: UserDefaults? = nil, migrations: [StorageMigration] = StorageMigration.all, protected: Bool = false, vault: LocalVault? = nil) {
        self.directory = directory
        self.migrations = migrations
        file = directory.appendingPathComponent("settings.plist")
        do {
            try LocalDataSchema.prepare(directory: directory)
            if protected || vault != nil {
                let fm = FileManager.default
                let schemaURL = directory.appendingPathComponent("schema.json")
                var schema = try JSONDecoder().decode(LocalDataSchema.self, from: Data(contentsOf: schemaURL))
                let migrating = schema.requiredCapabilities.isEmpty
                let existing = try fm.fileExists(atPath: file.path) ? Data(contentsOf: file) : Data()
                let active = try vault ?? LocalVault.load(create: migrating && !existing.starts(with: LocalVault.magic))
                self.vault = active
                if migrating {
                    for (base, ext, purpose) in [(directory, ".plist", "settings"), (directory, ".dayperk.json", "archive"),
                                                 (directory.appendingPathComponent("Appearance"), ".png", "image"), (domainsDirectory, ".plist", "domain"), (directory.appendingPathComponent("Backups"), ".dayperk", "archive")] where fm.fileExists(atPath: base.path) {
                        guard try base.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw CocoaError(.fileReadNoPermission) }
                        for url in try fm.contentsOfDirectory(at: base, includingPropertiesForKeys: nil) where url.lastPathComponent.hasSuffix(ext) {
                            try active.migrate(url, purpose: purpose)
                        }
                    }
                    schema.requiredCapabilities = ["aes-gcm-v1"]
                    try JSONEncoder().encode(schema).write(to: schemaURL, options: .atomic)
                }
            }
            let mirrors = readMirrors()
            if self.vault != nil && !FileManager.default.fileExists(atPath: file.path) && !mirrors.damaged.isEmpty {
                throw CocoaError(.fileReadCorruptFile)
            }
            mirrored = mirrors.values
            if FileManager.default.fileExists(atPath: file.path) {
                let data = try Data(contentsOf: file)
                if let saved = Self.settings(from: try decode(data, purpose: "settings")) {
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
                    let previous = (try? decode(Data(contentsOf: previousFile), purpose: "settings")).flatMap(Self.settings(from:)) ?? [:]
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
                    try LocalVault.imageData(Data(contentsOf: oldImage), vault: self.vault).write(to: image, options: .atomic)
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
    func setInBackground(_ value: Any?, forKey key: String) {
        lock.lock(); defer { lock.unlock() }
        guard !lockedKeys.contains(key) else { return }
        values[key] = value
        stampVersion(of: key)
        writeTicket += 1
        let ticket = writeTicket
        writer.async { [weak self] in
            guard let self else { return }
            self.lock.lock(); defer { self.lock.unlock() }
            guard ticket == self.writeTicket else { return }
            _ = self.synchronize()
        }
    }

    func waitForBackgroundWrites() { writer.sync {} }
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
        writeTicket += 1
        if let readError { throw readError }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try write(PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0), to: file)
        syncMirrors()
    }

    private func decode(_ bytes: Data, purpose: String) throws -> Data {
        try vault?.open(bytes, purpose: purpose) ?? bytes
    }

    private func write(_ bytes: Data, to url: URL) throws {
        let data = try vault?.seal(bytes, purpose: url == file ? "settings" : "domain") ?? bytes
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
            if let entry = (try? decode(Data(contentsOf: url), purpose: "domain")).flatMap(Self.settings(from:)), entry.count == 1, let (key, value) = entry.first,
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
                  (try? write(data, to: mirrorURL(for: key))) != nil else { continue }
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
