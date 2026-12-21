import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct RewardGoalsRedesignVisualTests {
    private var directory: URL { FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGoalsRedesignReview") }

    @Test func everySkinHasAVisibleEmptyTrackAndDistinctSignedStates() throws {
        for style in BrewVisualStyle.presets {
            let palette = style.palette()
            func track(_ fraction: Double) throws -> CGImage {
                try image(BrewRewardGoalTrackDrawing(style: style, palette: palette, fraction: fraction, phase: 0.3, hovered: false)
                    .frame(width: 360, height: 28).background(palette.canvas))
            }
            let empty = try track(0), positive = try track(0.68), negative = try track(-0.23)
            let background = try image(palette.canvas.frame(width: 360, height: 28))
            #expect(visibleTrackColumns(empty, comparedWith: background) > 0.7, Comment(rawValue: style.rawValue + " 空槽应完整可见"))
            #expect(try png(empty) != png(positive) && png(positive) != png(negative), Comment(rawValue: style.rawValue + " 正负状态应有区别"))
        }
    }

    @Test func completedLossLayersRemainDistinctFromTheFollowingPartialLayer() throws {
        for style in BrewVisualStyle.presets {
            let palette = style.palette()
            func track(_ fraction: Double) throws -> CGImage {
                try image(BrewRewardGoalTrackDrawing(style: style, palette: palette, fraction: fraction, phase: 0.3, hovered: false)
                    .frame(width: 360, height: 28).background(palette.canvas))
            }
            let hundred = try track(-1), hundredTen = try track(-1.1), twoTen = try track(-2.1), large = try track(-100.1)
            #expect(try png(hundred) != png(hundredTen), Comment(rawValue: style.rawValue + " -100%与-110%应有图像区别"))
            #expect(try png(hundredTen) != png(twoTen), Comment(rawValue: style.rawValue + " -110%与-210%应换色"))
            #expect(large.width == hundred.width && large.height == hundred.height)
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func realThemeEditorsAndAllProgressVariantsProduceReviewableNativeScreenshots() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let originalLanguage = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(originalLanguage) }
        let domain = "app.dayperk.tests.goals-redesign." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let notifications = RedesignNotifications()
        let controller = RewardGoalsController(defaults: defaults, notifications: notifications)
        let goal = RewardGoal(name: "周末咖啡", reward: "在喜欢的咖啡店坐一下午", targetAmount: 300, currencyCode: "CNY",
                              startDay: "2026-12-01", deadlineDay: "2026-12-31", checkMode: .daily, allowsNegative: true)
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            let card = VStack(alignment: .leading, spacing: 14) {
                Text(style.title).font(.title2.weight(.semibold))
                RewardGoalProgressView(fraction: 0, label: "¥0 / ¥300")
                RewardGoalProgressView(fraction: 0.68, label: "¥204 / ¥300")
                RewardGoalProgressView(fraction: -0.23, label: "−¥69 / ¥300")
            }.padding(24).frame(width: 640, height: 270).background(palette.canvas)
            try await save(themed(card, style: style), size: CGSize(width: 640, height: 270), name: style.rawValue + "-progress")
            let layers = VStack(alignment: .leading, spacing: 12) {
                Text(style.title).font(.title2.weight(.semibold))
                ForEach([-1.0, -1.1, -2.1, -10.1, -100.1], id: \.self) { fraction in
                    RewardGoalProgressView(fraction: fraction, label: "累计亏损")
                }
            }.padding(24).frame(width: 640, height: 390).background(palette.canvas)
            try await save(themed(layers, style: style), size: CGSize(width: 640, height: 390), name: style.rawValue + "-loss-layers")
            let editor = RewardGoalEditor(goal: goal, controller: controller, close: {})
            try await save(themed(editor, style: style), size: CGSize(width: 630, height: 560), name: style.rawValue + "-editor-fixed")
            var ongoing = goal; ongoing.deadlineDay = nil; ongoing.checkMode = .weekly
            try await save(themed(RewardGoalEditor(goal: ongoing, controller: controller, close: {}), style: style),
                           size: CGSize(width: 630, height: 560), name: style.rawValue + "-editor-ongoing")
        }
        for phase in [0.0, 0.25, 0.5, 0.75] {
            let style = BrewVisualStyle.cyberpunk
            let pulse = BrewRewardGoalTrackDrawing(style: style, palette: style.palette(), fraction: 0.68, phase: phase, hovered: false)
                .frame(width: 640, height: 56).background(style.palette().canvas)
            try png(image(pulse)).write(to: directory.appendingPathComponent("cyber-pulse-" + String(phase) + ".png"))
        }
        for style in [BrewVisualStyle.custom, .ink, .gothic, .porcelain, .cyberpunk] {
            try await save(themed(RewardGoalAllocationEditor(controller: controller), style: style),
                           size: CGSize(width: 560, height: 350), name: style.rawValue + "-allocation-editor")
            try await save(themed(RewardGoalDeadlineDecision(goal: goal, controller: controller, businessDay: "2026-12-06", close: {}), style: style),
                           size: CGSize(width: 560, height: 350), name: style.rawValue + "-deadline-editor")
            let preview = BrewRewardGoalPreviewSession()
            let selected = Set(preview.controller.goals[1 ... 2].map(\.id))
            try await save(themed(RewardGoalImportSelector(goal: preview.controller.goals[0], controller: preview.controller,
                selected: selected, confirm: { _ in }, close: {}), style: style),
                size: CGSize(width: 560, height: 620), name: style.rawValue + "-import-selector")
            try await save(themed(RewardGoalEditor(goal: preview.controller.goals[3], controller: preview.controller,
                calendar: BrewStylePreviewSession.calendar, businessDay: BrewRewardGoalPreviewSession.businessDay, close: {}), style: style),
                size: CGSize(width: 630, height: 560), name: style.rawValue + "-completed-editor")
            try await save(themed(RewardGoalAllocationEditor(controller: preview.controller,
                calendar: BrewStylePreviewSession.calendar, businessDay: BrewRewardGoalPreviewSession.businessDay, isTodaySettled: true), style: style),
                size: CGSize(width: 560, height: 620), name: style.rawValue + "-settled-allocation-editor")
            try await save(themed(RewardGoalDeadlineDecision(goal: preview.controller.goals[4], controller: preview.controller,
                calendar: BrewStylePreviewSession.calendar, businessDay: BrewRewardGoalPreviewSession.businessDay, close: {}), style: style),
                size: CGSize(width: 560, height: 350), name: style.rawValue + "-expired-decision")
            try await save(themed(RewardGoalTransferOut(goal: preview.controller.goals[4], controller: preview.controller,
                close: {}), style: style), size: CGSize(width: 560, height: 430), name: style.rawValue + "-transfer-out")
            try await save(themed(RewardGoalDeleteConfirmation(goal: preview.controller.goals[0], controller: preview.controller,
                operationMode: .cancel, close: {}), style: style),
                size: CGSize(width: 560, height: 430), name: style.rawValue + "-cancel-confirmation")
        }
        for language in [AppLanguage.french, .german] {
            LocalizationManager.shared.setLanguage(language)
            try await save(themed(RewardGoalEditor(goal: goal, controller: controller, close: {}), style: .ink),
                           size: CGSize(width: 630, height: 560), name: language.rawValue + "-editor-fixed")
            if language == .french {
                try await save(themed(RewardGoalEditor(goal: goal, controller: controller, close: {}), style: .cyberpunk),
                               size: CGSize(width: 630, height: 560), name: "fr-cyber-editor-fixed")
            }
        }
        LocalizationManager.shared.setLanguage(.chinese)
        for style in [BrewVisualStyle.ink, .gothic, .postImpressionism] {
            try await save(BrewStylePreviewView(style: style, page: .goals),
                size: CGSize(width: 900, height: 740), name: style.rawValue + "-full-goal-preview")
        }
        #expect(controller.goals.isEmpty && notifications.requests == 0 && notifications.deliveries == 0)
        print("目标重设计原生截图：" + directory.path)
    }

    private func themed<V: View>(_ content: V, style: BrewVisualStyle) -> some View {
        let palette = style.palette()
        return content.modifier(BrewRewardGoalsTheme()).buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())
            .toggleStyle(BrewToggleStyle(checkbox: true)).preferredColorScheme(palette.scheme).tint(palette.color)
            .fontDesign(style.skin.fontDesign).foregroundStyle(.primary)
            .environment(\.rewardGoalReducedMotionOverride, true)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
            .environment(\.locale, LocalizationManager.shared.currentLocale)
    }

    private func save<V: View>(_ content: V, size: CGSize, name: String) async throws {
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 12 { await Task.yield(); host.layoutSubtreeIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(0.003)) }
        #expect(!window.isVisible)
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if name.hasSuffix("-editor-fixed") || name.hasSuffix("-editor-ongoing") { #expect(bitmap.pixelsWide == 1260) }
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: directory.appendingPathComponent(name + ".png"))
        if name.contains("editor") {
            let metadata: [String: Any] = ["requestedSize": [size.width, size.height], "actualPixels": [bitmap.pixelsWide, bitmap.pixelsHigh]]
            try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys])
                .write(to: directory.appendingPathComponent(name + ".json"))
        }
    }

    private func visibleTrackColumns(_ image: CGImage, comparedWith background: CGImage) -> Double {
        let bitmap = NSBitmapImageRep(cgImage: image), plain = NSBitmapImageRep(cgImage: background)
        var visible = 0
        let range = (12 ..< image.width - 12)
        for x in range {
            var difference = 0.0
            for y in 4 ..< image.height - 4 {
                guard let a = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), let b = plain.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                difference = max(difference, max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent), abs(a.blueComponent - b.blueComponent)))
            }
            if difference > 0.075 { visible += 1 }
        }
        return Double(visible) / Double(range.count)
    }

    private func image<V: View>(_ content: V) throws -> CGImage {
        let renderer = ImageRenderer(content: content); renderer.scale = 2
        return try #require(renderer.cgImage)
    }
    private func png(_ image: CGImage) throws -> Data { try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])) }
}

private final class RedesignNotifications: RewardGoalNotificationService {
    var requests = 0
    var deliveries = 0
    func requestAuthorization(completion: @escaping (Bool) -> Void) { requests += 1; completion(false) }
    func deliver(_ event: RewardGoalCompletion, completion: @escaping (RewardGoalNotificationFailure?) -> Void) { deliveries += 1; completion(nil) }
}
