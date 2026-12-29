import Foundation

enum PaydayAnimationRenderer: String {
    case bean
    static func resolve(_ styleID: String) -> Self { Self(rawValue: styleID) ?? .bean }
}

enum ClockOutAnimationRenderer: String {
    case confetti
    static func resolve(_ styleID: String) -> Self { Self(rawValue: styleID) ?? .confetti }
}
