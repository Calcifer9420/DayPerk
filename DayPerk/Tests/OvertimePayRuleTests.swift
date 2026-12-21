import Foundation
import Testing
@testable import DayPerk

struct OvertimePayRuleTests {
    @Test func fixedDaysUsesTheConfiguredStandardHoursInsteadOfThisMonthsWorkdays() throws {
        let rule = OvertimePayRule()
        try rule.validate()
        let rate = rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 23, referenceSeconds: 23400)
        #expect(abs(rate * 23400 * 2 - 2241.3793103448274) < 0.000001)
        #expect(abs(rate - 30000 / 21.75 / 8 / 3600) < 0.000000001)
        #expect(rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 20, referenceSeconds: 28800) == rate)
        let custom = OvertimePayRule(basis: .fixedDays, fixedDays: 22, standardDailyHours: 7.5)
        #expect(abs(custom.baseRatePerSecond(monthlyBasic: 33000, regularWorkdays: 23, referenceSeconds: 23400) - 200 / 3600) < 0.000000001)
    }

    @Test func monthlyWorkdaysUsesTheNormalDayCountAndReferenceHours() {
        let rule = OvertimePayRule(basis: .monthlyWorkdays)
        let rate = rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 23, referenceSeconds: 23400)
        #expect(abs(rate * 23400 * 2 - 2608.695652173913) < 0.000001)
        #expect(rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 0, referenceSeconds: 23400) == 0)
        #expect(rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 23, referenceSeconds: 0) == 0)
        #expect(rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 23, referenceSeconds: .infinity) == 0)
    }

    @Test func dailyUsesThePretaxDailyAmountAndConfiguredStandardHours() throws {
        let rule = OvertimePayRule(basis: .daily, dailyAmount: 1604)
        try rule.validate()
        let rate = rule.baseRatePerSecond(monthlyBasic: 0, regularWorkdays: 0, referenceSeconds: 0)
        #expect(abs(rate * 23400 * 2 - 2606.5) < 0.000001)
        #expect(rule.baseRatePerSecond(monthlyBasic: 100800, regularWorkdays: 23, referenceSeconds: 28800) == rate)
        #expect(OvertimePayRule(basis: .daily).baseRatePerSecond(monthlyBasic: 100800, regularWorkdays: 23, referenceSeconds: 28800) == 0)
        let shorterDay = OvertimePayRule(basis: .daily, standardDailyHours: 4, dailyAmount: 1604)
        #expect(abs(shorterDay.baseRatePerSecond(monthlyBasic: 0, regularWorkdays: 0, referenceSeconds: 0) * 14400 - 1604) < 0.000001)
    }

    @Test func invalidRuleValuesAreRejectedEvenWhenTheirModeIsInactive() {
        var invalid: [OvertimePayRule] = []
        for value in [0, -1, 367, Double.nan, .infinity, -.infinity] {
            invalid.append(OvertimePayRule(basis: .daily, fixedDays: value, dailyAmount: 1600))
        }
        for value in [0, -1, 25, Double.nan, .infinity, -.infinity] {
            invalid.append(OvertimePayRule(basis: .monthlyWorkdays, standardDailyHours: value))
        }
        for value in [-1, 24_000_000_001, Double.nan, .infinity, -.infinity] {
            invalid.append(OvertimePayRule(dailyAmount: value))
        }
        for rule in invalid {
            #expect(throws: (any Error).self) { try rule.validate() }
            #expect(rule.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 23, referenceSeconds: 23400) == 0)
        }
        let tiny = OvertimePayRule(fixedDays: .leastNonzeroMagnitude)
        #expect(tiny.baseRatePerSecond(monthlyBasic: 30000, regularWorkdays: 23, referenceSeconds: 23400) == 0)
    }

    @Test func regionCurrencyKeysAndUnknownModesAreRejected() throws {
        let rules = ["CN:CNY": OvertimePayRule(), "US:USD": OvertimePayRule(basis: .monthlyWorkdays),
                     "CUSTOM:EUR": OvertimePayRule(basis: .daily, dailyAmount: 282)]
        try OvertimePayRule.validateDictionary(rules)
        for key in ["CN:cny", "ZZ:CNY", "CN:CNY:USD", "CN:", ":USD", "CN:US1"] {
            #expect(throws: (any Error).self) { try OvertimePayRule.validateDictionary([key: OvertimePayRule()]) }
        }
        let bytes = Data(#"{"basis":"unknown","fixedDays":21.75,"standardDailyHours":8,"hourlyAmount":0}"#.utf8)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(OvertimePayRule.self, from: bytes) }
    }

    @Test func backupRoundTripPreservesAllThreeRulesAndUnrelatedPreferences() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-rule-backup-" + UUID().uuidString)
        let source = UserDataStore(directory: directory.appendingPathComponent("source"))
        let destination = UserDataStore(directory: directory.appendingPathComponent("destination"))
        let rules = ["CN:CNY": OvertimePayRule(), "US:USD": OvertimePayRule(basis: .monthlyWorkdays),
                     "CUSTOM:EUR": OvertimePayRule(basis: .daily, dailyAmount: 282)]
        source.set(try JSONEncoder().encode(rules), forKey: OvertimePayRule.storageKey)
        destination.set("retained", forKey: "unrelatedPreference")
        let background = directory.appendingPathComponent("missing.png")
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: background)
        let decoded = try JSONDecoder().decode(AppDataArchive.self, from: AppDataBackup.encoded(archive))
        let values = try AppDataBackup.validate(decoded)
        #expect(try JSONDecoder().decode([String: OvertimePayRule].self, from: #require(values[OvertimePayRule.storageKey] as? Data)) == rules)
        try AppDataBackup.restore(decoded, defaults: destination, domain: "app.dayperk.tests.overtime-rules", backgroundURL: background)
        #expect(try JSONDecoder().decode([String: OvertimePayRule].self, from: #require(destination.data(forKey: OvertimePayRule.storageKey))) == rules)
        #expect(destination.string(forKey: "unrelatedPreference") == "retained")
    }

    @Test func legacyHourlyRulesPreserveTheirSecondRateAndEncodeOnlyDailyFields() throws {
        for (hours, hourly) in [(8.0, 200.5), (6.5, 35.25), (7.5, 123.45), (24, 1_000_000_000)] {
            let bytes = try JSONSerialization.data(withJSONObject: ["basis": "hourly", "fixedDays": 21.75,
                "standardDailyHours": hours, "hourlyAmount": hourly])
            let rule = try JSONDecoder().decode(OvertimePayRule.self, from: bytes)
            #expect(rule.basis == .daily && rule.dailyAmount == hourly * hours)
            #expect(abs(rule.baseRatePerSecond(monthlyBasic: 0, regularWorkdays: 0, referenceSeconds: 0) - hourly / 3600) < 0.000001)
            let encoded = try JSONEncoder().encode(rule)
            let object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
            #expect(object["basis"] as? String == "daily" && object["hourlyAmount"] == nil)
            #expect(object["dailyAmount"] as? Double == hourly * hours)
            #expect(try JSONDecoder().decode(OvertimePayRule.self, from: encoded) == rule)
        }
        let missingHours = Data(#"{"basis":"hourly","fixedDays":21.75,"hourlyAmount":200.5}"#.utf8)
        let migrated = try JSONDecoder().decode(OvertimePayRule.self, from: missingHours)
        #expect(migrated.standardDailyHours == 8 && migrated.dailyAmount == 1604)
        let fractional = Data(#"{"basis":"hourly","standardDailyHours":7.3,"hourlyAmount":0.1}"#.utf8)
        #expect(try JSONDecoder().decode(OvertimePayRule.self, from: fractional).dailyAmount == 0.73)
        for basis in [OvertimePayBasis.fixedDays, .monthlyWorkdays] {
            let bytes = try JSONSerialization.data(withJSONObject: ["basis": basis.rawValue, "fixedDays": 26,
                "standardDailyHours": 6.5, "hourlyAmount": 35.25])
            let rule = try JSONDecoder().decode(OvertimePayRule.self, from: bytes)
            #expect(rule.basis == basis && rule.fixedDays == 26 && rule.dailyAmount == 229.125)
        }
    }

    @Test func legacyHourlyBackupImportsAsDailyWithoutChangingTheHourlyValue() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-legacy-import-" + UUID().uuidString)
        let source = UserDataStore(directory: directory.appendingPathComponent("source"))
        let destination = UserDataStore(directory: directory.appendingPathComponent("destination"))
        let bytes = Data(#"{"CN:CNY":{"basis":"hourly","fixedDays":21.75,"standardDailyHours":7.5,"hourlyAmount":123.45}}"#.utf8)
        source.set(bytes, forKey: OvertimePayRule.storageKey)
        let background = directory.appendingPathComponent("missing.png")
        let archive = try AppDataBackup.create(defaults: source, backgroundURL: background)
        try AppDataBackup.restore(archive, defaults: destination, domain: "app.dayperk.tests.overtime-legacy", backgroundURL: background)
        let rules = try JSONDecoder().decode([String: OvertimePayRule].self, from: #require(destination.data(forKey: OvertimePayRule.storageKey)))
        let rule = try #require(rules["CN:CNY"])
        #expect(rule.basis == .daily && rule.dailyAmount == 925.875)
        #expect(abs(rule.baseRatePerSecond(monthlyBasic: 0, regularWorkdays: 0, referenceSeconds: 0) * 3600 - 123.45) < 0.000001)
        let reencoded = try JSONEncoder().encode(rules)
        #expect(!String(decoding: reencoded, as: UTF8.self).contains("hourlyAmount"))
        #expect(!String(decoding: reencoded, as: UTF8.self).contains("hourly"))
    }

    @Test func invalidLegacyHourlyValuesAreRejectedInAllModes() throws {
        for basis in ["hourly", "fixedDays", "monthlyWorkdays", "daily"] {
            for value in [-1.0, 1_000_000_001] {
                let bytes = try JSONSerialization.data(withJSONObject: ["basis": basis, "fixedDays": 21.75,
                    "standardDailyHours": 8, "hourlyAmount": value, "dailyAmount": 1604])
                #expect(throws: (any Error).self) { try JSONDecoder().decode(OvertimePayRule.self, from: bytes) }
            }
        }
        let missingHourly = Data(#"{"basis":"hourly","standardDailyHours":8}"#.utf8)
        #expect(throws: (any Error).self) { try JSONDecoder().decode(OvertimePayRule.self, from: missingHourly) }
        for value in ["NaN", "Infinity", "-Infinity"] {
            let object: [String: Any] = ["basis": "hourly", "standardDailyHours": 8, "hourlyAmount": value]
            let bytes = try JSONSerialization.data(withJSONObject: object)
            let decoder = JSONDecoder()
            decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
            #expect(throws: (any Error).self) { try decoder.decode(OvertimePayRule.self, from: bytes) }
        }
    }

    @Test func malformedRuleArchivesNeverLoadAndAreKeptAside() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-overtime-rule-invalid-" + UUID().uuidString)
        let source = UserDataStore(directory: directory.appendingPathComponent("source"))
        let destination = UserDataStore(directory: directory.appendingPathComponent("destination"))
        let expected = try JSONEncoder().encode(["CN:CNY": OvertimePayRule()])
        destination.set(expected, forKey: OvertimePayRule.storageKey)
        let background = directory.appendingPathComponent("missing.png")
        let malformed = [
            Data(#"{"CN:CNY":{"basis":"fixedDays","fixedDays":0,"standardDailyHours":8,"hourlyAmount":0}}"#.utf8),
            Data(#"{"CN:CNY":{"basis":"hourly","fixedDays":21.75,"standardDailyHours":8,"hourlyAmount":-1}}"#.utf8),
            Data(#"{"CN:CNY":{"basis":"fixedDays","fixedDays":"NaN","standardDailyHours":8,"hourlyAmount":0}}"#.utf8),
            try JSONEncoder().encode(["INVALID:CNY": OvertimePayRule()])
        ]
        for bytes in malformed {
            destination.set(expected, forKey: OvertimePayRule.storageKey)
            StorageHealth.discardPreservedCopies(in: destination)
            source.set(bytes, forKey: OvertimePayRule.storageKey)
            let archive = try AppDataBackup.create(defaults: source, backgroundURL: background)
            let report = try AppDataBackup.restore(archive, defaults: destination, domain: "app.dayperk.tests.overtime-rules", backgroundURL: background)
            #expect(report.setAside + report.skipped.count == 1)
            let loaded = destination.storedMap(OvertimePayRule.self, forKey: OvertimePayRule.storageKey) ?? [:]
            #expect(loaded.isEmpty || destination.data(forKey: OvertimePayRule.storageKey) == expected)
            #expect(!StorageHealth.issues(in: destination).isEmpty)
        }
    }
}
