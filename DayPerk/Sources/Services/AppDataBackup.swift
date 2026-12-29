import AppKit
import CryptoKit
import CommonCrypto
import Foundation

struct AppDataArchive: Codable {
    let format: String
    let version: Int
    let createdAt: Date
    let preferences: Data
    let backgroundPNG: Data?
    let checksum: String
    var schemaVersion = DataSchemaVersion.current.text
    var requiredCapabilities: [String] = []
}

struct AppDataImport {
    var values: [String: Any] = [:]
    var skipped: [String] = []
    var setAside = 0
    var backgroundPNG: Data?
}

enum AppDataBackup {
    static let keys: Set<String> = [
        "launchAtLoginEnabled", PayrollTemplateStore.storageKey,
        WorkStatusController.storageKey, GlobalShortcutController.storageKey, GlobalShortcutController.presetSeedKey, RewardGoalsController.storageKey,
        LeaveRequests.storageKey, OvertimePayRule.storageKey,
        "userProfile_current", "workSchedule_current", "manualWorkTrackingV1", "appLanguage", "appCurrency", "amountDecimalPlaces", "menuBarDecimalPlaces", "brewTheme", "brewBackground", "brewVisualStyle",
        "isPrivacyModeEnabled", "isMenuBarAmountHidden", "menuBarAmountContent", "menuBarAmountColors", "allDataLocked", "salaryDashboardProtected", "hideAmountWhenPaused", "hideAmountAfterClockOut", "showcaseAfterClockOut", LeaveGainPolicy.key, SalaryAccessController.durationKey,
        "dayperkLeaveDays", "dayperkBaseSalary", "includeHousingFundInRate", "includeHousingFundInEstimate", "dayperkBreakMode", "dayperkBreakPeriods", "dayperkLinkCaffeine", "dayperkOvertimeDates", "dayperkDailyBreakMinutes", "dayperkDayStartMinute", "dayperkPaydayRule", "dayperkWorkRhythm", "dayperkAutomationRules", "dayperkOvertimeMultiplier", "dayperkWorkdayOverrides",
        "payrollFollowsCurrentMonth", "payrollPolicyV1", "payrollIncludeAnnualBonus", "payrollAnnualBonusBase", "payrollAnnualBonusMonths", "payrollAnnualBonusTaxMethod", "payrollDeductionEnabled", "payrollContributionBase", "payrollHousingFundBase", "payrollHousingFundRate", "payrollMonthlySpecialAdditionalDeduction", "payrollTaxMonth", "payrollTaxYear", "payrollEmploymentStartMonth", "payrollEmploymentStartYear", "payrollProrateAnnualBonus", "payrollAnnualBonusStartDate", "payrollIncomeRecords",
        "dayperkPayrollRegion", "dayperkRegionalPayInput", "dayperkRegionalPolicy", "dayperkRegionalDateOverrides", "dayperkWithdrawableBenefits", "dayperkWithdrawableBenefitsV2", "dayperkWorkTimeZone", "dayperkRegionalHolidays", "dayperkInternationalIncomeRecords", "chinaHolidayCalendarV1", backgroundImageKey
    ]
    static let backgroundImageKey = "brewBackgroundImage"
    static var backgroundURL: URL { UserDataStore.directory.appendingPathComponent("Appearance/background.png") }
    static func includes(_ key: String) -> Bool { key == StorageKeys.versions || keys.contains(StorageKeys.base(of: key)) }
    static func create(defaults: any UserDataPreferences = UserDataStore.shared, backgroundURL: URL = backgroundURL) throws -> AppDataArchive {
        if let store = defaults as? UserDataStore { try store.flush() }
        let values = normalizedGoalData(in: defaults.dictionaryRepresentation().filter { includes($0.key) })
        let preferences = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
        let image = FileManager.default.fileExists(atPath: backgroundURL.path) ? try LocalVault.readImage(backgroundURL, vault: (defaults as? UserDataStore)?.vault) : nil
        return AppDataArchive(format: "DayPerk", version: 1, createdAt: Date(), preferences: preferences, backgroundPNG: image, checksum: checksum(preferences, image))
    }
    static func encoded(_ archive: AppDataArchive) throws -> Data { try JSONEncoder().encode(archive) }
    static func encrypted(_ archive: AppDataArchive) throws -> Data {
        guard let vault = UserDataStore.shared.vault else { throw invalid() }
        return try vault.seal(encoded(archive), purpose: "archive")
    }

    struct PasswordRequired: Error {}
    private static let transferHeader = Data("DayPerk.Transfer.1:".utf8)
    private static let saltSize = 16

    private static func transferVault(password: String, salt: Data) throws -> LocalVault {
        let normalized = password.precomposedStringWithCanonicalMapping
        guard normalized.trimmingCharacters(in: .whitespacesAndNewlines).count >= 12, salt.count == saltSize else { throw invalid() }
        var key = Data(count: 32)
        defer { key.resetBytes(in: 0..<32) }
        let status = normalized.withCString { pass in
            salt.withUnsafeBytes { saltBytes in
                key.withUnsafeMutableBytes { result in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass, normalized.utf8.count,
                                          saltBytes.bindMemory(to: UInt8.self).baseAddress, saltSize,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000,
                                          result.bindMemory(to: UInt8.self).baseAddress, 32)
                }
            }
        }
        guard status == kCCSuccess else { throw invalid() }
        return LocalVault(key: SymmetricKey(data: key))
    }

    static func portable(_ archive: AppDataArchive, password: String) throws -> Data {
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        let vault = try transferVault(password: password, salt: salt)
        let result = try transferHeader + salt + vault.seal(encoded(archive), purpose: "transfer-v1")
        guard result.count <= 100 * 1024 * 1024 else { throw invalid() }
        return result
    }

    static func read(_ url: URL) throws -> AppDataArchive {
        try read(url, vault: UserDataStore.shared.vault)
    }

    static func read(_ url: URL, vault: LocalVault?, password: String? = nil) throws -> AppDataArchive {
        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
        let folder = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
        let source = folder ? url.appendingPathComponent("settings.plist") : url
        let attributes = try source.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey])
        guard attributes.isRegularFile == true, attributes.isSymbolicLink != true, (attributes.fileSize ?? Int.max) <= 100 * 1024 * 1024 else { throw invalid() }
        let local = folder || source.pathExtension == "plist"
        if local && !source.lastPathComponent.hasPrefix("settings.") && !source.lastPathComponent.hasPrefix("before-schema-") { throw invalid() }
        var bytes = try Data(contentsOf: source)
        if bytes.starts(with: transferHeader) {
            let offset = transferHeader.count + saltSize
            guard !local, bytes.count >= offset + LocalVault.magic.count + 28 else { throw invalid() }
            guard let password else { throw PasswordRequired() }
            let key = try transferVault(password: password, salt: bytes.subdata(in: transferHeader.count..<offset))
            bytes = try key.open(bytes.dropFirst(offset), purpose: "transfer-v1")
        } else if password != nil {
            throw invalid()
        } else if bytes.starts(with: LocalVault.magic) {
            guard let vault else { throw invalid() }
            bytes = try vault.open(bytes, purpose: local ? "settings" : "archive")
        }
        let archive: AppDataArchive
        if local {
            guard let values = try PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any],
                  values.keys.contains(where: includes) else { throw invalid() }
            let imageURL = url.appendingPathComponent("Appearance/background.png")
            let image = folder && FileManager.default.fileExists(atPath: imageURL.path) ? try LocalVault.readImage(imageURL, vault: vault) : nil
            archive = AppDataArchive(format: "DayPerk", version: 1, createdAt: attributes.contentModificationDate ?? Date(), preferences: bytes, backgroundPNG: image, checksum: checksum(bytes, image))
        } else {
            do { archive = try JSONDecoder().decode(AppDataArchive.self, from: bytes) } catch { throw invalid() }
        }
        _ = try inspect(archive)
        return archive
    }
    static func validate(_ archive: AppDataArchive) throws -> [String: Any] { try inspect(archive).values }

    static func inspect(_ archive: AppDataArchive) throws -> AppDataImport {
        try DataSchemaVersion(archive.schemaVersion).requireReadable()
        guard archive.requiredCapabilities.isEmpty else { throw invalid() }
        guard archive.format == "DayPerk", archive.version == 1, archive.preferences.count < 50 * 1024 * 1024,
              (archive.backgroundPNG?.count ?? 0) <= 50 * 1024 * 1024,
              archive.checksum == checksum(archive.preferences, archive.backgroundPNG),
              let storedValues = try PropertyListSerialization.propertyList(from: archive.preferences, format: nil) as? [String: Any] else { throw invalid() }
        let values = storedValues.filter { includes($0.key) }
        var result = AppDataImport()
        for (key, value) in values {
            do {
                result.setAside += try check(key, value, in: values)
                result.values[key] = value
            } catch {
                result.skipped.append(key)
                result.values[StorageKeys.preserved(key, value)] = value
            }
        }
        for key in result.skipped {
            let sidecar = key + StorageKeys.quarantineSuffix
            if let value = result.values.removeValue(forKey: sidecar) { result.values[StorageKeys.preserved(sidecar, value)] = value }
        }
        if let image = archive.backgroundPNG {
            if NSImage(data: image) != nil { result.backgroundPNG = image }
            else {
                result.skipped.append(backgroundImageKey)
                result.values[StorageKeys.preserved(backgroundImageKey, image)] = image
            }
        }
        result.values = normalizedGoalData(in: result.values)
        result.skipped.sort()
        return result
    }

    private static func check(_ key: String, _ value: Any, in values: [String: Any]) throws -> Int {
        if let number = value as? NSNumber, !number.doubleValue.isFinite { throw invalid() }
        if key == StorageKeys.versions {
            guard value is [String: Int] else { throw invalid() }
            return 0
        }
        if StorageKeys.base(of: key) != key {
            if key.hasSuffix(StorageKeys.quarantineSuffix) {
                guard let bytes = value as? Data else { throw invalid() }
                _ = try JSONDecoder().decode([QuarantinedRecord].self, from: bytes)
            }
            return 0
        }
        let quarantine = StorageQuarantine(saved: [])
        func decode<T: Decodable>(_ type: T.Type) throws -> T {
            guard let bytes = value as? Data else { throw invalid() }
            let decoder = JSONDecoder()
            decoder.userInfo[.storageQuarantine] = quarantine
            do { return try decoder.decode(type, from: bytes) } catch { throw invalid() }
        }
        switch key {
        case "userProfile_current":
            let profile = try decode(SalaryProfile.self)
            guard profile.monthlySalary.isFinite, profile.monthlySalary >= 0, profile.monthlySalary < 1e12, (1 ... 366).contains(profile.workdaysPerMonth) else { throw invalid() }
        case "workSchedule_current": _ = try decode(ReferenceSchedule.self)
        case "manualWorkTrackingV1":
            let state = try decode(WorkTrackingState.self)
            guard Set(state.days.map(\.id)).count == state.days.count else { throw invalid() }
            if let key = state.activeWorkday, ChinaHolidayCalendar.date(key) == nil { throw invalid() }
            let snapshots = state.days + (state.sessionBaseline ?? []) + (state.pendingPause?.days ?? [])
                + (state.pendingPause?.sessionBaseline ?? []) + (state.pendingClockOut?.days ?? []) + (state.pendingClockOut?.sessionBaseline ?? [])
            for day in snapshots {
                guard day.id.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
                      [day.seconds, day.overtimeSeconds, day.earned].allSatisfy({ $0.isFinite && $0 >= 0 }),
                      [day.manualAdjustment, day.ratePerSecond, day.expectedIncome, day.overtimeMultiplier, day.grossRatePerSecond, day.referenceSeconds, day.registeredDailyGross].compactMap({ $0 }).allSatisfy(\.isFinite),
                      [day.settledAt, day.clockedInAt, day.scheduledStart, day.scheduledEnd].compactMap({ $0 }).allSatisfy({ $0.timeIntervalSince1970.isFinite }) else { throw invalid() }
                if let allocation = day.allocation, !allocation.isValid { throw invalid() }
                if let weighted = day.timeValueSeconds {
                    guard weighted.isFinite, weighted >= 0, weighted <= day.seconds * 99999 else { throw invalid() }
                }
                if let start = day.scheduledStart, let end = day.scheduledEnd, end <= start { throw invalid() }
            }
        case "payrollPolicyV1": _ = try decode(PayrollPolicy.self)
        case PayrollTemplateStore.storageKey: try decode(PayrollTemplateLibrary.self).validate()
        case "payrollIncomeRecords": _ = try decode(LossyArray<PayrollIncomeRecord>.self)
        case "payrollAnnualBonusTaxMethod":
            guard let raw = value as? String, AnnualBonusTaxMethod(rawValue: raw) != nil else { throw invalid() }
        case "dayperkInternationalIncomeRecords": _ = try decode(LossyArray<RegionalIncomeRecord>.self)
        case "dayperkRegionalPayInput": _ = try decode(RegionalPayInput.self)
        case "dayperkRegionalPolicy": try decode(RegionalPayrollPolicy.self).validate()
        case "dayperkWithdrawableBenefits": for benefit in try decode(LossyDictionary<WithdrawableBenefit>.self).values.values { try benefit.validate() }
        case "dayperkWithdrawableBenefitsV2":
            for (key, list) in try decode(LossyDictionary<[WithdrawableBenefit]>.self).values {
                guard let raw = key.split(separator: ":").first, let region = PayrollRegion(rawValue: String(raw)) else { throw invalid() }
                try WithdrawableBenefit.validate(list, region: region)
            }
        case "dayperkRegionalDateOverrides": _ = try decode(LossyDictionary<[String: Bool]>.self)
        case OvertimePayRule.storageKey: try OvertimePayRule.validateDictionary(decode(LossyDictionary<OvertimePayRule>.self).values)
        case "dayperkRegionalHolidays": _ = try decode(LossyArray<RegionalHolidaySnapshot>.self)
        case "chinaHolidayCalendarV1": _ = try decode(ChinaHolidayCache.self)
        case "dayperkWorkdayOverrides": _ = try decode(LossyDictionary<Bool>.self)
        case "dayperkOvertimeDates":
            guard try decode(LossyDictionary<Double>.self).values.values.allSatisfy(OvertimeRateInput.isValid) else { throw invalid() }
        case LeaveGainPolicy.key:
            guard !(try decode(LeaveGainPolicy.self)).history.keys.contains(where: { ChinaHolidayCalendar.date($0) == nil }) else { throw invalid() }
        case LeaveLedger.storageKey: try LeaveLedger.validate(decode(LossyDictionary<LeaveDay>.self).values)
        case LeaveRequests.storageKey:
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = WorkTimeZoneOptions.zone(values["dayperkWorkTimeZone"] as? String ?? WorkTimeZoneOptions.system)
            try LeaveRequests.validate(decode(LossyArray<LeaveRequest>.self).values, calendar: calendar)
        case "dayperkWorkRhythm": try decode(WorkRhythm.self).validate()
        case "dayperkAutomationRules": try decode(WorkAutomationRules.self).validate()
        case WorkStatusController.storageKey: try decode(WorkStatusData.self).validate()
        case RewardGoalsController.storageKey: try decode(RewardGoalsData.self).validate()
        case GlobalShortcutController.storageKey: try GlobalShortcutBinding.validate(decode(LossyArray<GlobalShortcutBinding>.self).values)
        case SalaryAccessController.durationKey:
            guard let seconds = value as? Int, (0 ... SalaryAccessController.maximumDuration).contains(seconds) else { throw invalid() }
        case "dayperkPaydayRule": _ = try decode(PaydayRule.self)
        case "dayperkBreakPeriods": _ = try decode(LossyArray<WorkBreak>.self)
        case "brewBackground": _ = try decode(BackgroundPreferences.self)
        case "brewVisualStyle":
            guard let name = value as? String, BrewVisualStyle(rawValue: name) != nil else { throw invalid() }
        case "dayperkWorkTimeZone":
            guard let zone = value as? String, WorkTimeZoneOptions.isValid(zone) else { throw invalid() }
        default: break
        }
        return quarantine.failedInPlace
    }

    @discardableResult
    static func restore(_ archive: AppDataArchive, defaults: any UserDataPreferences = UserDataStore.shared, domain: String = Bundle.main.bundleIdentifier!, backgroundURL: URL = backgroundURL) throws -> AppDataImport {
        let imported = try inspect(archive)
        let previousImage = FileManager.default.fileExists(atPath: backgroundURL.path) ? try Data(contentsOf: backgroundURL) : nil
        if let image = imported.backgroundPNG {
            try FileManager.default.createDirectory(at: backgroundURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try LocalVault.imageData(image, vault: (defaults as? UserDataStore)?.vault).write(to: backgroundURL, options: .atomic)
        } else if !imported.skipped.contains(backgroundImageKey), FileManager.default.fileExists(atPath: backgroundURL.path) {
            try FileManager.default.removeItem(at: backgroundURL)
        }
        let previousDomain = defaults.persistentDomain(forName: domain) ?? [:]
        let kept = Set(imported.skipped)
        var domainValues = previousDomain.filter { !includes($0.key) || kept.contains(StorageKeys.base(of: $0.key)) }
        domainValues.merge(imported.values, uniquingKeysWith: { _, imported in imported })
        do {
            if let store = defaults as? UserDataStore { try store.replace(with: domainValues) }
            else {
                defaults.setPersistentDomain(domainValues, forName: domain)
                guard defaults.synchronize() else { throw CocoaError(.fileWriteUnknown) }
            }
        } catch {
            if let previousImage { try previousImage.write(to: backgroundURL, options: .atomic) }
            else if FileManager.default.fileExists(atPath: backgroundURL.path) { try FileManager.default.removeItem(at: backgroundURL) }
            if !(defaults is UserDataStore) { defaults.setPersistentDomain(previousDomain, forName: domain); defaults.synchronize() }
            throw error
        }
        return imported
    }
    private static func normalizedGoalData(in values: [String: Any]) -> [String: Any] {
        guard let bytes = values[RewardGoalsController.storageKey] as? Data,
              var goals = try? JSONDecoder().decode(RewardGoalsData.self, from: bytes), (try? goals.validate()) != nil else { return values }
        let previous = goals
        guard (try? RewardGoalAllocationPolicy.migrate(&goals)) != nil, (try? goals.validate()) != nil, goals != previous,
              let encoded = try? JSONEncoder().encode(goals) else { return values }
        var result = values
        result[RewardGoalsController.storageKey] = encoded
        return result
    }

    private static func checksum(_ preferences: Data, _ image: Data?) -> String {
        var hash = SHA256(); hash.update(data: preferences); if let image { hash.update(data: image) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    private static func invalid() -> DayPerkInputError { DayPerkInputError(message: L10n.text("backup.invalid")) }
}

extension AppDataArchive {
    private enum CodingKeys: String, CodingKey { case format, version, createdAt, preferences, backgroundPNG, checksum, schemaVersion, requiredCapabilities }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        format = try values.decode(String.self, forKey: .format)
        version = try values.decode(Int.self, forKey: .version)
        createdAt = try values.decode(Date.self, forKey: .createdAt)
        preferences = try values.decode(Data.self, forKey: .preferences)
        backgroundPNG = try values.decodeIfPresent(Data.self, forKey: .backgroundPNG)
        checksum = try values.decode(String.self, forKey: .checksum)
        schemaVersion = try values.decodeIfPresent(String.self, forKey: .schemaVersion) ?? "1.0"
        requiredCapabilities = try values.decodeIfPresent([String].self, forKey: .requiredCapabilities) ?? []
    }
}
