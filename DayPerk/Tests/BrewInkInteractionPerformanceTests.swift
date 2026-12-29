import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewInkInteractionPerformanceTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.ink-response"))
    func measuresModelUpdateThroughOffscreenPreferencesAndPanelDraw() async throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let appearance = AppearanceSettings.shared
        defer { try? UserDataStore.shared.replace(with: saved); appearance.reloadFromStorage() }
        appearance.selectStyle(.ink)
        BrewStyleArtworkPreparation.prepare(.ink, windowPixelSize: 2048, panelPixelSize: 1024)
        let model = DayPerkModel(authenticate: { _, done in done(false) })
        model.tracking.plan.ratePerSecond = 1
        defer { model.tracking.shutdown() }
        var samples: [[String: Any]] = []
        try await measure("preferences", content: DayPerkPreferencesView(model: model, initialPage: .work),
                          size: CGSize(width: 980, height: 820), mutate: { model.tracking.setWorking($0) }, samples: &samples)
        try await measure("panel", content: DayPerkDashboardView(model: model, openSettings: { _ in }),
                          size: CGSize(width: 430, height: model.preferredPanelHeight), mutate: { model.tracking.setWorking($0) }, samples: &samples)
        let preview = InkPreviewProbe()
        try await measure("previewAppPage", content: InkPreviewSurface(probe: preview, panel: false),
                          size: CGSize(width: 720, height: 650), mutate: { preview.session.setWorking($0) }, samples: &samples)
        try await measure("previewPanel", content: InkPreviewSurface(probe: preview, panel: true),
                          size: CGSize(width: 430, height: 570), mutate: { preview.session.setWorking($0) }, samples: &samples)
        for index in 0..<4 {
            let start = CACurrentMediaTime()
            let renderer = ImageRenderer(content: BrewMaterialTexture(style: .ink, palette: BrewVisualStyle.ink.palette(), strength: 0.75).frame(width: 980, height: 820))
            renderer.scale = 1
            _ = try #require(renderer.cgImage)
            samples.append(["surface": "inkMaterialOnly", "index": index, "totalMS": (CACurrentMediaTime()-start)*1000])
        }
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("ink-response.json")
        let report: [String: Any] = ["scope": "隔离宿主的同步模型变更至下一轮主循环离屏布局和绘制完成；不等于鼠标至屏幕首帧", "samples": samples]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: path)
        print("墨池响应隔离测量：" + path.path)
        for item in samples { print(item) }
    }

    private func measure<V: View>(_ label: String, content: V, size: CGSize, mutate: (Bool) -> Void,
                                  samples: inout [[String: Any]]) async throws {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(1300))
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        for index in 0..<4 {
            let start = CACurrentMediaTime()
            mutate(index % 2 == 0)
            let mutated = CACurrentMediaTime()
            await Task.yield()
            try await Task.sleep(for: .milliseconds(1))
            let queued = CACurrentMediaTime()
            host.layoutSubtreeIfNeeded()
            let laidOut = CACurrentMediaTime()
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let drawn = CACurrentMediaTime()
            samples.append(["surface": label, "index": index, "modelMS": (mutated-start)*1000,
                            "queueMS": (queued-mutated)*1000, "layoutMS": (laidOut-queued)*1000,
                            "drawMS": (drawn-laidOut)*1000, "totalMS": (drawn-start)*1000])
        }
        #expect(!window.isVisible && !window.isKeyWindow)
    }
}

@MainActor private final class InkPreviewProbe: ObservableObject {
    @Published var session = BrewStylePreviewSession()
}

private struct InkPreviewSurface: View {
    @ObservedObject var probe: InkPreviewProbe
    let panel: Bool
    var body: some View {
        Group {
            if panel { BrewStylePreviewPanel(style: .ink, session: $probe.session) }
            else {
                BrewStylePreviewPage(style: .ink, page: .work, session: $probe.session).padding(24)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(BrewBackground(appearance: .shared, artwork: .countryRoadNight))
            }
        }.environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .environment(\.colorScheme, .light).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
            .fontDesign(BrewVisualStyle.ink.skin.fontDesign)
    }
}
