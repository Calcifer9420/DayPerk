import Combine
import Foundation

enum MenuBarAmountContent: String, CaseIterable, Identifiable {
    case earned, balance
    var id: Self { self }
    var title: String { L10n.text("settings.menu_amount_content." + rawValue) }
    func value(earned: Double, balance: Double) -> Double { self == .earned ? earned : balance }
}

final class MoneyDisplaySettings: ObservableObject {
    static let shared = MoneyDisplaySettings()
    @Published private(set) var currentCurrency: SupportedCurrency
    @Published private(set) var displayDecimalPlaces: Int
    @Published private(set) var menuBarDecimalPlaces: Int
    @Published private(set) var menuBarAmountContent: MenuBarAmountContent
    @Published private(set) var menuBarAmountColors: Bool
    private let defaults: any UserDataPreferences

    var systemCurrency: SupportedCurrency { SupportedCurrency(rawValue: Locale.current.currency?.identifier ?? "CNY") ?? .cny }
    var currencySymbol: String { (currentCurrency == .system ? systemCurrency : currentCurrency).symbol }

    init(defaults: any UserDataPreferences = UserDataStore.shared) {
        self.defaults = defaults
        currentCurrency = SupportedCurrency(rawValue: defaults.string(forKey: "appCurrency") ?? "system") ?? .system
        displayDecimalPlaces = min(2, max(0, defaults.object(forKey: "amountDecimalPlaces") as? Int ?? 2))
        menuBarDecimalPlaces = min(2, max(0, defaults.integer(forKey: "menuBarDecimalPlaces")))
        menuBarAmountContent = MenuBarAmountContent(rawValue: defaults.string(forKey: "menuBarAmountContent") ?? "") ?? .earned
        menuBarAmountColors = defaults.object(forKey: "menuBarAmountColors") as? Bool ?? true
    }
    func reloadFromStorage() {
        let value = MoneyDisplaySettings(defaults: defaults)
        currentCurrency = value.currentCurrency; displayDecimalPlaces = value.displayDecimalPlaces; menuBarDecimalPlaces = value.menuBarDecimalPlaces
        menuBarAmountContent = value.menuBarAmountContent; menuBarAmountColors = value.menuBarAmountColors
    }
    func setCurrency(_ currency: SupportedCurrency) {
        currentCurrency = currency
        defaults.set(currency.rawValue, forKey: "appCurrency")
    }
    func setDisplayPrecision(_ value: Int) {
        displayDecimalPlaces = min(2, max(0, value))
        defaults.set(displayDecimalPlaces, forKey: "amountDecimalPlaces")
    }
    func setMenuBarPrecision(_ value: Int) {
        menuBarDecimalPlaces = min(2, max(0, value))
        defaults.set(menuBarDecimalPlaces, forKey: "menuBarDecimalPlaces")
    }

    func setMenuBarAmountContent(_ value: MenuBarAmountContent) {
        menuBarAmountContent = value
        defaults.set(value.rawValue, forKey: "menuBarAmountContent")
    }

    func setMenuBarAmountColors(_ value: Bool) {
        menuBarAmountColors = value
        defaults.set(value, forKey: "menuBarAmountColors")
    }

    static func normalizedForDisplay(_ amount: Double, decimalPlaces: Int) -> Double {
        guard amount.isFinite else { return 0 }
        let scale = pow(10.0, Double(min(2, max(0, decimalPlaces))))
        return (amount * scale).rounded(.toNearestOrEven) == 0 ? 0 : amount
    }

    func formatAmount(_ amount: Double, currencyCode: String? = nil) -> String {
        let formatter = NumberFormatter()
        formatter.locale = LocalizationManager.shared.currentLocale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = displayDecimalPlaces
        formatter.maximumFractionDigits = displayDecimalPlaces
        let value = Self.normalizedForDisplay(amount, decimalPlaces: displayDecimalPlaces)
        let number = formatter.string(from: NSNumber(value: value)) ?? "0"
        let symbol = currencyCode.flatMap(SupportedCurrency.init(rawValue:))?.symbol ?? currencySymbol
        if ["de", "fr"].contains(LocalizationManager.shared.effectiveLanguageCode) {
            return number + "\u{00a0}" + symbol
        }
        return symbol + number
    }
}
