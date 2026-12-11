import Foundation

enum BrewCelebrationEvent: CaseIterable {
    case payday, clockOut, goalAchieved
}

enum PaydayAnimationRenderer: String {
    case bean

    static func resolve(_ styleID: String) -> Self { Self(rawValue: styleID) ?? .bean }
}

enum ClockOutAnimationRenderer: String {
    case confetti

    static func resolve(_ styleID: String) -> Self { Self(rawValue: styleID) ?? .confetti }
}

struct BrewCelebrationConfiguration: Equatable {
    var payday = PaydayAnimationRenderer.bean.rawValue
    var clockOut = ClockOutAnimationRenderer.confetti.rawValue
    var goalAchieved = "confetti"

    func styleID(for event: BrewCelebrationEvent) -> String {
        switch event {
        case .payday: payday
        case .clockOut: clockOut
        case .goalAchieved: goalAchieved
        }
    }

    var paydayRenderer: PaydayAnimationRenderer { .resolve(payday) }
    var clockOutRenderer: ClockOutAnimationRenderer { .resolve(clockOut) }
}

struct BrewCelebrationCatalog {
    static let bundled = Self()
    var defaults = BrewCelebrationConfiguration()
    var skins: [BrewVisualStyle: BrewCelebrationConfiguration] = [:]

    func configuration(for skin: BrewVisualStyle) -> BrewCelebrationConfiguration { skins[skin] ?? defaults }
}

extension BrewVisualStyle {
    var celebrationAnimations: BrewCelebrationConfiguration { BrewCelebrationCatalog.bundled.configuration(for: self) }
}
