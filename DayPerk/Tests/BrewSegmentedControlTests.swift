import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct BrewSegmentedControlTests {
    @MainActor @Test func choosingCurrentLeaveKindPreservesManualUnpaidChoice() {
        var kind = LeaveKind.compensatory
        var pay = LeavePay.unpaid
        let binding = Binding(get: { kind }, set: { value in
            kind = value
            if value == .compensatory { pay = .paid }
        })
        let control = BrewSegmentedControl(title: "", selection: binding,
            options: LeaveKind.allCases.map { .init(value: $0, title: "") })
        control.selectOption(.compensatory)
        let edge = BrewSegmentedControl<LeaveKind>.destination(current: .compensatory,
            values: LeaveKind.allCases, offset: 1)
        if let edge { control.selectOption(edge) }
        #expect(kind == .compensatory && pay == .unpaid)
        control.selectOption(.general)
        control.selectOption(.compensatory)
        #expect(kind == .compensatory && pay == .paid)
    }

    @Test func arrowNavigationStopsAtEdgesAndHandlesRemovedOptions() {
        #expect(BrewSegmentedControl<Int>.destination(current: 1, values: [0, 1, 2], offset: 1) == 2)
        #expect(BrewSegmentedControl<Int>.destination(current: 1, values: [0, 1, 2], offset: -1) == 0)
        #expect(BrewSegmentedControl<Int>.destination(current: 0, values: [0, 1, 2], offset: -1) == 0)
        #expect(BrewSegmentedControl<Int>.destination(current: 2, values: [0, 1, 2], offset: 1) == 2)
        #expect(BrewSegmentedControl<Int>.destination(current: 2, values: [0, 1], offset: 1) == 0)
        #expect(BrewSegmentedControl<Int>.destination(current: 2, values: [], offset: 1) == nil)
    }

    @Test func selectedLabelInkAdaptsToTheActualAccent() throws {
        let light = BrewSegmentedControl<Bool>.readableForeground(for: Color(red: 0.3, green: 0.85, blue: 0.95))
        let dark = BrewSegmentedControl<Bool>.readableForeground(for: Color(red: 0.18, green: 0.12, blue: 0.35))
        let lightInk = try #require(NSColor(light).usingColorSpace(.sRGB))
        let darkInk = try #require(NSColor(dark).usingColorSpace(.sRGB))
        #expect(lightInk.redComponent < 0.1 && lightInk.greenComponent < 0.1 && lightInk.blueComponent < 0.1)
        #expect(darkInk.redComponent > 0.9 && darkInk.greenComponent > 0.9 && darkInk.blueComponent > 0.9)
    }
}
