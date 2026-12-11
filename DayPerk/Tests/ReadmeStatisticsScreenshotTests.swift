import Foundation
import Testing

@MainActor @Suite(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.documentation.functional-export"))
struct ReadmeStatisticsScreenshotTests {
    @Test func exportCurrentBilingualStatistics() throws {
        try DocumentationScreenshotTests().exportReadmeStatistics()
    }
}
