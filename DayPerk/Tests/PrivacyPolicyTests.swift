import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct PrivacyPolicyTests {
    @Test func bundledManifestDeclaresTheProductionPreferenceAndMenuTimingReasons() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let uses = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let reasons = Dictionary(uniqueKeysWithValues: try uses.map { use in
            (try #require(use["NSPrivacyAccessedAPIType"] as? String), try #require(use["NSPrivacyAccessedAPITypeReasons"] as? [String]))
        })
        #expect(reasons == ["NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"], "NSPrivacyAccessedAPICategorySystemBootTime": ["35F9.1"]])
    }

    @Test func everySupportedLanguageContainsTheCompletePolicyWithoutFallback() throws {
        let keys = ["privacy.policy.title", "privacy.policy.intro", "privacy.policy.done"]
            + PrivacyPolicyView.sections.flatMap { ["privacy.policy.\($0).title", "privacy.policy.\($0).body"] }
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                let value = bundle.localizedString(forKey: key, value: "missing-policy", table: "Localizable")
                #expect(value != "missing-policy" && value != key && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                        "\(language.rawValue)缺少\(key)")
                #expect(!value.contains("https://example") && !value.contains("TODO"))
                #expect(!value.contains("Nager.Date"))
            }
        }
        #expect(!PreferencePage.display.blocksContent(dataLocked: true, salaryUnlocked: false))
    }

}
