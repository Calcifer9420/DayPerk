import Foundation

final class UserDefaultsRepository<T: Codable> {
    private let keyPrefix: String
    init(keyPrefix: String) { self.keyPrefix = keyPrefix }

    func save(_ entity: T, key: String) throws {
        UserDataStore.shared.set(try JSONEncoder().encode(entity), forKey: keyPrefix + key)
    }

    func load(key: String) -> T? {
        UserDataStore.shared.stored(T.self, forKey: keyPrefix + key)
    }
}

final class RepositoryManager {
    static let shared = RepositoryManager()
    let userProfileRepository = UserDefaultsRepository<SalaryProfile>(keyPrefix: "userProfile_")
    let workScheduleRepository = UserDefaultsRepository<ReferenceSchedule>(keyPrefix: "workSchedule_")
}
