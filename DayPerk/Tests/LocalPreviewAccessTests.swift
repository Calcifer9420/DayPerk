import Foundation
import Testing
@testable import DayPerk

struct LocalPreviewAccessTests {
    @Test func freshLocalSamplesDefaultToEnglishAndKeepAnExplicitLanguageChoice() throws {
        let seed = LocalPreviewMode.Seed(cityID: "beijing", monthlySalary: 10000, allowance: 0,
            annualBonusMonths: 1, trackedHours: 6, language: "zh-Hans")
        for identifier in [LocalPreviewMode.bundleIdentifier, LocalPreviewMode.paidBundleIdentifier] {
            let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
            try LocalPreviewMode.prepare(seed, defaults: defaults, bundleID: identifier)
            #expect(defaults.string(forKey: "appLanguage") == "en")
            defaults.set("fr", forKey: "appLanguage")
            try LocalPreviewMode.prepare(seed, defaults: defaults, bundleID: identifier)
            #expect(defaults.string(forKey: "appLanguage") == "fr")
        }
    }

    @Test func onlyExplicitLocalTestBuildsStartUnlocked() {
        for identifier in [LocalPreviewMode.bundleIdentifier, LocalPreviewMode.paidBundleIdentifier] {
            #expect(LocalPreviewMode.unlocksDataOnLaunch(bundleIdentifier: identifier, localTestingEnabled: true))
            #expect(!LocalPreviewMode.unlocksDataOnLaunch(bundleIdentifier: identifier, localTestingEnabled: false))
        }
        for identifier in ["com.mini.Paytick.Paytick", "app.dayperk.mac", "app.dayperk.local-pay.clone", "app.dayperk.tests.access", nil] {
            #expect(!LocalPreviewMode.unlocksDataOnLaunch(bundleIdentifier: identifier, localTestingEnabled: true))
        }
    }

    @MainActor @Test func aLocalLaunchOpensAnExistingDataSetWithoutAuthenticationAndKeepsManualLocking() throws {
        let defaults = try #require(UserDefaults(suiteName: "local-unlocked-" + UUID().uuidString))
        defaults.set(12_345, forKey: "dayperkBaseSalary")
        defaults.set(true, forKey: "allDataLocked")
        defaults.set("gothic", forKey: "brewVisualStyle")
        var authentications = 0
        let access = SalaryAccessController(defaults: defaults, startsUnlocked: true) { _, done in
            authentications += 1; done(true)
        }
        #expect(!access.isDataLocked && access.settingsUnlocked && access.canViewIncomeDetails)
        #expect(access.authenticatedUntil == .distantFuture && authentications == 0)
        #expect(!defaults.bool(forKey: "allDataLocked"))
        #expect(defaults.double(forKey: "dayperkBaseSalary") == 12_345)
        #expect(defaults.string(forKey: "brewVisualStyle") == "gothic")
        access.lockAllData()
        #expect(access.isDataLocked && !access.settingsUnlocked)
        access.unlockAllData()
        #expect(authentications == 1 && access.settingsUnlocked)
        access.lockAllData()
        #expect(SalaryAccessController(defaults: defaults, startsUnlocked: true).settingsUnlocked)
    }

    @Test func normalLaunchKeepsProtectionForAnExistingDataSet() throws {
        let defaults = try #require(UserDefaults(suiteName: "normal-protected-" + UUID().uuidString))
        defaults.set(12_345, forKey: "dayperkBaseSalary")
        defaults.set(true, forKey: "allDataLocked")
        let access = SalaryAccessController(defaults: defaults, allowsInitialSetup: true)
        #expect(access.isDataLocked && !access.settingsUnlocked && !access.canViewIncomeDetails)
        #expect(defaults.bool(forKey: "allDataLocked"))
    }

    @Test func badgesRemainVisibleWhenAmountsAreHiddenAndNewPayDataIsSeededOnlyOnce() throws {
        #expect(StatusBarPresentation.title(amount: "123", bundleIdentifier: LocalPreviewMode.paidBundleIdentifier) == "PAY · 123")
        #expect(StatusBarPresentation.title(amount: "", bundleIdentifier: LocalPreviewMode.paidBundleIdentifier) == "PAY")
        #expect(StatusBarPresentation.title(amount: "", bundleIdentifier: LocalPreviewMode.bundleIdentifier) == "TEST")
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("pay-seed-" + UUID().uuidString))
        #expect(LocalPreviewMode.requiresInitialSeed(defaults: defaults, bundleID: LocalPreviewMode.paidBundleIdentifier))
        defaults.set("fr", forKey: "appLanguage")
        #expect(!LocalPreviewMode.requiresInitialSeed(defaults: defaults, bundleID: LocalPreviewMode.paidBundleIdentifier))
        #expect(!LocalPreviewMode.requiresInitialSeed(defaults: defaults, bundleID: "app.dayperk.mac"))
    }
}
