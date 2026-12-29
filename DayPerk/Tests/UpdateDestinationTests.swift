import AppKit
import Testing
@testable import DayPerk

@MainActor struct UpdateDestinationTests {
    @Test func updatesUsePublicReleases() {
        #expect(AppUpdateChannel.current == .github)
    }

    @Test func versionReadsCurrentBundle() throws {
        let version = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(!AppUpdateChannel.github.showsBuild)
        #expect(AppUpdateRow.version(in: .main, channel: .github) == version)
    }
}
