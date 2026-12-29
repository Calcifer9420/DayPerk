import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor
struct ReportCellLayoutTests {
    @Test func leaveDoesNotResizeOrShiftDate() throws {
        func render(_ detail: String?) throws -> NSBitmapImageRep {
            let view = WorkReportCell(value: "周四 12/17", numeric: false, detail: detail)
                .font(.body).monospacedDigit().frame(width: 96).padding(.vertical, 12)
                .background(Color.white).environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            renderer.isOpaque = true
            renderer.colorMode = .linear
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        let ordinary = try render(nil)
        for label in ["公共假期 · 加班", "调休上班 · 带薪 0.5 d", "带薪 0.5 d", "Paid 0.5 d · Unpaid 0.5 d"] {
            let result = try render(label)
            try #require(result.size == ordinary.size)
            var differences = 0
            for y in 0..<ordinary.pixelsHigh {
                for x in 0..<ordinary.pixelsWide where ordinary.colorAt(x: x, y: y) != result.colorAt(x: x, y: y) {
                    differences += 1
                    try #require(y >= ordinary.pixelsHigh - 24)
                }
            }
            #expect(differences > 0)
        }
    }
}
