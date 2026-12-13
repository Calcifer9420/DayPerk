import Foundation
import Testing

final class TemporaryTestDefaults: UserDefaults, @unchecked Sendable {
    let domain: String

    init?(domain: String) {
        guard UUID(uuidString: String(domain.suffix(36))) != nil else { return nil }
        self.domain = domain
        super.init(suiteName: domain)
    }

    deinit { removePersistentDomain(forName: domain) }
}

struct TemporaryTestDefaultsTests {
    @Test func onlyOwnRandomizedDomainIsCleared() throws {
        let name = "app.dayperk.tests.cleanup." + UUID().uuidString
        let reader = try #require(UserDefaults(suiteName: name))
        try autoreleasepool {
            let writer = try #require(TemporaryTestDefaults(domain: name))
            writer.set(42, forKey: "fixture")
            #expect(reader.integer(forKey: "fixture") == 42)
        }
        #expect(reader.object(forKey: "fixture") == nil)
        #expect(TemporaryTestDefaults(domain: "app.dayperk.mac") == nil)
    }
}
