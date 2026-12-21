import Foundation

struct SalaryProfile: Codable, Identifiable {
    var id = UUID()
    var name: String
    var currency = "CNY"
    var monthlySalary: Double
    var workdaysPerMonth: Int
    var createdAt = Date()
    var updatedAt = Date()

    init(name: String, monthlySalary: Double, workdaysPerMonth: Int, currency: String = "CNY") {
        (self.name, self.monthlySalary, self.workdaysPerMonth, self.currency) = (name, monthlySalary, workdaysPerMonth, currency)
    }
}

struct ReferenceSchedule: Codable, Identifiable {
    var id = UUID()
    var startTime: Date
    var endTime: Date
    var workdays: Set<Weekday> = Set(Weekday.allCases.filter { (2 ... 6).contains($0.calendarWeekday) })
    var isActive = true
    var createdAt = Date()
    var updatedAt = Date()
}

enum Weekday: String, Codable, CaseIterable {
    case monday = "Monday", tuesday = "Tuesday", wednesday = "Wednesday", thursday = "Thursday"
    case friday = "Friday", saturday = "Saturday", sunday = "Sunday"

    var calendarWeekday: Int { (Self.allCases.firstIndex(of: self)! + 1) % 7 + 1 }
}

extension Date {
    static func createTime(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }
}

extension SalaryProfile {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try values.decode(String.self, forKey: .name), monthlySalary: try values.decode(Double.self, forKey: .monthlySalary), workdaysPerMonth: try values.decode(Int.self, forKey: .workdaysPerMonth))
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
        currency = try values.decodeIfPresent(String.self, forKey: .currency) ?? currency
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? createdAt
        updatedAt = try values.decodeIfPresent(Date.self, forKey: .updatedAt) ?? updatedAt
    }
}

extension ReferenceSchedule {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(startTime: try values.decode(Date.self, forKey: .startTime), endTime: try values.decode(Date.self, forKey: .endTime))
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? id
        workdays = try values.decodeIfPresent(Set<Weekday>.self, forKey: .workdays) ?? workdays
        isActive = try values.decodeIfPresent(Bool.self, forKey: .isActive) ?? isActive
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? createdAt
        updatedAt = try values.decodeIfPresent(Date.self, forKey: .updatedAt) ?? updatedAt
    }
}
