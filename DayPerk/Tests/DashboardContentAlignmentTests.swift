import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct DashboardContentAlignmentTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func actualAndPreviewPanelsShareTheContentGridForEveryTheme() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.english)
        let model = DayPerkModel(authenticate: { _, complete in complete(true) })
        model.access.unlockAllData(); model.workStatus.setEnabled(false)
        defer {
            model.tracking.shutdown(); LocalizationManager.shared.setLanguage(language)
            try? UserDataStore.shared.replace(with: before); AppearanceSettings.shared.reloadFromStorage()
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkDashboardAlignmentReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var rows: [[String: Any]] = []
        for style in BrewVisualStyle.allCases {
            await Task.detached { BrewStyleArtworkPreparation.prepare(style, windowPixelSize: 512, panelPixelSize: 1024) }.value
            model.appearance.selectStyle(style)
            var session = BrewStylePreviewSession()
            session.working = model.tracking.state.isWorking; session.caffeine = model.tracking.state.caffeineEnabled
            let actual = try await capture(DayPerkDashboardView(model: model, openSettings: { _ in }), style: style)
            let preview = try await capture(BrewStylePreviewPanel(style: style, session: .constant(session)), style: style)
            try checkGrid(actual.frames, style: style, name: "actual")
            try checkGrid(preview.frames, style: style, name: "preview")
            for key in actual.frames.keys where key.hasPrefix("dashboard-") {
                let first = try #require(actual.frames[key]), second = try #require(preview.frames[key])
                let leadingMatches = key == "dashboard-payday" || abs(first.minX - second.minX) < 0.5
                #expect(leadingMatches && abs(first.maxX - second.maxX) < 0.5,
                        "\(style.rawValue)/\(key) 实际和预览横向网格不同")
            }
            if [.cubism, .porcelain, .ink].contains(style) {
                try png(actual.image).write(to: directory.appendingPathComponent(style.rawValue + "-actual.png"))
                try png(preview.image).write(to: directory.appendingPathComponent(style.rawValue + "-preview.png"))
            }
            rows.append(["style": style.rawValue,
                "actual": actual.frames.mapValues(Self.fields), "preview": preview.frames.mapValues(Self.fields)])
        }
        #expect(rows.count == BrewVisualStyle.allCases.count)
        try JSONSerialization.data(withJSONObject: ["scope": "430点宽的原生离屏实际与预览浮窗；文字及控件layout frame对齐；皮肤内透明边距保留，不把外框等同于可见轮廓", "cases": rows], options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("alignment.json"))
        print("浮窗共享网格原生验证：" + directory.path)
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func longAmountsAndLocalizedStatusesKeepTheirOwnReadableSpace() async throws {
        let language = LocalizationManager.shared.currentLanguage
        defer { LocalizationManager.shared.setLanguage(language) }
        for locale in [AppLanguage.chinese, .english, .french, .german] {
            LocalizationManager.shared.setLanguage(locale)
            let header = DashboardHeaderSection(appearance: .shared, earned: "¥999,999,999,999,999.99", status: .unpaidOvertime)
                .frame(width: 386).padding(.horizontal, DashboardContentPresentation.outerInset)
            let result = try await capture(header, style: .cubism)
            let amount = try #require(result.frames["dashboard-earned"]), status = try #require(result.frames["dashboard-status"])
            #expect(abs(amount.minX - 38) < 0.5 && abs(status.maxX - 392) < 0.5)
            #expect(amount.width > 60 && status.width > 60 && amount.maxX <= status.minX)
            #expect(amount.height == ceil(38 * 1.3) && status.height <= amount.height)
        }
    }

    private func checkGrid(_ frames: [String: CGRect], style: BrewVisualStyle, name: String) throws {
        let caffeine = L10n.text("ui.caffeine_keep_awake.06a5f5a3"), working = L10n.text("ui.working_track_earnings.6c6c56ea")
        for key in ["dashboard-earned", "dashboard-tracking-label", "dashboard-switch-label." + caffeine,
                    "dashboard-switch-label." + working, "dashboard-pay-label", "dashboard-pay-value"] {
            #expect(abs(try #require(frames[key]).minX - 38) < 0.5, "\(style.rawValue)/\(name)/\(key) 左侧未对齐")
        }
        for key in ["dashboard-status", "dashboard-switch-control." + caffeine, "dashboard-switch-control." + working, "dashboard-payday"] {
            #expect(abs(try #require(frames[key]).maxX - 392) < 0.5, "\(style.rawValue)/\(name)/\(key) 右侧未对齐")
        }
        for key in ["dashboard-controls-card", "dashboard-daily-card", "dashboard-pay-card"] {
            let frame = try #require(frames[key])
            #expect(abs(frame.minX - 22) < 0.5 && abs(frame.maxX - 408) < 0.5,
                    "\(style.rawValue)/\(name)/\(key) 卡片未对齐")
        }
    }

    private func capture<V: View>(_ view: V, style: BrewVisualStyle) async throws -> (frames: [String: CGRect], image: CGImage) {
        let box = DashboardAlignmentFrames()
        let root = view.environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).environment(\.brewArtworkPixelSize, 1024)
            .fontDesign(style.skin.fontDesign).transaction { $0.disablesAnimations = true }
            .fixedSize(horizontal: false, vertical: true).frame(width: 430)
            .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                GeometryReader { geometry in
                    let _ = { box.frames = anchors.mapValues { geometry[$0] } }()
                    Color.clear.allowsHitTesting(false)
                }
            }
        let host = NSHostingView(rootView: root)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 430, height: 900),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.backgroundColor = .clear; window.isOpaque = false
        window.appearance = style.palette().appKitAppearance; window.contentView = host
        host.frame = CGRect(x: 0, y: 0, width: 430, height: 900)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 4 {
            await Task.yield(); try await Task.sleep(for: .milliseconds(12))
            host.layoutSubtreeIfNeeded()
            let height = ceil(host.fittingSize.height)
            try #require(height.isFinite && height >= 40 && height < 1500)
            window.setContentSize(CGSize(width: 430, height: height))
            host.frame = CGRect(x: 0, y: 0, width: 430, height: height); host.layoutSubtreeIfNeeded()
        }
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 860, pixelsHigh: Int(host.bounds.height * 2),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = host.bounds.size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return (box.frames, try #require(bitmap.cgImage))
    }

    private static func fields(_ rect: CGRect) -> [String: Double] {
        ["x": rect.minX, "y": rect.minY, "width": rect.width, "height": rect.height]
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }
}

private final class DashboardAlignmentFrames {
    var frames: [String: CGRect] = [:]
}
