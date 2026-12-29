import Foundation
import Testing

final class TemporaryTestDefaults: UserDefaults, @unchecked Sendable {
    let domain: String
    let path: String
    private let folder: URL

    init?(domain: String) {
        guard UUID(uuidString: String(domain.suffix(36))) != nil else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-defaults-" + UUID().uuidString, isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else { return nil }
        self.domain = domain
        self.folder = folder
        path = folder.appendingPathComponent(domain).path
        super.init(suiteName: path)
    }

    private func resolved(_ name: String) -> String { name == domain ? path : name }
    override func persistentDomain(forName domainName: String) -> [String: Any]? { super.persistentDomain(forName: resolved(domainName)) }
    override func setPersistentDomain(_ domain: [String: Any], forName domainName: String) { super.setPersistentDomain(domain, forName: resolved(domainName)) }
    override func removePersistentDomain(forName domainName: String) { super.removePersistentDomain(forName: resolved(domainName)) }

    deinit {
        super.removePersistentDomain(forName: path)
        try? FileManager.default.removeItem(at: folder)
    }
}

struct TemporaryTestDefaultsTests {
    @Test func onlyOwnRandomizedDomainIsClearedAndNothingIsLeftInPreferences() throws {
        let name = "app.dayperk.tests.cleanup." + UUID().uuidString
        let preferences = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/" + name + ".plist")
        var path = ""
        try autoreleasepool {
            let writer = try #require(TemporaryTestDefaults(domain: name))
            path = writer.path
            writer.set(42, forKey: "fixture")
            #expect(try #require(UserDefaults(suiteName: writer.path)).integer(forKey: "fixture") == 42)
            #expect(writer.persistentDomain(forName: name)?["fixture"] as? Int == 42)
        }
        #expect(!FileManager.default.fileExists(atPath: URL(fileURLWithPath: path).deletingLastPathComponent().path))
        #expect(!FileManager.default.fileExists(atPath: preferences.path))
        #expect(TemporaryTestDefaults(domain: "app.dayperk.mac") == nil)
    }
}
