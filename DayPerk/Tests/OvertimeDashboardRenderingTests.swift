import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimeDashboardRenderingTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func actualDashboardRendersTheSameDailyOvertimeAmountsAsItsModel() throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer {
            LocalizationManager.shared.setLanguage(language)
            AppearanceSettings.shared.reloadFromStorage()
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkOvertimeDashboardReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let benefits = [WithdrawableBenefit(id: "fund", name: "固定提取", monthlyAmount: 500)]
        let settings: [String: Any] = ["dayperkBaseSalary": 10000.0,
            "userProfile_current": try JSONEncoder().encode(SalaryProfile(name: "隔离成分测试", monthlySalary: 12000, workdaysPerMonth: 22)),
            "payrollIncludeAnnualBonus": true, "payrollAnnualBonusBase": 12000.0, "payrollAnnualBonusMonths": 1.0,
            "dayperkWithdrawableBenefitsV2": try JSONEncoder().encode(["CN:CNY": benefits])]
        for deduct in [false, true] {
            try OvertimeTimeValueTests().withIncomeModel(foreign: false, deduct: deduct, additionalPreferences: settings, overtimeRule: nil) { model, now in
                model.access.unlockAllData()
                model.appearance.selectStyle(.custom)
                let key = model.businessTodayKey
                let reference = model.tracking.plan.scheduledReferenceSeconds(for: key)
                try model.tracking.correctToday(seconds: reference / 4, at: now)
                for (registeredOvertime, multiplier) in [(false, 1.0), (true, 1.0), (true, 2.0), (true, 1.5)] {
                    try model.saveCalendar(overrides: [key: true], overtime: registeredOvertime ? [key: multiplier] : [:],
                                           days: [:], requests: [], changed: [key])
                    if !deduct {
                        let daily = registeredOvertime ? 10000 / 21.75 / 8 * (reference / 3600) * multiplier
                            : 13500 / Double(model.currentMonthWorkdays)
                        #expect(abs(model.expectedIncome(for: model.today) - PayrollCalculator.money(daily)) < 0.011)
                        #expect(abs(model.today.earned - daily / 4) < 0.000001)
                        #expect(abs(model.monthEarned - 500 - daily / 4) < 0.000001)
                    }
                    #expect(model.currentTimeValueBasis.isOvertime == registeredOvertime)
                    let values = [model.minuteRate, model.today.earned, model.expectedIncome(for: model.today), model.settledBalance, model.monthEarned]
                    let image = try capture(DayPerkDashboardView(model: model, openSettings: { _ in }))
                    let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                    let name = "actual-dashboard-" + (deduct ? "aftertax" : "pretax") + (registeredOvertime ? "-overtime-M" : "-ordinary-M") + String(multiplier)
                    try png.write(to: directory.appendingPathComponent(name + ".png"))
                    try model.rateExplanation.write(to: directory.appendingPathComponent(name + "-formula.txt"), atomically: true, encoding: .utf8)
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate; request.recognitionLanguages = ["zh-Hans", "en-US"]
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    let numeric = lines.map { $0.filter { $0.isNumber || $0 == "." } }
                    for value in values {
                        let expected = String(format: "%.2f", value)
                        #expect(numeric.contains(where: { $0.contains(expected) }), "M=\(multiplier) 原生面板未显示 \(expected)：\(lines)")
                    }
                    if registeredOvertime {
                        #expect(model.rateExplanation.contains(L10n.text("time_value.overtime_equivalent")))
                        #expect(!model.rateExplanation.contains(L10n.text("time_value.incremental_tax")))
                        #expect(model.rateOvertimeHighlight != nil)
                        #expect(model.rateExplanation.hasPrefix(model.rateOvertimeHighlight ?? "不存在的加班费项"))
                        #expect(model.rateExplanation.filter { $0 == "÷" }.count == 2)
                        #expect(!(model.rateOvertimeHighlight ?? "").hasPrefix("+"))
                    } else {
                        #expect(model.rateOvertimeHighlight == nil)
                        #expect(model.rateExplanation.filter { $0 == "÷" }.count == 3)
                    }
                    print("独立加班日实际浮窗 deduct=\(deduct) registered=\(registeredOvertime) M=\(multiplier) OCR：\(lines)")
                }
            }
        }
        print("加班一致口径真实浮窗截图：" + directory.path)
    }

    private func capture<V: View>(_ content: V) throws -> CGImage {
        let host = NSHostingView(rootView: content.transaction { $0.disablesAnimations = true }
            .fixedSize(horizontal: false, vertical: true).frame(width: 430))
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 430, height: 900),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua); window.contentView = host
        host.frame = CGRect(x: 0, y: 0, width: 430, height: 900)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 8 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.015))
            host.layoutSubtreeIfNeeded()
            let height = ceil(host.fittingSize.height)
            try #require(height.isFinite && height > 300 && height < 1500)
            window.setContentSize(CGSize(width: 430, height: height))
            host.frame = CGRect(x: 0, y: 0, width: 430, height: height)
        }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 860, pixelsHigh: Int(host.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = host.bounds.size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return try #require(bitmap.cgImage)
    }
}
