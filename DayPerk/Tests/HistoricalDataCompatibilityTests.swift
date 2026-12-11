import CryptoKit
import Foundation
import Testing
@testable import DayPerk

struct HistoricalDataCompatibilityTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    @Test func oldTrackingKeepsMoneyHoursAndActiveStateWhenNewFieldsAreAbsent() throws {
        let state = try decode(WorkTrackingState.self, #"{"isWorking":true,"days":[{"id":"2026-12-01","seconds":3600,"earned":125.75}],"futureTracking":{"enabled":true}}"#)
        #expect(state.isWorking && !state.caffeineEnabled)
        #expect(state.days.count == 1 && state.days[0].earned == 125.75 && state.days[0].seconds == 3600)
        #expect(state.days[0].overtimeSeconds == 0 && state.days[0].timeValueSeconds == nil)
        let reopened = try JSONDecoder().decode(WorkTrackingState.self, from: JSONEncoder().encode(state))
        #expect(reopened == state)
    }

    @Test func oldAutomationScheduleAndPayrollUseTheirExistingDefaults() throws {
        let rules = try decode(WorkAutomationRules.self, #"{"caffeineStartsWork":true,"futureRule":"unknown"}"#)
        #expect(rules.caffeineStartsWork && rules.discardShortSessions && rules.bridgeShortPauses)
        #expect(!rules.pauseOnSystemLock && !rules.caffeineOffOnSystemLock)
        let schedule = try decode(DayWorkSchedule.self, #"{"startMinute":600,"endMinute":1140}"#)
        #expect(schedule.referenceMinutes == 480 && schedule.breakMode == .totalHours)
        let input = try decode(RegionalPayInput.self, #"{"amount":12345.67,"frequency":"Monthly"}"#)
        #expect(input.amount == 12345.67 && input.hoursPerWeek == 40 && input.isTaxResident)
        let policy = try decode(PayrollPolicy.self, #"{"pensionRate":0.09,"cityTemplateID":"hangzhou","futureTaxRule":{}}"#)
        #expect(policy.pensionRate == 0.09 && policy.cityTemplateID == "hangzhou" && policy.employerHousingFundRate == 0.12)
    }

    @Test func legacyGoalIdentityAndHistorySurviveMissingPresentationAndAllocationFields() throws {
        let data = try decode(RewardGoalsData.self, #"{"version":1,"goals":[{"id":"00000000-0000-0000-0000-000000000001","name":"旧目标","reward":"买游戏","targetAmount":300,"currencyCode":"CNY","startDay":"2026-12-01"}],"observations":[{"day":"2026-12-01","currencyCode":"CNY","observedCents":12345,"availableCents":12345}]}"#)
        try data.validate()
        #expect(data.goals[0].runID == data.goals[0].id)
        #expect(data.goals[0].checkMode == .daily && !data.showsInPanel)
        #expect(data.observations[0].observedCents == 12345 && data.observations[0].availableCents == 12345)
        let record = try decode(PayrollIncomeRecord.self, #"{"year":2026,"month":11,"isSalary":true,"income":12345.67,"paidTax":123.45,"employeeDeductions":800}"#)
        #expect(record.income == 12345.67 && record.paidTax == 123.45 && !record.deductionsConfirmed)
        let status = try decode(WorkStatusDefinition.self, #"{"id":"work","colorHex":"00FF00"}"#)
        #expect(!status.archived && status.isWorking)
    }

    @MainActor @Test func oldBackupIgnoresFuturePreferencesWithoutLosingRecords() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dayperk-compatibility-" + UUID().uuidString)
        let source: [String: Any] = ["manualWorkTrackingV1": Data(#"{"days":[{"id":"2026-12-01","seconds":7200,"earned":246.8}]}"#.utf8),
            "appLanguage": "de", "futureDisplayPreference": true, "futureTags": ["sample"], "futureCounter": 9999]
        let preferences = try PropertyListSerialization.data(fromPropertyList: source, format: .binary, options: 0)
        let checksum = SHA256.hash(data: preferences).map { String(format: "%02x", $0) }.joined()
        let archive = AppDataArchive(format: "DayPerk", version: 1, createdAt: Date(), preferences: preferences, backgroundPNG: nil, checksum: checksum)
        let defaults = UserDataStore(directory: folder)
        try AppDataBackup.restore(archive, defaults: defaults, domain: "app.dayperk.tests.compatibility", backgroundURL: folder.appendingPathComponent("background.png"))
        let reopened = UserDataStore(directory: folder)
        let state = try JSONDecoder().decode(WorkTrackingState.self, from: #require(reopened.data(forKey: "manualWorkTrackingV1")))
        #expect(state.days[0].seconds == 7200 && state.days[0].earned == 246.8)
        #expect(reopened.string(forKey: "appLanguage") == "de")
        #expect(reopened.object(forKey: "futureTags") == nil && reopened.object(forKey: "futureCounter") == nil)
        #expect(reopened.object(forKey: "futureDisplayPreference") == nil)
        #expect(SalaryAccessController(defaults: reopened).hideWhenPaused)
    }

    @Test func missingRequiredFinancialIdentityAndWrongTypesStillFail() {
        #expect(throws: (any Error).self) { try decode(WorkTrackingState.self, #"{"days":[{"earned":10}]}"#) }
        #expect(throws: (any Error).self) { try decode(WorkTrackingState.self, #"{"days":[{"id":"2026-12-01","earned":"bad"}]}"#) }
        #expect(throws: (any Error).self) { try decode(RegionalPayInput.self, #"{"amount":"bad"}"#) }
    }
}
