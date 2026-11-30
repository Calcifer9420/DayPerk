import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct PreferencesPerformanceTests {
    @MainActor private final class PaydayDraft: ObservableObject {
        @Published var rule = PaydayRule()
    }

    private struct PaydayFields: View {
        @ObservedObject var draft: PaydayDraft
        var body: some View { PaydayDatePicker(rule: $draft.rule).frame(width: 620).padding(20) }
    }

    @MainActor @Test func firstPaydayModeChangeKeepsTheSameLayoutSize() async {
        let draft = PaydayDraft()
        let host = NSHostingView(rootView: PaydayFields(draft: draft))
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        for usesLastDay in [false, true, false] {
            draft.rule.usesLastDay = usesLastDay
            try? await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            #expect(abs(host.fittingSize.height - size.height) < 0.5)
            #expect(abs(host.fittingSize.width - size.width) < 0.5)
        }
    }

    @Test func artworkDecodesOffMainAndKeepsThumbnailSizesSeparate() async throws {
        let first = try #require(await Task.detached {
            #expect(!Thread.isMainThread)
            return BrewCollectionPainting.painting(named: "CountryRoadNight", tone: .original, pixelSize: 512)
        }.value)
        let cached = try #require(BrewCollectionPainting.painting(named: "CountryRoadNight", tone: .original, pixelSize: 512))
        #expect(first.size == cached.size)
        let larger = try #require(BrewCollectionPainting.painting(named: "CountryRoadNight", tone: .original, pixelSize: 1024))
        #expect(larger !== first && larger.size.width > first.size.width)
        #expect(max(first.size.width, first.size.height) <= 512)
    }

    @Test func cachedTranslationsStaySeparateAcrossLanguages() {
        let manager = LocalizationManager.shared
        let key = "ui.last_day_of_month.9de7e7f4"
        let english = manager.string(for: key, language: "en")
        let chinese = manager.string(for: key, language: "zh-Hans")
        #expect(english != chinese)
        #expect(manager.string(for: key, language: "en") == english)
        #expect(manager.string(for: key, language: "zh-Hans") == chinese)
        #expect(manager.string(for: key, language: "missing-language") == english)
    }

    @Test func fixedDatesBeyondTheMonthResolveToItsLastDay() throws {
        let calendar = Calendar(identifier: .gregorian)
        let rule = PaydayRule(usesLastDay: false, day: 31)
        for (year, month, expected) in [(2026, 2, 28), (2028, 2, 29), (2026, 4, 30), (2026, 12, 31)] {
            let date = try #require(rule.date(year: year, month: month, plan: WorkPlan(), calendar: calendar))
            #expect(calendar.component(.day, from: date) == expected)
            #expect(calendar.component(.month, from: date) == month)
            #expect(rule.day == 31)
        }
    }
}
