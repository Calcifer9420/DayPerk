import AppKit

enum AppUpdateChannel: String {
    case github = "GitHub"
    static let current: Self? = .github

    var showsBuild: Bool { false }

    @MainActor func open() async -> Bool {
        guard let url = URL(string: "https://github.com/Calcifer9420/DayPerk/releases/latest") else { return false }
        return NSWorkspace.shared.open(url)
    }
}
