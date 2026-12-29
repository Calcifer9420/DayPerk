import AppKit
import SwiftUI
import Testing
import Vision
@testable import DayPerk

@MainActor @Suite(.serialized)
struct RewardGoalSignedTransferUITests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func cancellationShowsFourExplicitBalanceChoicesWithoutSavingOrOpeningAWindow() throws {
        let helper = RewardGoalSignedTransferTests()
        let source = helper.goal("Source"), target = helper.goal("Receiver")
        let (controller, store) = try helper.seeded([source, target], amounts: [source.id: 8000])
        let original = controller.data, language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCancellationChoicesReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let image = try capture(RewardGoalDeleteConfirmation(goal: source, controller: controller, operationMode: .cancel, close: {}), width: 560)
        let value = try text(image).joined().replacingOccurrences(of: " ", with: "")
        for key in ["forfeit", "transfer", "sevenDays", "oneMonth"] {
            #expect(value.contains(L10n.text("goals.cancel_balance." + key).replacingOccurrences(of: " ", with: "")))
        }
        try png(image).write(to: directory.appendingPathComponent("four-explicit-cancellation-choices.png"))
        #expect(controller.data == original && store.writes == 0)
        print("取消余额四选一后台渲染：" + directory.path)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func importPreviewStopsAtTheTargetAndShowsAShortCapacityErrorForAnInvalidatedDraft() throws {
        let helper = RewardGoalSignedTransferTests()
        let source = helper.goal("Source", amount: 1000), target = helper.goal("Receiver", amount: 300)
        let (controller, store) = try helper.seeded([source, target], amounts: [source.id: 8000, target.id: 22000])
        let before = controller.data
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCappedGoalImportReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #expect(controller.canImport([source.id], into: target))
        let exact = try capture(RewardGoalImportSelector(goal: target, controller: controller, selected: [source.id], confirm: { _ in }, close: {}), width: 560)
        let exactText = try text(exact).joined().replacingOccurrences(of: " ", with: "")
        #expect(exactText.contains("100%") && !exactText.contains(L10n.text("goals.error.capacity")))
        try png(exact).write(to: directory.appendingPathComponent("exactly-100-percent.png"))
        var lowered = target
        lowered.targetAmount = 250
        #expect(!controller.canImport([source.id], into: lowered))
        let invalid = try capture(RewardGoalImportSelector(goal: lowered, controller: controller, selected: [source.id], confirm: { _ in }, close: {}), width: 560)
        let invalidText = try text(invalid).joined().replacingOccurrences(of: " ", with: "")
        #expect(invalidText.contains(L10n.text("goals.error.capacity")))
        try png(invalid).write(to: directory.appendingPathComponent("draft-capacity-error.png"))
        #expect(controller.data == before && store.writes == 0)
        print("目标导入上限原生截图：" + directory.path)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func newGoalEditorAndItsImportSelectorExposeTheExistingNegativeBalanceWithoutSavingIt() throws {
        let helper = RewardGoalSignedTransferTests()
        let source = helper.goal("DebtSource"), draft = helper.goal("NewDraft", allowsNegative: true)
        let (controller, store) = try helper.seeded([source], amounts: [source.id: -30000])
        let original = controller.data, language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSignedGoalImportReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let editor = try capture(RewardGoalEditor(goal: draft, controller: controller, close: {}), width: 630)
        let editorText = try text(editor)
        #expect(editorText.joined().replacingOccurrences(of: " ", with: "").contains(L10n.text("goals.import.title")))
        try png(editor).write(to: directory.appendingPathComponent("new-draft-import-button.png"))
        let selector = try capture(RewardGoalImportSelector(goal: draft, controller: controller, selected: [source.id],
            confirm: { _ in }, close: {}), width: 560)
        let selectedText = try text(selector)
        let joined = selectedText.joined(separator: " ").replacingOccurrences(of: "−", with: "-")
        #expect(joined.contains("DebtSource") && joined.contains("300.00") && joined.contains("-"))
        try png(selector).write(to: directory.appendingPathComponent("new-draft-selected-negative-source.png"))
        #expect(controller.data == original && store.writes == 0)
        print("新建目标负金额导入原生截图：" + directory.path)
        print("负金额选择器OCR：" + selectedText.joined(separator: " | "))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func showcaseMasksAnOpenEditorAndHistoricalProgressWithoutChangingTheGoal() throws {
        let helper = RewardGoalSignedTransferTests()
        let active = helper.goal("Active", amount: 12345)
        var history = helper.goal("History")
        history.state = .failed
        history.failedAt = Date()
        history.failedAmount = 370
        let (controller, store) = try helper.seeded([active, history], amounts: [history.id: 37000])
        var fraction: Double?
        func panel(masked: Bool) -> some View {
            VStack {
                RewardGoalCard(goal: history, masked: masked)
                    .environment(\.rewardGoalProgressRenderer, RewardGoalProgressRenderer { progress in
                        fraction = progress.fraction
                        return AnyView(Color.clear)
                    })
                RewardGoalEditor(goal: active, controller: controller, masked: masked, close: {})
            }
        }
        let visible = try capture(panel(masked: false), width: 630)
        let visibleText = try text(visible).joined().replacingOccurrences(of: " ", with: "")
        #expect(fraction == 0.37 && visibleText.contains("12345"))
        let protected = try capture(panel(masked: true), width: 630, afterDisplaying: panel(masked: false))
        let protectedText = try text(protected).joined().replacingOccurrences(of: " ", with: "")
        #expect(fraction == 0 && !protectedText.contains("12345") && protectedText.contains("Active"))
        #expect(controller.goals.first?.targetAmount == active.targetAmount && store.writes == 0)
    }

    private func capture<V: View>(_ content: V, width: CGFloat, afterDisplaying previous: V? = nil) throws -> CGImage {
        func frame(_ view: V) -> some View {
            view.transaction { $0.disablesAnimations = true }
                .fixedSize(horizontal: false, vertical: true).frame(width: width)
        }
        let host = NSHostingView(rootView: frame(previous ?? content))
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: width, height: 700),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.backgroundColor = .clear; window.isOpaque = false
        window.contentView = host; host.frame = CGRect(x: 0, y: 0, width: width, height: 700)
        defer { window.contentView = nil; window.close() }
        if previous != nil {
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            host.layoutSubtreeIfNeeded()
            host.rootView = frame(content)
        }
        for _ in 0 ..< 6 {
            RunLoop.main.run(until: Date().addingTimeInterval(0.015))
            host.layoutSubtreeIfNeeded()
            let height = ceil(host.fittingSize.height)
            try #require(height > 100 && height < 1200)
            window.setContentSize(CGSize(width: width, height: height))
            host.frame = CGRect(x: 0, y: 0, width: width, height: height)
        }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(host.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = host.bounds.size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return try #require(bitmap.cgImage)
    }

    private func text(_ image: CGImage) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate; request.recognitionLanguages = ["zh-Hans", "en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }
}
