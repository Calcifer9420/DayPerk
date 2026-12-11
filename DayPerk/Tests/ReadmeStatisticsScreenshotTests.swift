import Foundation
import Testing

@MainActor @Suite(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.documentation.styles"))
struct ReadmeStatisticsScreenshotTests {
    @Test func exportCurrentBilingualStatistics() throws {
        try DocumentationScreenshotTests().exportReadmeStatistics()
    }
}
