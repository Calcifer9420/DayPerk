import AppKit
import Foundation
import Testing
@testable import DayPerk

struct UserDataStoreTests {
    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-storage-" + UUID().uuidString)
    }

    @MainActor @Test func idleStatusTicksDoNotRewriteStorageAndBackgroundWritesLand() throws {
        let folder = directory()
        let store = UserDataStore(directory: folder)
        let settings = folder.appendingPathComponent("settings.plist")
        let controller = WorkStatusController(defaults: store)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        controller.setEnabled(true, at: start)
        controller.updateWorking(false, at: start)
        controller.updateWorking(false, at: start.addingTimeInterval(1))
        store.waitForBackgroundWrites()
        let written = try FileManager.default.attributesOfItem(atPath: settings.path)[.modificationDate] as? Date
        let stored = store.data(forKey: WorkStatusController.storageKey)
        #expect(stored != nil)
        for second in 2...30 { controller.updateWorking(false, at: start.addingTimeInterval(Double(second))) }
        store.waitForBackgroundWrites()
        #expect(store.data(forKey: WorkStatusController.storageKey) == stored)
        #expect(try FileManager.default.attributesOfItem(atPath: settings.path)[.modificationDate] as? Date == written)
        controller.updateWorking(true, at: start.addingTimeInterval(40))
        controller.updateWorking(true, at: start.addingTimeInterval(55))
        store.waitForBackgroundWrites()
        let reopened = UserDataStore(directory: folder)
        #expect(reopened.data(forKey: WorkStatusController.storageKey) == store.data(forKey: WorkStatusController.storageKey))
        #expect(reopened.data(forKey: WorkStatusController.storageKey) != stored)
    }

    @Test func migrationKeepsOriginalAndDoesNotReimportOldSettings() throws {
        let legacy = try #require(TemporaryTestDefaults(domain: "app.dayperk.tests.migration." + UUID().uuidString))
        legacy.set(114_514, forKey: "dayperkBaseSalary")
        legacy.set("zh-Hans", forKey: "appLanguage")
        legacy.set("private", forKey: "unrelatedCredential")
        let folder = directory()
        let first = UserDataStore(directory: folder, legacy: legacy)
        #expect(first.readError == nil)
        #expect(first.double(forKey: "dayperkBaseSalary") == 114_514)
        #expect(first.object(forKey: "unrelatedCredential") == nil)
        first.set(120_000, forKey: "dayperkBaseSalary")
        let reopened = UserDataStore(directory: folder, legacy: legacy)
        #expect(reopened.double(forKey: "dayperkBaseSalary") == 120_000)
        #expect(legacy.double(forKey: "dayperkBaseSalary") == 114_514)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("settings.plist").path))
    }

    @MainActor @Test func exportedFileRestoresSettingsLedgersLeaveAndBackgroundAfterReopening() throws {
        let folder = directory(), restoredFolder = directory()
        let source = UserDataStore(directory: folder)
        let imageURL = folder.appendingPathComponent("Appearance/background.png")
        let appearance = AppearanceSettings(defaults: source, imageURL: imageURL)
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 4, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        try FileManager.default.createDirectory(at: imageURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try png.write(to: imageURL)
        appearance.select(.purple)
        source.set("de", forKey: "appLanguage")
        source.set(114_514, forKey: "dayperkBaseSalary")
        source.set("SG", forKey: "dayperkPayrollRegion")
        source.set("Asia/Singapore", forKey: "dayperkWorkTimeZone")
        source.set(true, forKey: "hideAmountWhenPaused")
        source.set(2, forKey: "amountDecimalPlaces")
        let policy = try #require(PayrollCatalog.bundled.policies.first { $0.id == "sg-singapore" })
        var input = RegionalPayInput(); input.amount = 114_514; input.choices["cpfStatus"] = "foreigner"
        source.set(try JSONEncoder().encode(input), forKey: "dayperkRegionalPayInput")
        source.set(try JSONEncoder().encode(policy), forKey: "dayperkRegionalPolicy")
        source.set(try JSONEncoder().encode(WorkAutomationRules()), forKey: "dayperkAutomationRules")
        var rhythm = WorkRhythm()
        rhythm.scheduleRules = [WorkScheduleRule(weekdays: [6]), WorkScheduleRule(weekdays: [4], intervalWeeks: 2, anchorDay: "2026-11-02")]
        source.set(try JSONEncoder().encode(rhythm), forKey: "dayperkWorkRhythm")
        let benefits = [WithdrawableBenefit(name: "Savings withdrawal", monthlyAmount: 120, includeInRate: false),
            WithdrawableBenefit(name: "Available allowance", monthlyAmount: 80, showInEstimate: false)]
        try RegionalPayrollSettings(defaults: source).saveBenefits(benefits, region: .singapore, currency: "SGD")
        var state = WorkTrackingState()
        state.days = [WorkDayTotal(id: "2026-11-24", seconds: 18_000, earned: 800, ratePerSecond: 800 / 18_000, expectedIncome: 1200, currencyCode: "SGD")]
        source.set(try JSONEncoder().encode(state), forKey: "manualWorkTrackingV1")
        var statuses = WorkStatusData(); statuses.enabled = true
        statuses.definitions.append(WorkStatusDefinition(id: UUID().uuidString, name: "회의", colorHex: "33BBDD80"))
        source.set(try JSONEncoder().encode(statuses), forKey: WorkStatusController.storageKey)
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Asia/Singapore")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 11, day: 24))!
        let request = LeaveRequest(base: LeaveRange(start: day, end: day))
        source.set(try JSONEncoder().encode([request]), forKey: LeaveRequests.storageKey)
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: imageURL)
        let export = folder.appendingPathComponent("verification.dayperk.json")
        try AppDataBackup.encoded(archive).write(to: export, options: .atomic)
        let imported = try AppDataBackup.read(export)
        let target = UserDataStore(directory: restoredFolder)
        target.set(1, forKey: "dayperkBaseSalary"); target.set(true, forKey: "dayperkLinkCaffeine")
        let restoredImage = restoredFolder.appendingPathComponent("Appearance/background.png")
        try AppDataBackup.restore(imported, defaults: target, backgroundURL: restoredImage)
        let reopened = UserDataStore(directory: restoredFolder)
        let before = try AppDataBackup.validate(archive)
        let after = try AppDataBackup.validate(AppDataBackup.create(defaults: reopened, backgroundURL: restoredImage))
        #expect(NSDictionary(dictionary: before).isEqual(to: after))
        #expect(try Data(contentsOf: restoredImage) == png)
        #expect(reopened.object(forKey: "dayperkLinkCaffeine") == nil)
        #expect(RegionalPayrollSettings(defaults: reopened).input == input)
        #expect(RegionalPayrollSettings(defaults: reopened).withdrawableBenefits(region: .singapore, currency: "SGD") == benefits)
        #expect(try JSONDecoder().decode(WorkRhythm.self, from: #require(reopened.data(forKey: "dayperkWorkRhythm"))) == rhythm)
        #expect(!LocalPreviewMode.requiresInitialSeed(defaults: reopened, bundleID: LocalPreviewMode.bundleIdentifier))
        #expect(WorkStatusController(defaults: reopened).data == statuses)
        #expect(AppearanceSettings(defaults: reopened, imageURL: restoredImage).theme == .purple)
    }

    @Test func corruptStoreKeepsTheDamagedCopyAndRestoresThePreviousLaunch() throws {
        let folder = directory()
        let first = UserDataStore(directory: folder)
        first.set("en", forKey: "appLanguage")
        _ = UserDataStore(directory: folder)
        let file = folder.appendingPathComponent("settings.plist"), original = Data("corrupt".utf8)
        try original.write(to: file)
        let store = UserDataStore(directory: folder)
        #expect(store.readError == nil)
        #expect(store.string(forKey: "appLanguage") == "en")
        let preserved = try #require(store.recoveredUnreadableFile)
        #expect(try Data(contentsOf: preserved) == original)
        try store.persist(["dayperkBaseSalary": 1])
        #expect(UserDataStore(directory: folder).double(forKey: "dayperkBaseSalary") == 1)
    }

    @Test func corruptStoreWithoutAnyIntactCopyStartsEmptyAndKeepsTheDamagedCopy() throws {
        let folder = directory()
        UserDataStore(directory: folder).set("en", forKey: "appLanguage")
        try FileManager.default.removeItem(at: folder.appendingPathComponent("Domains"))
        let original = Data("corrupt".utf8)
        try original.write(to: folder.appendingPathComponent("settings.plist"))
        let store = UserDataStore(directory: folder)
        #expect(store.readError == nil)
        #expect(store.object(forKey: "appLanguage") == nil)
        #expect(try Data(contentsOf: #require(store.recoveredUnreadableFile)) == original)
    }

    @Test func previewSeedsOnlyAnEntirelyEmptyStoreAndNeverReplacesPreferences() throws {
        let folder = directory(), store = UserDataStore(directory: folder)
        #expect(LocalPreviewMode.requiresInitialSeed(defaults: store, bundleID: LocalPreviewMode.bundleIdentifier))
        #expect(!LocalPreviewMode.requiresInitialSeed(defaults: store, bundleID: "com.mini.Paytick.Paytick"))
        store.set("de", forKey: "appLanguage")
        #expect(!LocalPreviewMode.requiresInitialSeed(defaults: store, bundleID: LocalPreviewMode.bundleIdentifier))
        var rhythm = WorkRhythm()
        rhythm.scheduleRules = [WorkScheduleRule(weekdays: [6]), WorkScheduleRule(weekdays: [4], intervalWeeks: 2, anchorDay: "2026-11-02")]
        try store.persist(["dayperkWorkRhythm": JSONEncoder().encode(rhythm)])
        let reopened = UserDataStore(directory: folder)
        #expect(reopened.string(forKey: "appLanguage") == "de")
        #expect(try JSONDecoder().decode(WorkRhythm.self, from: #require(reopened.data(forKey: "dayperkWorkRhythm"))) == rhythm)
        #expect(!LocalPreviewMode.requiresInitialSeed(defaults: reopened, bundleID: LocalPreviewMode.bundleIdentifier))
    }
}

import CryptoKit

extension UserDataStoreTests {
    @Test func passwordBackupTransfersBetweenIndependentVaults() throws {
        let first = LocalVault(key: SymmetricKey(size: .bits256))
        let second = LocalVault(key: SymmetricKey(size: .bits256))
        let source = UserDataStore(directory: directory(), vault: first)
        let destination = UserDataStore(directory: directory(), vault: second)
        source.set(43210, forKey: "dayperkBaseSalary")
        source.set("Asia/Shanghai", forKey: "dayperkWorkTimeZone")
        source.set("private-token", forKey: "store.session")
        destination.set("local-only", forKey: "store.session")
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: source.directory.appendingPathComponent("none"))
        let url = source.directory.appendingPathComponent("move.dayperk.json")
        let password = "跨版本恢复 démo " + UUID().uuidString
        let bytes = try AppDataBackup.portable(archive, password: password)
        #expect(try AppDataBackup.portable(archive, password: password) != bytes)
        #expect(throws: (any Error).self) { try AppDataBackup.portable(archive, password: "short") }
        try bytes.write(to: url)
        #expect(throws: AppDataBackup.PasswordRequired.self) { try AppDataBackup.read(url, vault: second) }
        #expect(throws: (any Error).self) { try AppDataBackup.read(url, vault: first, password: password + "x") }
        let restored = try AppDataBackup.read(url, vault: nil, password: password.decomposedStringWithCanonicalMapping)
        try AppDataBackup.restore(restored, defaults: destination, backgroundURL: destination.directory.appendingPathComponent("none"))
        let reopened = UserDataStore(directory: destination.directory, vault: second)
        #expect(reopened.double(forKey: "dayperkBaseSalary") == 43210)
        #expect(reopened.string(forKey: "dayperkWorkTimeZone") == "Asia/Shanghai")
        #expect(reopened.string(forKey: "store.session") == "local-only")
        #expect(UserDataStore(directory: destination.directory, vault: first).readError != nil)
        var damaged = bytes
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: url)
        #expect(throws: (any Error).self) { try AppDataBackup.read(url, vault: second, password: password) }
        try AppDataBackup.encoded(archive).write(to: url)
        #expect(throws: (any Error).self) { try AppDataBackup.read(url, vault: nil, password: password) }
    }

    @Test func encryptedMigrationAndRecovery() throws {
        let folder = directory()
        let old = UserDataStore(directory: folder)
        old.set(43210, forKey: "dayperkBaseSalary")
        let vault = LocalVault(key: SymmetricKey(size: .bits256))
        let archive = try AppDataBackup.create(defaults: old, backgroundURL: folder.appendingPathComponent("none"))
        let backups = folder.appendingPathComponent("Backups")
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        let backup = backups.appendingPathComponent("old.dayperk")
        try AppDataBackup.encoded(archive).write(to: backup)
        let migrated = UserDataStore(directory: folder, vault: vault)
        #expect(migrated.readError == nil)
        #expect(migrated.double(forKey: "dayperkBaseSalary") == 43210)
        let file = folder.appendingPathComponent("settings.plist")
        for url in [file, migrated.mirrorURL(for: "dayperkBaseSalary"), folder.appendingPathComponent("settings.previous.plist"), backup] {
            #expect(try Data(contentsOf: url).starts(with: LocalVault.magic))
        }
        for source in [folder, file, backup] {
            let restored = try AppDataBackup.validate(AppDataBackup.read(source, vault: vault))
            #expect(restored["dayperkBaseSalary"] as? Int == 43210)
        }
        migrated.set(1234, forKey: "dayperkBaseSalary")
        #expect(UserDataStore(directory: folder, vault: vault).double(forKey: "dayperkBaseSalary") == 1234)
        var data = try Data(contentsOf: file)
        let wrong = UserDataStore(directory: folder, vault: LocalVault(key: SymmetricKey(size: .bits256)))
        #expect(wrong.readError != nil)
        #expect(throws: Error.self) { try wrong.flush() }
        #expect(try Data(contentsOf: file) == data)
        data[data.count - 1] ^= 1
        try data.write(to: file)
        #expect(UserDataStore(directory: folder, vault: vault).readError != nil)
        #expect(try Data(contentsOf: file) == data)
    }
}
