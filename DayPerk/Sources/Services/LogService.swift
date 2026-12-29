import OSLog

enum LogService {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "app.dayperk.mac", category: "lifecycle")
    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
    }
}
