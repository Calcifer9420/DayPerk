import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewGoalStatusBadgeTests {
    @Test func cancellationChoicesKeepTheirSkinInOffscreenRendering() throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        let helper = RewardGoalSignedTransferTests()
        let source = helper.goal("准备取消的目标"), target = helper.goal("同期奖励目标")
        let (controller, store) = try helper.seeded([source, target], amounts: [source.id: 8000])
        let before = controller.data
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCancellationChoicesReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in BrewVisualStyle.allCases {
            let content = RewardGoalDeleteConfirmation(goal: source, controller: controller, operationMode: .cancel, close: {})
                .modifier(BrewRewardGoalsTheme())
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                .environment(\.colorScheme, style.palette().scheme).fixedSize(horizontal: false, vertical: true)
            let bitmap = try render(content)
            #expect(bitmap.pixelsWide > 500 && bitmap.pixelsHigh > 250)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: directory.appendingPathComponent(style.rawValue + "-four-choices.png"))
        }
        #expect(controller.data == before && store.writes == 0)
        print("各皮肤取消余额选择后台渲染：" + directory.path)
    }

    @Test func everySkinUsesGreenSuccessRedFailureAndGreyCancellationWithoutShowingAWindow() throws {
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.chinese)
        defer { LocalizationManager.shared.setLanguage(language) }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let visible = NSApp.windows.filter(\.isVisible).map(\.windowNumber)
        let states: [RewardGoalState] = [.active, .completed, .failed, .cancelled]
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkGoalStatusColorReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            for state in states {
                let content = RewardGoalStatusBadge(state: state).controlSize(.small)
                    .buttonStyle(BrewButtonStyle()).environment(\.brewVisualStyleOverride, style)
                    .environment(\.brewPaletteOverride, palette).environment(\.colorScheme, palette.scheme)
                    .padding(12).frame(width: 150, height: 60).background(palette.canvas)
                let bitmap = try render(content)
                let count = (0 ..< bitmap.pixelsHigh).reduce(0) { count, y in
                    count + (0 ..< bitmap.pixelsWide).filter { x in
                        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return false }
                        switch state {
                        case .active, .completed: return color.greenComponent > color.redComponent * 1.22 && color.greenComponent > color.blueComponent * 1.12
                        case .failed, .awaitingDecision: return color.redComponent > color.greenComponent * 1.35 && color.redComponent > color.blueComponent * 1.12
                        case .cancelled: return max(max(color.redComponent, color.greenComponent), color.blueComponent) - min(min(color.redComponent, color.greenComponent), color.blueComponent) < 0.035 && color.redComponent > 0.25 && color.redComponent < 0.80
                        }
                    }.count
                }
                #expect(count > 15, Comment(rawValue: style.rawValue + " " + state.rawValue))
                try #require(bitmap.representation(using: .png, properties: [:]))
                    .write(to: directory.appendingPathComponent(style.rawValue + "-" + state.rawValue + ".png"))
            }
        }
        let gallery = VStack(spacing: 0) {
            ForEach(BrewVisualStyle.allCases) { style in
                HStack(spacing: 12) {
                    Text(style.title).frame(width: 170, alignment: .leading)
                    ForEach(states, id: \.rawValue) { state in RewardGoalStatusBadge(state: state).frame(width: 130) }
                }.controlSize(.small).buttonStyle(BrewButtonStyle()).padding(12)
                    .foregroundStyle(style.palette().color).background(style.palette().canvas)
                    .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                    .environment(\.colorScheme, style.palette().scheme)
            }
        }.frame(width: 770)
        try #require(render(gallery).representation(using: .png, properties: [:]))
            .write(to: directory.appendingPathComponent("all-skins-status-colors.png"))
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier == front)
        #expect(NSApp.windows.filter(\.isVisible).map(\.windowNumber) == visible)
        print("无窗口目标状态配色截图：" + directory.path)
    }

    private func render<V: View>(_ content: V) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: content.transaction { $0.disablesAnimations = true })
        host.sizingOptions = [.intrinsicContentSize]
        host.safeAreaRegions = []
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(host.window == nil)
        return bitmap
    }
}
