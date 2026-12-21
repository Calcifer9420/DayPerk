import SwiftUI

struct BrewDateRangePicker: View {
    var title: String
    @Binding var start: Date
    @Binding var end: Date?
    var calendar: Calendar
    var startEditable = true

    var body: some View {
        BrewDatePicker(title: title, selection: $start, calendar: calendar, showsLabel: false,
            rangeEnd: end == nil ? nil : $end, startEditable: startEditable, formField: true)
            .controlSize(.small)
            .disabled(end == nil && !startEditable)
    }
}
