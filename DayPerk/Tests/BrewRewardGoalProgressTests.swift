import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewRewardGoalProgressTests {
    @Test func twoSkinsCanSelectDifferentGoalAnimationProvidersWithoutChangingSettlement() {
        let catalog = BrewCelebrationCatalog(skins: [.ink: .init(goalAchieved: "ink-test"), .cyberpunk: .init(goalAchieved: "cyber-test")])
        var providers: [String] = []
        let renderers = RewardGoalCelebrationCatalog(providers: [
            "ink-test": .init(duration: 1.5, reducedMotionDuration: 0.3) { _ in providers.append("ink"); return AnyView(Color.black) },
            "cyber-test": .init(duration: 8.2, reducedMotionDuration: 0.8) { _ in providers.append("cyber"); return AnyView(Color.cyan) }
        ])
        var durations: [TimeInterval] = [], reducedDurations: [TimeInterval] = []
        for style in [BrewVisualStyle.ink, .cyberpunk] {
            let provider = renderers.provider(for: catalog.configuration(for: style).styleID(for: .goalAchieved))
            _ = provider.render(Date())
            durations.append(provider.displayDuration(reducedMotion: false))
            reducedDurations.append(provider.displayDuration(reducedMotion: true))
        }
        #expect(providers == ["ink", "cyber"])
        #expect(durations == [1.5, 8.2] && reducedDurations == [0.3, 0.8])
        #expect(BrewVisualStyle.allCases.allSatisfy { $0.celebrationAnimations.goalAchieved == "confetti" })
        #expect(BrewStylePreviewView.pages.contains(.goals))
    }

    @Test func cyberEnergyHasVisibleSegmentsPulseAndDistinctLossState() throws {
        let palette = BrewVisualStyle.cyberpunk.palette()
        let first = try image(BrewRewardGoalTrackDrawing(style: .cyberpunk, palette: palette, fraction: 0.7, phase: 0.15, hovered: false).frame(width: 360, height: 28).background(palette.canvas))
        let second = try image(BrewRewardGoalTrackDrawing(style: .cyberpunk, palette: palette, fraction: 0.7, phase: 0.65, hovered: false).frame(width: 360, height: 28).background(palette.canvas))
        let loss = try image(BrewRewardGoalTrackDrawing(style: .cyberpunk, palette: palette, fraction: -0.7, phase: 0.15, hovered: false).frame(width: 360, height: 28).background(palette.canvas))
        #expect(try png(first) != png(second))
        #expect(try png(first) != png(loss))
        let bitmap = NSBitmapImageRep(cgImage: first)
        let center = first.height / 2
        let brightness = (20 ..< first.width - 20).map { x -> Double in
            guard let color = bitmap.colorAt(x: x, y: center)?.usingColorSpace(.sRGB) else { return 0 }
            return color.greenComponent
        }
        let crossings = zip(brightness, brightness.dropFirst()).filter { ($0.0 > 0.3) != ($0.1 > 0.3) }.count
        #expect(crossings >= 16)
        let next = NSBitmapImageRep(cgImage: second)
        let changed = (20 ..< Int(Double(first.width) * 0.67)).filter { x in
            guard let before = bitmap.colorAt(x: x, y: center)?.usingColorSpace(.sRGB),
                  let after = next.colorAt(x: x, y: center)?.usingColorSpace(.sRGB) else { return false }
            return abs(before.greenComponent - after.greenComponent) > 0.015
        }.count
        #expect(changed > first.width / 5)
    }

    @Test(.enabled(if: ["app.dayperk.tests.reward-goals-ui", "app.dayperk.tests.reward-goals-redesign"].contains(Bundle.main.bundleIdentifier ?? "")))
    func nativeEditorDoesNotRequestPermissionOnOpenAndReturnKeySaves() async throws {
        let domain = "app.dayperk.tests.goal-editor." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let notifications = GoalUINotifications()
        let controller = RewardGoalsController(defaults: defaults, notifications: notifications)
        let goal = RewardGoal(name: "原生按钮测试", reward: "一本书", targetAmount: 200, currencyCode: "CNY", startDay: "2026-12-01")
        var closed = false
        let host = NSHostingView(rootView: RewardGoalEditor(goal: goal, controller: controller, close: { closed = true }))
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 630, height: 650), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        host.frame = CGRect(x: 0, y: 0, width: 630, height: 650)
        window.orderFront(nil)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 8 { await Task.yield(); host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.003)) }
        #expect(notifications.requests == 0 && controller.goals.isEmpty)
        window.makeFirstResponder(host)
        let enter = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36))
        window.sendEvent(enter)
        for _ in 0 ..< 3 { await Task.yield(); host.layoutSubtreeIfNeeded() }
        #expect(closed && controller.goals.count == 1)
        #expect(controller.goals.first?.name == goal.name && controller.goals.first?.systemNotification == false)
        #expect(window.frame.maxX < 0 && notifications.requests == 0 && notifications.deliveries == 0)
    }

    @Test(.enabled(if: ["app.dayperk.tests.reward-goals-ui", "app.dayperk.tests.reward-goals-redesign"].contains(Bundle.main.bundleIdentifier ?? "")))
    func everyThemeAndTheRealGoalsPageRenderWithoutNotificationPermissionOrUserData() async throws {
        try #require(["app.dayperk.tests.reward-goals-ui", "app.dayperk.tests.reward-goals-redesign"].contains(Bundle.main.bundleIdentifier ?? ""))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkRewardGoalsReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let before = UserDataStore.shared.dictionaryRepresentation()
        let originalLanguage = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer {
            try? UserDataStore.shared.replace(with: before)
            AppearanceSettings.shared.reloadFromStorage()
            LocalizationManager.shared.setLanguage(originalLanguage)
        }
        let domain = "app.dayperk.tests.goals-ui." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let notifications = GoalUINotifications()
        let controller = RewardGoalsController(defaults: defaults, notifications: notifications)
        let first = RewardGoal(name: "周末咖啡", reward: "在喜欢的咖啡店坐一下午", targetAmount: 300, currencyCode: "CNY", startDay: "2026-12-01")
        try controller.save(first)
        let settled = BrewStylePreviewSession.calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 18))!
        controller.refresh(samples: [.init(day: "2026-12-01", currencyCode: "CNY", amount: 186, settledAt: settled)], businessDay: "2026-12-01", calendar: .current)
        let second = RewardGoal(name: "下一次小旅行", reward: "给自己放一天假", targetAmount: 600, currencyCode: "CNY", startDay: "2026-12-02", allowsNegative: true)
        try controller.save(second)
        let samples = [RewardGoalSample(day: "2026-12-01", currencyCode: "CNY", amount: 186, settledAt: settled), .init(day: "2026-12-02", currencyCode: "CNY", amount: -120, settledAt: settled)]
        controller.refresh(samples: samples, businessDay: "2026-12-02", calendar: .current)
        #expect(controller.progress[first.id]?.amount == 126)
        #expect(controller.progress[second.id]?.amount == -60)
        for style in [BrewVisualStyle.custom, .cyberpunk, .ink, .gothic, .porcelain] {
            let palette = style.palette()
            let page = RewardGoalsView(controller: controller, currencyCode: "CNY")
                .frame(width: 760, height: 650).background(palette.canvas).modifier(BrewRewardGoalsTheme())
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
                .environment(\.colorScheme, palette.scheme).environment(\.rewardGoalReducedMotionOverride, true)
                .buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())
                .tint(palette.color).fontDesign(style.fontDesign)
            let capture = try await nativeImage(page, size: CGSize(width: 760, height: 650))
            try png(capture).write(to: directory.appendingPathComponent(style.rawValue + "-multiple-goals.png"))
            let preview = BrewStylePreviewView(style: style == .custom ? .cyberpunk : style, page: .goals)
                .environment(\.rewardGoalReducedMotionOverride, true)
            let previewImage = try await nativeImage(preview, size: CGSize(width: 900, height: 740))
            try png(previewImage).write(to: directory.appendingPathComponent(style.rawValue + "-goals-preview.png"))
            #expect(previewImage.width == 1800 && previewImage.height == 1480)
        }
        for style in BrewVisualStyle.presets {
            let palette = style.palette()
            let content = VStack(alignment: .leading, spacing: 20) {
                Text(style.title).font(.title2)
                RewardGoalProgressView(fraction: 0.68, label: "¥204 / ¥300")
                RewardGoalProgressView(fraction: -0.23, label: "−¥69 / ¥300")
            }.padding(20).frame(width: 420, height: 180).background(palette.canvas).modifier(BrewRewardGoalsTheme())
                .foregroundStyle(palette.color).environment(\.colorScheme, palette.scheme)
                .environment(\.rewardGoalReducedMotionOverride, true).environment(\.brewVisualStyleOverride, style)
                .environment(\.brewPaletteOverride, palette)
            let capture = try await nativeImage(content, size: CGSize(width: 420, height: 180))
            try png(capture).write(to: directory.appendingPathComponent(style.rawValue + "-signed-progress.png"))
        }
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        model.tracking.discardForRestore(); model.shortcuts.stop()
        model.access.unlockAllData(); model.access.unlockSettings()
        try model.goals.save(first); try model.goals.save(second)
        model.goals.refresh(samples: samples, businessDay: "2026-12-02", calendar: .current)
        let actual = DayPerkPreferencesView(model: model, initialPage: .goals)
            .frame(width: 980, height: 820).environment(\.rewardGoalReducedMotionOverride, true)
        let actualImage = try await nativeImage(actual, size: CGSize(width: 980, height: 820))
        #expect(actualImage.width == 1960 && actualImage.height == 1640)
        try png(actualImage).write(to: directory.appendingPathComponent("actual-goals-preferences-980x820.png"))
        let editor = RewardGoalEditor(goal: first, controller: controller, close: {})
            .modifier(BrewRewardGoalsTheme()).environment(\.brewVisualStyleOverride, BrewVisualStyle.ink)
            .environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette()).environment(\.rewardGoalReducedMotionOverride, true)
        let editorImage = try await nativeImage(editor, size: CGSize(width: 630, height: 650))
        try png(editorImage).write(to: directory.appendingPathComponent("goal-editor.png"))
        #expect(notifications.requests == 0 && notifications.deliveries == 0)
        print("奖励目标原生页面、预览、正负进度与编辑器截图：" + directory.path)
    }

    private func nativeImage<V: View>(_ content: V, size: CGSize) async throws -> CGImage {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 12 { await Task.yield(); host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.003)) }
        #expect(!window.isVisible)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.cgImage)
    }
    private func image<V: View>(_ content: V) throws -> CGImage {
        let renderer = ImageRenderer(content: content); renderer.scale = 2
        return try #require(renderer.cgImage)
    }
    private func png(_ image: CGImage) throws -> Data { try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])) }
}

private final class GoalUINotifications: RewardGoalNotificationService {
    var requests = 0
    var deliveries = 0
    func requestAuthorization(completion: @escaping (Bool) -> Void) { requests += 1; completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { deliveries += 1; completion(nil) }
}
