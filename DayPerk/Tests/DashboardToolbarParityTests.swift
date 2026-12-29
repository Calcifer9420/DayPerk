import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct DashboardToolbarParityTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func actualAndPreviewPanelFootersShareEverySkinAndInteractionState() async throws {
        #expect(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true)
        let file = UserDataStore.directory.appendingPathComponent("settings.plist")
        if !FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.createDirectory(at: UserDataStore.directory, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: [String: String](), format: .binary, options: 0).write(to: file)
        }
        let before = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, completion in completion(true) })
        model.access.unlockAllData()
        model.workStatus.setEnabled(false)
        defer {
            model.tracking.shutdown()
            try? UserDataStore.shared.replace(with: before)
            AppearanceSettings.shared.reloadFromStorage()
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkToolbarParityStable-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var rows: [[String: Any]] = []
        for style in BrewVisualStyle.presets {
            await Task.detached {
                BrewStyleArtworkPreparation.prepare(style, windowPixelSize: 512, panelPixelSize: 1024)
            }.value
            model.appearance.selectStyle(style)
            for enabled in [false, true] {
                model.access.setSensitiveInformationHidden(enabled, privacy: model.privacy, triggerAutomation: false)
                model.privacy.isStatisticsShowcaseEnabled = enabled
                var session = BrewStylePreviewSession()
                session.statuses.enabled = model.workStatus.data.enabled
                session.masked = enabled; session.sharing = enabled
                session.working = model.tracking.state.isWorking; session.caffeine = model.tracking.state.caffeineEnabled
                session.canClockOut = model.canClockOut; session.hasReachedShiftEnd = model.hasReachedShiftEnd
                for (name, interaction) in [("normal", BrewButtonInteraction.normal), ("hover", .hovered), ("press", .pressed)] {
                    let real = DayPerkDashboardView(model: model, openSettings: { _ in })
                    let preview = BrewStylePreviewPanel(style: style, session: .constant(session))
                    let actualImage = try await capture(real, style: style, interaction: interaction)
                    let previewImage = try await capture(preview, style: style, interaction: interaction)
                    #expect(actualImage.footer.width == previewImage.footer.width)
                    #expect(actualImage.footer.height == previewImage.footer.height)
                    #expect(actualImage.full.width == previewImage.full.width)
                    #expect(actualImage.full.height == previewImage.full.height)
                    let prefix = style.rawValue + (enabled ? "-on-" : "-off-") + name
                    try png(actualImage.full).write(to: directory.appendingPathComponent(prefix + "-actual-panel.png"))
                    try png(previewImage.full).write(to: directory.appendingPathComponent(prefix + "-preview-panel.png"))
                    try png(actualImage.footer).write(to: directory.appendingPathComponent(prefix + "-actual-footer.png"))
                    try png(previewImage.footer).write(to: directory.appendingPathComponent(prefix + "-preview-footer.png"))
                    let difference = try difference(actualImage.footer, previewImage.footer)
                    let panelDifference = try self.difference(actualImage.full, previewImage.full)
                    try png(difference.image).write(to: directory.appendingPathComponent(prefix + "-difference.png"))
                    try png(panelDifference.image).write(to: directory.appendingPathComponent(prefix + "-panel-difference.png"))
                    rows.append(["style": style.rawValue, "on": enabled, "interaction": name,
                        "width": actualImage.footer.width, "height": actualImage.footer.height,
                        "meanRGBDifference": difference.mean,
                        "panelWidth": actualImage.full.width, "panelHeight": actualImage.full.height,
                        "fullPanelMeanRGBDifference": panelDifference.mean,
                        "actualStableFrames": actualImage.stableFrames, "previewStableFrames": previewImage.stableFrames,
                        "actualCaptureFrames": actualImage.sampledFrames, "previewCaptureFrames": previewImage.sampledFrames,
                        "actualSettlingMilliseconds": actualImage.milliseconds, "previewSettlingMilliseconds": previewImage.milliseconds,
                        "actualFrameHashes": actualImage.hashes, "previewFrameHashes": previewImage.hashes,
                        "actualSHA256": SHA256.hash(data: try png(actualImage.footer)).map { String(format: "%02x", $0) }.joined(),
                        "previewSHA256": SHA256.hash(data: try png(previewImage.footer)).map { String(format: "%02x", $0) }.joined()])
                }
            }
        }
        #expect(rows.count == 72)
        try JSONSerialization.data(withJSONObject: ["scope": "真实DayPerkDashboardView与BrewStylePreviewPanel按自然高度、相同1024像素绘画请求完整离屏截图再裁footer；出现任务完成后至少连续三帧原始RGBA及footer位置稳定，最多32次/3秒；hover/press为呈现态注入，非原生鼠标事件；状态记录插槽关闭，真实fixture金额/币种/时长与预览固定示例仍不同", "pairs": rows],
            options: [.prettyPrinted, .sortedKeys]).write(to: directory.appendingPathComponent("comparison.json"))
        print("工具栏完整浮窗截图及差分：" + directory.path)
    }

    private func capture<V: View>(_ view: V, style: BrewVisualStyle, interaction: BrewButtonInteraction) async throws -> (full: CGImage, footer: CGImage, stableFrames: Int, sampledFrames: Int, milliseconds: Double, hashes: [String]) {
        let box = ToolbarFrameBox()
        let content = view.environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).environment(\.brewButtonInteractionOverride, interaction)
            .environment(\.brewArtworkPixelSize, 1024)
            .transaction { $0.disablesAnimations = true }
            .fixedSize(horizontal: false, vertical: true).frame(width: 430)
            .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                GeometryReader { geometry in
                    Color.clear.preference(key: ToolbarFramePreference.self, value: anchors["footer"].map { geometry[$0] })
                }
            }
            .onPreferenceChange(ToolbarFramePreference.self) { box.rect = $0 }
            .onAppear { box.appeared = true }
            .task { await Task.yield(); box.appearanceTaskCompleted = true }
        let host = NSHostingView(rootView: content)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 430, height: 900),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.backgroundColor = .clear; window.isOpaque = false
        window.appearance = style.palette().appKitAppearance
        window.contentView = host; host.frame = CGRect(x: 0, y: 0, width: 430, height: 900)
        defer { window.contentView = nil; window.close() }
        let started = ProcessInfo.processInfo.systemUptime
        var stableFrames = 0
        var hashes: [String] = []
        var previousHash: String?
        var previousRect: CGRect?
        var final: (CGImage, CGImage)?
        for _ in 0 ..< 32 {
            await Task.yield()
            pumpMainRunLoop()
            host.layoutSubtreeIfNeeded()
            let height = ceil(host.fittingSize.height)
            try #require(height.isFinite && height > 100 && height < 1500)
            if host.frame.height != height {
                window.setContentSize(CGSize(width: 430, height: height))
                host.frame = CGRect(x: 0, y: 0, width: 430, height: height)
                host.layoutSubtreeIfNeeded()
            }
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let full = try #require(bitmap.cgImage)
            let data = Data(bytes: try #require(bitmap.bitmapData), count: bitmap.bytesPerRow * bitmap.pixelsHigh)
            let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            hashes.append(hash)
            if let rect = box.rect, box.appeared, box.appearanceTaskCompleted {
                let scale = CGFloat(full.width) / host.bounds.width
                let crop = CGRect(x: (rect.minX * scale).rounded(), y: (rect.minY * scale).rounded(),
                    width: (rect.width * scale).rounded(), height: (rect.height * scale).rounded())
                let footer = try #require(full.cropping(to: crop))
                stableFrames = hash == previousHash && rect == previousRect ? stableFrames + 1 : 1
                previousRect = rect
                final = (full, footer)
            } else { stableFrames = 0 }
            previousHash = hash
            if stableFrames >= 3 { break }
            if ProcessInfo.processInfo.systemUptime - started >= 3 { break }
        }
        #expect(box.appeared && box.appearanceTaskCompleted)
        #expect(stableFrames >= 3, "浮窗屏外截图未达到连续稳定帧：\(style.rawValue)，帧数\(hashes.count)")
        let images = try #require(final)
        #expect(!window.isVisible)
        return (images.0, images.1, stableFrames, hashes.count, (ProcessInfo.processInfo.systemUptime - started) * 1000, hashes)
    }

    private func pumpMainRunLoop() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.001))
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }

    private func difference(_ first: CGImage, _ second: CGImage) throws -> (image: CGImage, mean: Double) {
        let width = min(first.width, second.width), height = min(first.height, second.height)
        func context(_ image: CGImage) throws -> CGContext {
            let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height)); return context
        }
        let a = try context(first), b = try context(second)
        let bytes = try #require(a.data?.assumingMemoryBound(to: UInt8.self)), other = try #require(b.data?.assumingMemoryBound(to: UInt8.self))
        var sum = 0
        for i in stride(from: 0, to: width * height * 4, by: 4) {
            for channel in 0 ..< 3 {
                let delta = abs(Int(bytes[i + channel]) - Int(other[i + channel])); sum += delta; bytes[i + channel] = UInt8(delta)
            }
            bytes[i + 3] = 255
        }
        return (try #require(a.makeImage()), Double(sum) / Double(width * height * 3))
    }
}

private final class ToolbarFrameBox {
    var rect: CGRect?
    var appeared = false
    var appearanceTaskCompleted = false
}

private struct ToolbarFramePreference: PreferenceKey {
    static let defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) { value = nextValue() ?? value }
}
