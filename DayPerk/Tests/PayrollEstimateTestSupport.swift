@testable import DayPerk

extension RegionalPayEstimate {
    var nationalTax: Double { taxes.filter { $0.level == .national }.reduce(0) { $0 + $1.amount } }
    var subnationalTax: Double { taxes.filter { $0.level != .national }.reduce(0) { $0 + $1.amount } }
    func tax(_ id: String) -> Double { taxes.first { $0.id == id }?.amount ?? 0 }
    func line(_ id: String) -> PayrollAmountLine? { frozenLines.first { $0.id == id } }
}
