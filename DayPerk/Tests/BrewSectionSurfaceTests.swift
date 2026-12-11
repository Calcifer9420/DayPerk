import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewSectionSurfaceTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func emptySectionsDoNotDrawFramesAndPopulatedIncomeUsesTheSharedInkOutline() async throws {
        let store = UserDataStore.shared
        let original = store.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        try store.replace(with: [:])
        LocalizationManager.shared.setLanguage(.chinese)
        let model = DayPerkModel(authenticate: { _, done in done(true) }, restoringBackup: true, goalNotifications: SectionSurfaceNotifications())
        model.access.dataDidUnlock = nil
        model.access.unlockAllData()
        model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore()
            model.shortcuts.stop()
            try? store.replace(with: original)
            LocalizationManager.shared.setLanguage(language)
            AppearanceSettings.shared.reloadFromStorage()
        }
        for _ in 0 ..< 4 { await Task.yield() }
        #expect(model.access.settingsUnlocked)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSharedSectionBorderReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
        for populated in [false, true] {
            let values: [WithdrawableBenefit] = populated ? [.init(name: "公积金", monthlyAmount: 7200)] : []
            try model.regional.saveBenefits(values, region: .china, currency: "CNY")
            let before = store.dictionaryRepresentation()
            let plain = try await capture(form(model, outlined: false, style: .ink))
            let outlined = try await capture(form(model, outlined: true, style: .ink))
            let changed = addedDarkPixels(outlined, comparedWith: plain)
            #expect(populated ? changed > 150 : changed == 0, Comment(rawValue: "额外收入共用外框 " + String(populated) + " " + String(changed)))
            try png(outlined).write(to: directory.appendingPathComponent(populated ? "ink-extra-income-outlined.png" : "ink-extra-income-empty-outlined.png"))
            #expect(model.withdrawableBenefits(region: .china, currency: "CNY") == values)
            #expect(NSDictionary(dictionary: store.dictionaryRepresentation()).isEqual(to: before))
        }
        let rules = WorkRhythm()
        let ruleContent = Form {
            WorkScheduleRulesEditor(rhythm: .constant(rules), fallback: model.configuration.referenceSchedule, calendar: model.workCalendar)
        }.formStyle(.grouped).scrollContentBackground(.hidden)
            .frame(width: 760, height: 360).background(Color.white)
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light)
        let rulesPlain = try await capture(ruleContent)
        let rulesShared = try await capture(ruleContent.modifier(BrewFormSurface()))
        #expect(addedDarkPixels(rulesShared, comparedWith: rulesPlain) == 0)
        try png(rulesShared).write(to: directory.appendingPathComponent("ink-empty-special-rules.png"))
        let regular = try await capture(Form {
            BrewSection("每月收入") {
                LabeledContent("基本工资", value: "¥30,000.00")
                LabeledContent("固定津贴", value: "¥800.00")
            }
        }.formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
            .frame(width: 760, height: 280).background(Color.white)
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light))
        try png(regular).write(to: directory.appendingPathComponent("ink-standard-section.png"))
        let customPlain = try await capture(form(model, outlined: false, style: .custom))
        let customShared = try await capture(form(model, outlined: true, style: .custom))
        #expect(try png(customPlain) == png(customShared))
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
        print("共用分区外框后台截图：" + directory.path)
    }

    @ViewBuilder private func form(_ model: DayPerkModel, outlined: Bool, style: BrewVisualStyle) -> some View {
        let content = Form { WithdrawableBenefitsSection(model: model, region: .china, currency: "CNY") }
            .formStyle(.grouped).scrollContentBackground(.hidden)
        Group {
            if outlined { content.modifier(BrewFormSurface()) }
            else { content }
        }.frame(width: 760, height: 360).background(Color.white)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).buttonStyle(BrewButtonStyle())
    }

    private func capture<V: View>(_ content: V) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: content.transaction { $0.disablesAnimations = true })
        host.sizingOptions = [.intrinsicContentSize]
        host.safeAreaRegions = []
        let size = host.fittingSize
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 8 {
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return bitmap
    }

    private func addedDarkPixels(_ image: NSBitmapImageRep, comparedWith baseline: NSBitmapImageRep) -> Int {
        guard image.pixelsWide == baseline.pixelsWide && image.pixelsHigh == baseline.pixelsHigh else { return 0 }
        var count = 0
        for y in 0 ..< image.pixelsHigh {
            for x in 0 ..< image.pixelsWide {
                guard let current = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                      let old = baseline.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let brightness = (current.redComponent + current.greenComponent + current.blueComponent) / 3
                let previous = (old.redComponent + old.greenComponent + old.blueComponent) / 3
                if brightness < 0.72 && previous - brightness > 0.15 { count += 1 }
            }
        }
        return count
    }

    private func png(_ bitmap: NSBitmapImageRep) throws -> Data {
        try #require(bitmap.representation(using: .png, properties: [:]))
    }
}

private struct SectionSurfaceNotifications: RewardGoalNotificationService {
    func requestAuthorization(completion: @escaping (Bool) -> Void) { completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { completion(nil) }
}
