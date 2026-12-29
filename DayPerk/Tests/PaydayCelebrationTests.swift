import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct PaydayCelebrationTests {
    private func calendar(_ zone: String = "UTC") -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: zone)!
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func fixedMonthEndAndLeapYearDatesMatchOnlyTheActualPayday() {
        let c = calendar(), plan = WorkPlan()
        let fixed = PaydayRule(usesLastDay: false, day: 31)
        for (year, day) in [(2026, 28), (2028, 29)] {
            #expect(fixed.includes(date(year, 2, day, calendar: c), plan: plan, calendar: c))
            #expect(!fixed.includes(date(year, 2, day - 1, calendar: c), plan: plan, calendar: c))
        }
        #expect(PaydayRule().includes(date(2026, 11, 30, calendar: c), plan: plan, calendar: c))
        #expect(!PaydayRule().includes(date(2026, 11, 29, calendar: c), plan: plan, calendar: c))
    }

    @Test func anAdvancedPaydayCanBelongToTheFollowingMonth() throws {
        let c = calendar(), plan = WorkPlan(weekdays: Set(2 ... 6))
        let rule = PaydayRule(usesLastDay: false, day: 1, advanceOnRestDay: true)
        let advanced = date(2026, 1, 30, calendar: c)
        #expect(rule.includes(advanced, plan: plan, calendar: c))
        #expect(try #require(rule.displayDate(on: advanced, plan: plan, calendar: c)) == advanced)
        #expect(!rule.includes(date(2026, 2, 1, calendar: c), plan: plan, calendar: c))
        var makeup = plan
        makeup.dateOverrides["2026-01-31"] = true
        #expect(rule.includes(date(2026, 1, 31, calendar: c), plan: makeup, calendar: c))
        #expect(!rule.includes(date(2026, 1, 30, calendar: c), plan: makeup, calendar: c))
    }

    @Test func paydayDisplayUsesTheCivilMonthBeforeTheAccountingDayStarts() throws {
        let c = calendar("America/Los_Angeles")
        let instant = try #require(ISO8601DateFormatter().date(from: "2026-03-01T08:30:00Z"))
        let plan = WorkPlan(dayStartMinute: 240)
        #expect(WorkPlan.dayKey(plan.businessDayStart(for: instant, calendar: c), calendar: c) == "2026-02-28")
        let rule = PaydayRule(usesLastDay: false, day: 15)
        let shown = try #require(rule.displayDate(on: instant, plan: plan, calendar: c))
        #expect(WorkPlan.dayKey(shown, calendar: c) == "2026-03-15")
        #expect(!rule.includes(instant, plan: plan, calendar: c))
    }

    @Test func aLongRestPeriodRetainsTheSameAdvancedPaydayAcrossYearEnd() throws {
        let c = calendar(), lastWorkday = date(2025, 12, 31, calendar: calendar())
        let plan = WorkPlan(weekdays: [], dateOverrides: ["2025-12-31": true])
        let rule = PaydayRule(usesLastDay: false, day: 31, advanceOnRestDay: true)
        let march = try #require(rule.date(year: 2026, month: 3, plan: plan, calendar: c))
        #expect(march == lastWorkday)
        #expect(rule.includes(lastWorkday, plan: plan, calendar: c))
        #expect(rule.displayDate(on: lastWorkday, plan: plan, calendar: c) == lastWorkday)
        #expect(!rule.includes(date(2026, 1, 1, calendar: c), plan: plan, calendar: c))
    }

    @Test func paydayUsesTheConfiguredWorkTimeZone() throws {
        let instant = try #require(ISO8601DateFormatter().date(from: "2026-11-30T07:30:00Z"))
        let rule = PaydayRule(usesLastDay: false, day: 30)
        #expect(!rule.includes(instant, plan: WorkPlan(), calendar: calendar("America/Los_Angeles")))
        #expect(rule.includes(instant, plan: WorkPlan(), calendar: calendar("Asia/Tokyo")))
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func workSettingsSavePaydayBeforeSalarySetupWithoutChangingPayData() throws {
        let store = UserDataStore.shared, previous = store.dictionaryRepresentation()
        defer {
            do { try store.replace(with: previous) }
            catch { Issue.record("无法恢复隔离测试配置：\(error)") }
            PayrollDeductionSettings.shared.reloadFromStorage()
        }
        for region in [PayrollRegion.china, .unitedStates] {
            let policy = region == .china ? RegionalPayrollPolicy.custom
                : try #require(PayrollCatalog.bundled.policies.first { $0.id == "us-san-jose" })
            let input = RegionalPayInput()
            try store.replace(with: [
                "dayperkPayrollRegion": region.rawValue,
                "dayperkRegionalPolicy": JSONEncoder().encode(policy),
                "dayperkRegionalPayInput": JSONEncoder().encode(input),
                "dayperkWorkTimeZone": region == .china ? "Asia/Shanghai" : "America/Los_Angeles",
            ])
            PayrollDeductionSettings.shared.reloadFromStorage()
            let model = DayPerkModel(authenticate: { _, done in done(true) })
            defer { model.tracking.shutdown() }
            let before = model.configuration
            #expect(before.baseSalary == 0 && before.housingAllowance == 0)
            var settings = before
            settings.payday = PaydayRule(usesLastDay: false, day: 15, advanceOnRestDay: true)

            settings.baseSalary = 114_514; settings.housingAllowance = 1000
            settings.workdaysPerMonth = 31; settings.currency = .eur
            settings.payroll.contributionBase = 1234
            settings.includeHousingFundInEstimate = !before.includeHousingFundInEstimate
            try model.saveWorkConfiguration(settings)
            let after = model.configuration
            #expect(after.payday == settings.payday)
            #expect(after.baseSalary == before.baseSalary && after.housingAllowance == before.housingAllowance)
            #expect(after.workdaysPerMonth == before.workdaysPerMonth && after.currency == before.currency)
            #expect(after.payroll == before.payroll && after.includeHousingFundInEstimate == before.includeHousingFundInEstimate)
            #expect(model.regional.input == input && model.regional.selectedPolicy == policy)
            let persisted = try #require(store.data(forKey: "dayperkPaydayRule"))
            #expect(try JSONDecoder().decode(PaydayRule.self, from: persisted) == settings.payday)
            let reopened = DayPerkModel(authenticate: { _, done in done(true) })
            defer { reopened.tracking.shutdown() }
            #expect(reopened.payday == settings.payday && reopened.regional.region == region)
            #expect(reopened.baseSalary == 0 && reopened.housingAllowance == 0)
            settings.payday.day = 32
            #expect(throws: DayPerkInputError.self) { try model.saveWorkConfiguration(settings) }
            #expect(store.data(forKey: "dayperkPaydayRule") == persisted)
            if region == .china {
                #expect(throws: DayPerkInputError.self) { try model.saveConfiguration(before) }
            }
        }
    }

    @MainActor @Test func nativeScenesCoverEveryLanguageWithoutAnOpaqueBackdrop() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkNativePaydayReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let titles = ["zh-Hans": "发工资啦！", "zh-Hant": "發薪水啦！", "en": "Payday!", "fr": "Jour de paie !",
                      "de": "Zahltag!", "ja": "給料日！", "ko": "월급날!"]
        var renderedTitles = Set<Data>()
        for language in titles.keys.sorted() {
            #expect(PaydayCelebrationScene.title(for: language) == titles[language])
            let image = try render(language: language, elapsed: 2.5)
            let pixels = try rgba(image)
            let alpha = stride(from: 3, to: pixels.count, by: 4).map { pixels[$0] }
            #expect(alpha.filter { $0 > 0 }.count > image.width * image.height / 20)
            #expect(alpha.filter { $0 == 0 }.count > image.width * image.height / 2)
            for (x, y) in [(0, 0), (429, 0), (0, 599), (429, 599)] {
                #expect(pixels[(y * image.width + x) * 4 + 3] == 0)
            }
            renderedTitles.insert(Data(pixels))
            try write(image, to: directory.appendingPathComponent(language + ".png"))
            for (suffix, color) in [("light", NSColor(srgbRed: 0.96, green: 0.94, blue: 0.86, alpha: 1)),
                                    ("dark", NSColor(srgbRed: 0.02, green: 0.1, blue: 0.14, alpha: 1))] {
                let composite = try compose(image, background: color)
                let compositedPixels = try rgba(composite)
                let backgroundPixels = try rgba(compose(image, background: color, includesOverlay: false))
                for (x, y) in [(0, 0), (429, 0), (0, 599), (429, 599)] {
                    let offset = (y * image.width + x) * 4
                    #expect(compositedPixels[offset ..< offset + 4] == backgroundPixels[offset ..< offset + 4])
                }
                try write(composite, to: directory.appendingPathComponent(language + "-" + suffix + ".png"))
            }
        }
        #expect(renderedTitles.count == titles.count)
        print("原生发薪日透明与明暗合成截图：" + directory.path)
    }

    @MainActor @Test func completionClearsTheSceneAndReducedMotionKeepsAStaticCelebration() async throws {
        for elapsed in [PaydayCelebrationState.duration, PaydayCelebrationState.duration + 1] {
            let image = try render(language: "en", elapsed: elapsed)
            let bytes = try rgba(image)
            #expect(stride(from: 3, to: bytes.count, by: 4).allSatisfy { bytes[$0] == 0 })
        }
        let host = NSHostingView(rootView: PaydayCelebrationScene(language: "en", accent: BrewTheme.mint.nsColor,
            elapsed: 0.2, reduceMotion: true))
        host.sizingOptions = []; host.wantsLayer = true
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 430, height: 600),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.frame = NSRect(x: 0, y: 0, width: 430, height: 600)
        func capture() throws -> CGImage {
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try #require(bitmap.cgImage)
        }
        var previous: [UInt8]?, reference: [UInt8]?, stableFrames = 0
        for attempt in 0 ..< 8 {
            try await Task.sleep(for: .milliseconds(25))
            let candidate = try rgba(capture())
            stableFrames = previous == candidate ? stableFrames + 1 : 1
            previous = candidate
            if stableFrames == 3 {
                reference = candidate
                print("ReduceMotion同一原生hosting连续三帧稳定，warmup=\(attempt + 1)")
                break
            }
        }
        let still = try #require(reference, "同一原生hosting在8帧内未能形成连续三帧稳定RGBA")
        #expect(stride(from: 3, to: still.count, by: 4).filter { still[$0] > 0 }.count > still.count / 80)
        #expect(still[3] == 0)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkNativePaydayReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, elapsed) in [0.2, 1.2, 2.4].enumerated() {
            host.rootView = PaydayCelebrationScene(language: "en", accent: BrewTheme.mint.nsColor, elapsed: elapsed, reduceMotion: true)
            try await Task.sleep(for: .milliseconds(25))
            let image = try capture()
            let candidate = try rgba(image)
            let difference = zip(still, candidate).map { abs(Int($0) - Int($1)) }
            print("ReduceMotion稳定后原始RGBA sample=\(index) elapsed=\(elapsed) max=\(difference.max() ?? 0) mean=\(Double(difference.reduce(0, +)) / Double(difference.count))")
            let identical = still == candidate
            #expect(identical)
            try write(image, to: directory.appendingPathComponent("static-stable-\(index).png"))
        }
        #expect(!window.isVisible)
        let early = try rgba(render(language: "en", elapsed: 1))
        let late = try rgba(render(language: "en", elapsed: 5))
        #expect(early != late)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeLifecycleKeepsOneTenSecondCelebrationAcrossUpdates() async throws {
        let view = PaydayCelebrationView.PassiveNativeView(frame: NSRect(x: 0, y: 0, width: 430, height: 600))
        var starts = 0, finishes = 0
        view.configure(language: "en", accent: BrewTheme.mint.nsColor, reduceMotion: false,
                       didStart: { starts += 1 }, didFinish: { finishes += 1 })
        let window = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = view
        defer { view.cancel(); window.contentView = nil; window.close() }
        for _ in 0 ..< 20 {
            if starts == 1 { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        try #require(starts == 1)
        #expect(finishes == 0)
        #expect(view.hitTest(NSPoint(x: 215, y: 300)) == nil)
        #expect(!view.acceptsFirstResponder && !window.isVisible)
        view.configure(language: "fr", accent: NSColor.systemOrange, reduceMotion: false,
                       didStart: { starts += 1 }, didFinish: { finishes += 1 })
        try await Task.sleep(for: .seconds(2.5))
        view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let native = try rgba(try #require(bitmap.cgImage))
        #expect(native[3] == 0)
        #expect(stride(from: 3, to: native.count, by: 4).filter { native[$0] == 0 }.count > bitmap.pixelsWide * bitmap.pixelsHigh / 2)
        #expect(stride(from: 3, to: native.count, by: 4).filter { native[$0] > 0 }.count > bitmap.pixelsWide * bitmap.pixelsHigh / 20)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkNativePaydayReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("native-mounted.png"))
        try await Task.sleep(for: .seconds(6.3))
        #expect(starts == 1 && finishes == 0)
        try await Task.sleep(for: .seconds(1.5))
        #expect(starts == 1 && finishes == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(finishes == 1)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func reducedMotionCompletesOnceAndCancellationStopsPendingWork() async throws {
        var starts = 0, finishes = 0, cancelledFinishes = 0, pendingStarts = 0, pendingFinishes = 0
        let active = PaydayCelebrationView.PassiveNativeView(frame: NSRect(x: 0, y: 0, width: 430, height: 600))
        let cancelled = PaydayCelebrationView.PassiveNativeView(frame: active.frame)
        let pending = PaydayCelebrationView.PassiveNativeView(frame: active.frame)
        active.configure(language: "ja", accent: BrewTheme.mint.nsColor, reduceMotion: true,
                         didStart: { starts += 1 }, didFinish: { finishes += 1 })
        cancelled.configure(language: "ko", accent: BrewTheme.mint.nsColor, reduceMotion: true,
                            didStart: {}, didFinish: { cancelledFinishes += 1 })
        pending.configure(language: "de", accent: BrewTheme.mint.nsColor, reduceMotion: true,
                          didStart: { pendingStarts += 1 }, didFinish: { pendingFinishes += 1 })
        let window = NSWindow(contentRect: active.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        let cancelledWindow = NSWindow(contentRect: cancelled.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        let pendingWindow = NSWindow(contentRect: pending.bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; cancelledWindow.isReleasedWhenClosed = false; pendingWindow.isReleasedWhenClosed = false
        window.contentView = active; cancelledWindow.contentView = cancelled; pendingWindow.contentView = pending
        pending.cancel()
        pendingWindow.contentView = nil
        defer {
            active.cancel(); cancelled.cancel(); pending.cancel()
            window.contentView = nil; cancelledWindow.contentView = nil
            window.close(); cancelledWindow.close(); pendingWindow.close()
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(starts == 1 && finishes == 0)
        cancelled.cancel()
        cancelledWindow.contentView = nil
        try await Task.sleep(for: .seconds(2.7))
        #expect(starts == 1 && finishes == 1)
        #expect(cancelledFinishes == 0 && pendingStarts == 0 && pendingFinishes == 0)
        #expect(!window.isVisible && !cancelledWindow.isVisible)
    }

    @MainActor private func render(language: String, elapsed: Double, reduceMotion: Bool = false) throws -> CGImage {
        let renderer = ImageRenderer(content: PaydayCelebrationScene(language: language, accent: BrewTheme.mint.nsColor,
            elapsed: elapsed, reduceMotion: reduceMotion).frame(width: 430, height: 600))
        renderer.isOpaque = false; renderer.scale = 1
        return try #require(renderer.cgImage)
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Array(UnsafeBufferPointer(start: try #require(context.data).assumingMemoryBound(to: UInt8.self), count: image.width * image.height * 4))
    }

    private func compose(_ image: CGImage, background: NSColor, includesOverlay: Bool = true) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(background.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        if includesOverlay { context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)) }
        return try #require(context.makeImage())
    }

    private func write(_ image: CGImage, to url: URL) throws {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: url)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func billingTransitionsStartAndCancelTheCelebrationWithoutChangingUserOptions() async throws {
        let model = DayPerkModel(authenticate: { _, completion in completion(true) })
        defer { model.endPaydayCelebration(); model.tracking.shutdown() }
        model.access.unlockAllData()
        model.access.setSensitiveInformationHidden(false, privacy: model.privacy)
        var configuration = model.configuration
        configuration.baseSalary = 114_514
        configuration.currency = .cny
        configuration.payday = PaydayRule(usesLastDay: false, day: model.workCalendar.component(.day, from: Date()))
        configuration.dateOverrides[WorkPlan.dayKey(Date(), calendar: model.workCalendar)] = true
        try model.saveConfiguration(configuration)
        let saved = model.configuration
        let host = NSHostingView(rootView: DayPerkDashboardView(model: model, openSettings: { _ in }))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 430, height: model.preferredPanelHeight),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
        window.contentView = host; window.orderFront(nil)
        defer { window.orderOut(nil); window.close() }
        model.tracking.setWorking(false)
        model.tracking.setWorking(true)
        let first = try #require(model.paydayCelebration)
        #expect(first.started == nil)
        for _ in 0 ..< 400 {
            if model.paydayCelebration?.started != nil { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        try #require(model.paydayCelebration?.started != nil, "实际面板没有启动发薪日动画")
        model.tracking.updatePlan(model.tracking.plan)
        #expect(model.paydayCelebration?.id == first.id)
        model.tracking.setWorking(false)
        #expect(model.paydayCelebration == nil)
        model.tracking.setWorking(true)
        #expect(model.paydayCelebration?.id != first.id)
        model.access.lockAllData()
        #expect(model.paydayCelebration == nil)
        #expect(model.configuration.payday == saved.payday)
        #expect(model.configuration.rhythm == saved.rhythm)
        #expect(model.configuration.baseSalary == saved.baseSalary)
        #expect(model.configuration.timeZoneID == saved.timeZoneID)
    }
}
