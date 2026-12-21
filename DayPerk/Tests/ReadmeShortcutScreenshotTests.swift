import Foundation
import Testing

@MainActor @Suite(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.documentation.styles"))
struct ReadmeShortcutScreenshotTests {
    @Test func exportCurrentBilingualShortcutPages() throws {
        try DocumentationScreenshotTests().exportReadmeShortcutSettings()
    }
}
