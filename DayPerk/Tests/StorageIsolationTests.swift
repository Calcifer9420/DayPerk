import AppKit
import Foundation
import Testing
@testable import DayPerk

struct StorageIsolationTests {
    private final class Folder {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-isolation-" + UUID().uuidString)
        deinit { try? FileManager.default.removeItem(at: url) }
        func store(migrations: [StorageMigration] = []) -> UserDataStore { UserDataStore(directory: url, migrations: migrations) }
        var settings: URL { url.appendingPathComponent("settings.plist") }
    }

    private func json(_ text: String) -> Data { Data(text.utf8) }
    private func plist(_ url: URL) throws -> [String: Any] {
        try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
    }
    private func sidecar(_ store: UserDataStore, _ key: String) throws -> [QuarantinedRecord] {
        try JSONDecoder().decode([QuarantinedRecord].self, from: #require(store.data(forKey: key + StorageKeys.quarantineSuffix)))
    }

    @Test func wholeFileCorruptionRecoversEveryDomainFromItsOwnCopy() throws {
        let folder = Folder()
        let first = folder.store()
        first.set("en", forKey: "appLanguage")
        _ = folder.store()
        first.set(4200, forKey: "dayperkBaseSalary")
        first.set("ja", forKey: "appLanguage")
        let damaged = Data("not a plist".utf8)
        try damaged.write(to: folder.settings)
        let store = folder.store()
        #expect(store.readError == nil)
        #expect(store.string(forKey: "appLanguage") == "ja")
        #expect(store.double(forKey: "dayperkBaseSalary") == 4200)
        #expect(try Data(contentsOf: #require(store.recoveredUnreadableFile)) == damaged)
        #expect(try plist(folder.settings)["appLanguage"] as? String == "ja")
    }

    @Test func tornWritesAffectOnlyTheTornFile() throws {
        let folder = Folder()
        let store = folder.store()
        store.set(4200, forKey: "dayperkBaseSalary")
        store.set("de", forKey: "appLanguage")
        let mirror = store.mirrorURL(for: "appLanguage")
        let complete = try Data(contentsOf: mirror)
        try complete.prefix(complete.count / 2).write(to: mirror)
        let intactMain = folder.store()
        #expect(intactMain.string(forKey: "appLanguage") == "de")
        #expect(try Data(contentsOf: mirror) == complete)
        intactMain.set(5000, forKey: "dayperkBaseSalary")
        intactMain.set("fr", forKey: "appLanguage")
        let newer = try Data(contentsOf: mirror)
        try newer.prefix(newer.count / 2).write(to: mirror)
        let main = try Data(contentsOf: folder.settings)
        try main.prefix(main.count / 2).write(to: folder.settings)
        let recovered = folder.store()
        #expect(recovered.readError == nil)
        #expect(recovered.double(forKey: "dayperkBaseSalary") == 5000)
        #expect(recovered.string(forKey: "appLanguage") == "de")
        let kept = try FileManager.default.contentsOfDirectory(atPath: folder.url.path).filter { $0.hasPrefix("domain-appLanguage.unreadable-") }
        #expect(kept.count == 1)
    }

    @Test func rootDomainsDecodeWhenEveryFieldIsMissing() throws {
        let empty = json("{}")
        _ = try JSONDecoder().decode(WorkTrackingState.self, from: empty)
        _ = try JSONDecoder().decode(WorkStatusData.self, from: empty)
        _ = try JSONDecoder().decode(RewardGoalsData.self, from: empty)
        _ = try JSONDecoder().decode(PayrollTemplateLibrary.self, from: empty)
        _ = try JSONDecoder().decode(WorkAutomationRules.self, from: empty)
        _ = try JSONDecoder().decode(PaydayRule.self, from: empty)
        _ = try JSONDecoder().decode(WorkRhythm.self, from: empty)
        _ = try JSONDecoder().decode(LeaveGainPolicy.self, from: empty)
        _ = try JSONDecoder().decode(RegionalPayInput.self, from: empty)
        _ = try JSONDecoder().decode(BackgroundPreferences.self, from: empty)
        _ = try JSONDecoder().decode(PayrollPolicy.self, from: empty)
        _ = try JSONDecoder().decode(LeaveDay.self, from: empty)
        let record = try JSONDecoder().decode(RegionalIncomeRecord.self, from: json(#"{"region":"SG","currency":"SGD","month":"2026-11"}"#))
        #expect(record.gross == 0)
    }

    @Test func damagedSchemaDescriptorIsKeptAndDoesNotBlockStartup() throws {
        let folder = Folder()
        folder.store().set("en", forKey: "appLanguage")
        try Data("{".utf8).write(to: folder.url.appendingPathComponent("schema.json"))
        let store = folder.store()
        #expect(store.readError == nil)
        #expect(store.string(forKey: "appLanguage") == "en")
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.url.path).contains { $0.hasPrefix("schema.unreadable-") })
    }

    @Test func oneUnreadableDomainLeavesOthersWorkingAndItsOriginalIsNeverOverwritten() throws {
        let folder = Folder()
        let store = folder.store()
        let garbage = Data("{\"days\": 12".utf8)
        store.set(garbage, forKey: "manualWorkTrackingV1")
        let record = PayrollIncomeRecord(year: 2026, month: 11, isSalary: true, income: 9000, paidTax: 100, employeeDeductions: 900)
        store.set(try JSONEncoder().encode([record]), forKey: "payrollIncomeRecords")
        let tracking = WorkTrackingController(defaults: store, observeSystem: false)
        #expect(tracking.state.days.isEmpty)
        #expect(PayrollDeductionSettings(defaults: store).records == [record])
        tracking.checkpoint()
        let reopened = folder.store()
        let preserved = try #require(reopened.dictionaryRepresentation().first { $0.key.hasPrefix("manualWorkTrackingV1.unreadable.") })
        #expect(preserved.value as? Data == garbage)
        _ = WorkTrackingController(defaults: reopened, observeSystem: false)
        #expect(folder.store().dictionaryRepresentation().keys.filter { $0.hasPrefix("manualWorkTrackingV1.unreadable.") }.count == 1)
        #expect(StorageHealth.issues(in: reopened) == [StorageIssue(key: "manualWorkTrackingV1", kind: .unreadable)])
    }

    @Test func badWorkDaysAreSetAsideAndSurviveLaterSaves() throws {
        let folder = Folder()
        let store = folder.store()
        let bad = #"{"id":7,"seconds":"broken"}"#
        store.set(json(#"{"days":[{"id":"2026-11-02","seconds":3600},"# + bad + #",{"id":"2026-11-03","seconds":7200,"futureField":{"a":1}}],"futureTop":true}"#),
                  forKey: "manualWorkTrackingV1")
        let tracking = WorkTrackingController(defaults: store, observeSystem: false)
        #expect(tracking.state.days.map(\.id) == ["2026-11-02", "2026-11-03"])
        tracking.checkpoint()
        let reopened = folder.store()
        let held = try sidecar(reopened, "manualWorkTrackingV1")
        #expect(held.count == 1 && held[0].path == "days")
        #expect(try held[0].value == JSONDecoder().decode(JSONValue.self, from: json(bad)))
        let saved = try JSONDecoder().decode(WorkTrackingState.self, from: #require(reopened.data(forKey: "manualWorkTrackingV1")))
        #expect(saved.days.map(\.id) == ["2026-11-02", "2026-11-03"])
        let again = WorkTrackingController(defaults: reopened, observeSystem: false)
        again.checkpoint()
        #expect(try sidecar(folder.store(), "manualWorkTrackingV1") == held)
        #expect(StorageHealth.issues(in: reopened) == [StorageIssue(key: "manualWorkTrackingV1", kind: .records(1))])
    }

    @Test func setAsideRecordsReturnOnceTheyCanBeRead() throws {
        let folder = Folder()
        let store = folder.store()
        let good = PayrollIncomeRecord(year: 2026, month: 10, isSalary: true, income: 8000, paidTax: 80, employeeDeductions: 800)
        let later = PayrollIncomeRecord(year: 2026, month: 11, isSalary: true, income: 8100, paidTax: 81, employeeDeductions: 810)
        let raw = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(later))
        store.set(try JSONEncoder().encode([good]), forKey: "payrollIncomeRecords")
        store.set(try JSONEncoder().encode([QuarantinedRecord(path: "", key: nil, value: raw)]), forKey: "payrollIncomeRecords.quarantine")
        #expect(PayrollDeductionSettings(defaults: store).records == [good, later])
        let reopened = folder.store()
        #expect(reopened.object(forKey: "payrollIncomeRecords.quarantine") == nil)
        #expect(try JSONDecoder().decode([PayrollIncomeRecord].self, from: #require(reopened.data(forKey: "payrollIncomeRecords"))) == [good, later])
    }

    @Test func eachCollectionDomainKeepsGoodRecordsAndSetsAsideBadOnes() throws {
        let folder = Folder()
        let store = folder.store()
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let segment = WorkStatusSegment(statusID: "work", start: start, end: start.addingTimeInterval(60))
        let segmentJSON = String(decoding: try JSONEncoder().encode(segment), as: UTF8.self)
        store.set(json(#"{"enabled":true,"segments":["# + segmentJSON + #",{"statusID":"work","start":"bad"}]}"#), forKey: WorkStatusController.storageKey)
        #expect(WorkStatusController(defaults: store).data.segments == [segment])

        let record = PayrollIncomeRecord(year: 2026, month: 9, isSalary: true, income: 1, paidTax: 0, employeeDeductions: 0)
        let recordJSON = String(decoding: try JSONEncoder().encode(record), as: UTF8.self)
        store.set(json("[" + recordJSON + #",{"year":"x"}]"#), forKey: "payrollIncomeRecords")
        #expect(PayrollDeductionSettings(defaults: store).records == [record])

        store.set(json(#"{"2026-11-02":{"morning":"paid"},"2026-11-03":{"morning":42}}"#), forKey: LeaveLedger.storageKey)
        #expect(store.storedMap(LeaveDay.self, forKey: LeaveLedger.storageKey)?.keys.sorted() == ["2026-11-02"])

        store.set(json(#"{"2026-11-07":2,"2026-11-08":"double"}"#), forKey: "dayperkOvertimeDates")
        #expect(store.storedMap(Double.self, forKey: "dayperkOvertimeDates") == ["2026-11-07": 2])

        store.set(json(#"[{"startMinute":720,"endMinute":780},{"startMinute":"noon"}]"#), forKey: "dayperkBreakPeriods")
        #expect(store.storedList(WorkBreak.self, forKey: "dayperkBreakPeriods")?.map(\.startMinute) == [720])

        let regional = RegionalIncomeRecord(region: .singapore, currency: "SGD", month: "2026-11", gross: 100, tax: 1, employeeContributions: 2)
        let regionalJSON = String(decoding: try JSONEncoder().encode(regional), as: UTF8.self)
        store.set(json("[" + regionalJSON + #",{"month":null}]"#), forKey: "dayperkInternationalIncomeRecords")
        #expect(store.storedList(RegionalIncomeRecord.self, forKey: "dayperkInternationalIncomeRecords")?.count == 1)

        let reopened = folder.store()
        let counts = Dictionary(uniqueKeysWithValues: StorageHealth.issues(in: reopened).map { ($0.key, $0.kind) })
        for key in [WorkStatusController.storageKey, "payrollIncomeRecords", LeaveLedger.storageKey, "dayperkOvertimeDates", "dayperkBreakPeriods", "dayperkInternationalIncomeRecords"] {
            #expect(counts[key] == .records(1), "\(key)")
        }
        #expect(try sidecar(reopened, LeaveLedger.storageKey).first?.key == "2026-11-03")
    }

    @Test func unknownFutureFieldsDoNotBreakReadingAndNewerDomainsBecomeReadOnly() throws {
        let folder = Folder()
        let store = folder.store()
        store.set(json(#"{"enabled":true,"handoffSeconds":5,"newFeature":{"x":[1,2]},"segments":[]}"#), forKey: WorkStatusController.storageKey)
        #expect(WorkStatusController(defaults: store).data.enabled)
        #expect(StorageHealth.issues(in: store).isEmpty)
        let newer = json(#"{"days":[],"layout":"v2"}"#)
        store.set(newer, forKey: "manualWorkTrackingV1")
        store.set([ "manualWorkTrackingV1": 2 ], forKey: StorageKeys.versions)
        let reopened = folder.store()
        #expect(reopened.lockedKeys == ["manualWorkTrackingV1"])
        reopened.set(Data("[]".utf8), forKey: "manualWorkTrackingV1")
        #expect(folder.store().data(forKey: "manualWorkTrackingV1") == newer)
        #expect(StorageHealth.issues(in: reopened, lockedKeys: reopened.lockedKeys) == [StorageIssue(key: "manualWorkTrackingV1", kind: .newerVersion)])
    }

    @Test func domainMigrationKeepsTheOriginalAndRunsOnce() throws {
        let folder = Folder()
        folder.store().set(Data("1".utf8), forKey: "sampleDomain")
        let calls = Counter()
        let upgrade = StorageMigration(key: "sampleDomain", from: 1) { value in
            calls.value += 1
            return (value as? Data ?? Data()) + Data("0".utf8)
        }
        let migrated = folder.store(migrations: [upgrade])
        #expect(migrated.data(forKey: "sampleDomain") == Data("10".utf8))
        #expect(migrated.data(forKey: "sampleDomain.v1") == Data("1".utf8))
        #expect((migrated.object(forKey: StorageKeys.versions) as? [String: Int])?["sampleDomain"] == 2)
        let again = folder.store(migrations: [upgrade])
        #expect(again.data(forKey: "sampleDomain") == Data("10".utf8))
        #expect(calls.value == 1)
        let failing = StorageMigration(key: "otherDomain", from: 1) { _ in throw CocoaError(.featureUnsupported) }
        folder.store().set("keep", forKey: "otherDomain")
        let failed = folder.store(migrations: [failing])
        #expect(failed.string(forKey: "otherDomain") == "keep")
        #expect(failed.object(forKey: "otherDomain.v1") == nil)
        #expect((failed.object(forKey: StorageKeys.versions) as? [String: Int])?["otherDomain"] == nil)
    }

    private final class Counter { var value = 0 }

    @Test func storesFromSchemaOneZeroUpgradeLosslesslyAndIdempotently() throws {
        let folder = Folder()
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        let original = try PropertyListSerialization.data(fromPropertyList: ["dayperkBaseSalary": 30000, "manualWorkTrackingV1": json(#"{"days":[]}"#), "unknownFutureField": ["x": 2]], format: .binary, options: 0)
        try original.write(to: folder.settings)
        try json(#"{"format":"DayPerkLocalData","layout":"preferences-plist","requiredCapabilities":[],"schemaVersion":"1.0"}"#)
            .write(to: folder.url.appendingPathComponent("schema.json"))
        let store = folder.store()
        #expect(store.readError == nil)
        #expect(try Data(contentsOf: folder.url.appendingPathComponent("before-schema-1.1.plist")) == original)
        #expect(try Data(contentsOf: folder.settings) == original)
        #expect(store.integer(forKey: "dayperkBaseSalary") == 30000 && store.object(forKey: "unknownFutureField") != nil)
        #expect(try plist(store.mirrorURL(for: "dayperkBaseSalary"))["dayperkBaseSalary"] as? Int == 30000)
        let descriptor = try JSONDecoder().decode(LocalDataSchema.self, from: Data(contentsOf: folder.url.appendingPathComponent("schema.json")))
        #expect(descriptor.schemaVersion == "1.1")
        store.set(1, forKey: "dayperkBaseSalary")
        _ = folder.store()
        #expect(try Data(contentsOf: folder.url.appendingPathComponent("before-schema-1.1.plist")) == original)
    }

    @Test func backupImportSkipsOnlyDamagedPartsAndReportsThem() throws {
        let folder = Folder()
        let source = folder.store()
        source.set(5000, forKey: "dayperkBaseSalary")
        source.set(json("{broken"), forKey: "dayperkWorkRhythm")
        source.set(json(#"{"days":[{"id":"2026-11-02","seconds":60},{"id":false}]}"#), forKey: "manualWorkTrackingV1")
        let image = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: image)

        let targetFolder = Folder()
        let target = targetFolder.store()
        var rhythm = WorkRhythm(); rhythm.enabled = true
        let current = try JSONEncoder().encode(rhythm)
        target.set(current, forKey: "dayperkWorkRhythm")
        target.set(1, forKey: "dayperkBaseSalary")
        let report = try AppDataBackup.restore(archive, defaults: target, backgroundURL: targetFolder.url.appendingPathComponent("background.png"))
        #expect(report.skipped == ["dayperkWorkRhythm"])
        #expect(report.setAside == 1)
        let reopened = targetFolder.store()
        #expect(reopened.double(forKey: "dayperkBaseSalary") == 5000)
        #expect(reopened.data(forKey: "dayperkWorkRhythm") == current)
        #expect(reopened.dictionaryRepresentation().contains { $0.key.hasPrefix("dayperkWorkRhythm.unreadable.") && $0.value as? Data == json("{broken") })
        #expect(WorkTrackingController(defaults: reopened, observeSystem: false).state.days.map(\.id) == ["2026-11-02"])
        let issues = StorageHealth.issues(in: reopened)
        #expect(issues.contains(StorageIssue(key: "dayperkWorkRhythm", kind: .unreadable)))
        #expect(issues.contains(StorageIssue(key: "manualWorkTrackingV1", kind: .records(1))))
        StorageHealth.discardPreservedCopies(in: reopened)
        #expect(StorageHealth.issues(in: targetFolder.store()).isEmpty)
        #expect(targetFolder.store().double(forKey: "dayperkBaseSalary") == 5000)
    }

    @Test func noticeNamesEveryAffectedAreaInPlainLanguage() {
        let summary = StorageHealth.summary([StorageIssue(key: "manualWorkTrackingV1", kind: .records(2)),
                                             StorageIssue(key: "payrollIncomeRecords.quarantine", kind: .unreadable),
                                             StorageIssue(key: RewardGoalsController.storageKey, kind: .newerVersion)])
        #expect(summary.components(separatedBy: "\n").count == 3)
        #expect(summary.contains("2"))
        #expect(!summary.contains("manualWorkTrackingV1"))
    }
}
