import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct BrewStylePreviewSizingTests {
    @MainActor private var expectedSize: CGSize {
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width: 1280, height: 980)
        return CGSize(width: min(900, max(1, screen.width - 80)), height: min(740, max(1, screen.height - 100)))
    }

    @MainActor @Test func intrinsicPreviewSizeStaysFixedForBothSurfacesDespiteNarrowOrTallProposals() {
        for style in BrewVisualStyle.allCases {
            for surface in BrewStylePreviewSurface.allCases {
                let host = NSHostingView(rootView: BrewStylePreviewView(style: style, surface: surface))
                #expect(host.fittingSize == expectedSize, Comment(rawValue: style.rawValue + "/" + surface.rawValue))
                host.frame = CGRect(x: 0, y: 0, width: 640, height: 1200)
                host.layoutSubtreeIfNeeded()
                #expect(host.fittingSize == expectedSize)
            }
        }
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeSheetsRetainTheOriginalFrameAndDoNotResizeTheParent() async throws {
        var evidence: [[String: Any]] = []
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPreviewFixedFrameReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for surface in BrewStylePreviewSurface.allCases {
            let model = PreviewSizingPresentation()
            let host = NSHostingView(rootView: PreviewSizingHarness(model: model, surface: surface))
            let parent = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 1100, height: 850),
                styleMask: .titled, backing: .buffered, defer: false)
            parent.isReleasedWhenClosed = false
            parent.contentView = host
            let parentFrame = parent.frame
            parent.orderFront(nil)
            defer { model.presented = false; parent.orderOut(nil); parent.close() }
            host.layoutSubtreeIfNeeded()
            let deadline = Date().addingTimeInterval(2)
            while parent.attachedSheet == nil, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
            let sheet = try #require(parent.attachedSheet)
            try await Task.sleep(for: .milliseconds(160))
            #expect(sheet.frame.size == expectedSize)
            #expect(parent.frame.size == parentFrame.size)
            let content = try #require(sheet.contentView)
            content.layoutSubtreeIfNeeded()
            let image = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
            content.cacheDisplay(in: content.bounds, to: image)
            try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(surface.rawValue + ".png"))
            evidence.append(["surface": surface.rawValue, "sheetWidth": sheet.frame.width, "sheetHeight": sheet.frame.height,
                "contentWidth": content.bounds.width, "contentHeight": content.bounds.height,
                "parentWidthBefore": parentFrame.width, "parentHeightBefore": parentFrame.height,
                "parentWidthAfter": parent.frame.width, "parentHeightAfter": parent.frame.height])
            model.presented = false
            try await Task.sleep(for: .milliseconds(100))
        }
        let data = try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: directory.appendingPathComponent("frame-evidence.json"))
        print("原生预览固定尺寸证据：" + directory.path)
    }
}

@MainActor private final class PreviewSizingPresentation: ObservableObject {
    @Published var presented = true
}

private struct PreviewSizingHarness: View {
    @ObservedObject var model: PreviewSizingPresentation
    let surface: BrewStylePreviewSurface
    var body: some View {
        Color.clear.frame(width: 1100, height: 850)
            .sheet(isPresented: $model.presented) { BrewStylePreviewView(style: .porcelain, surface: surface) }
    }
}
