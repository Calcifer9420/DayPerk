import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewClickFeedbackTests {
    @Test func inkCheckmarkGrowsAlongTheBrushStrokeInsteadOfFadingInAsAWhole() throws {
        let frames = try [0.0, 0.22, 0.55, 1].map { phase in
            try render(BrewCheckboxArtwork(style: .ink, palette: BrewVisualStyle.ink.palette(), progress: phase)
                .padding(8).frame(width: 36, height: 36))
        }
        #expect(try png(frames[0]) != png(frames[1]))
        #expect(try png(frames[1]) != png(frames[2]))
        #expect(try png(frames[2]) != png(frames[3]))
        let end = CGPoint(x: 29, y: 9)
        let early = try #require(frames[1].colorAt(x: Int(end.x * 2), y: Int(end.y * 2)))
        let complete = try #require(frames[3].colorAt(x: Int(end.x * 2), y: Int(end.y * 2)))
        #expect(complete.alphaComponent >= early.alphaComponent)
    }

    @Test func clickFeedbackChangesWithTheOriginAndFinishesWithoutLeavingMarks() throws {
        for style in [BrewVisualStyle.porcelain, .cyberpunk, .ink] {
            func visual(_ point: CGPoint, _ phase: Double) -> some View {
                BrewButtonClickFeedback(style: style, palette: style.palette(), origin: point, progress: phase)
                    .frame(width: 160, height: 34)
            }
            let left = try render(visual(CGPoint(x: 24, y: 13), 0.35))
            let right = try render(visual(CGPoint(x: 128, y: 23), 0.35))
            #expect(try png(left) != png(right))
            let finished = try render(visual(CGPoint(x: 24, y: 13), 1))
            for y in 0 ..< finished.pixelsHigh {
                for x in 0 ..< finished.pixelsWide {
                    #expect(try #require(finished.colorAt(x: x, y: y)).alphaComponent == 0)
                }
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeReviewExportsRealButtonPressAndBrushFramesWithoutChangingPreferences() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkClickFeedbackReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let gallery = VStack(alignment: .leading, spacing: 16) {
            ForEach([BrewVisualStyle.ink, .porcelain, .cyberpunk]) { style in
                VStack(alignment: .leading, spacing: 8) {
                    Text(style.title).font(.headline)
                    HStack(spacing: 14) {
                        ForEach(0 ..< 4) { step in
                            Text("保存配置").font(.system(size: 13, weight: .medium)).frame(width: 120, height: 32)
                                .background(BrewContour(style: style).fill(style.palette().fieldColor))
                                .background(style.palette().canvas)
                                .overlay(BrewButtonClickFeedback(style: style, palette: style.palette(),
                                    origin: CGPoint(x: 36, y: 15), progress: [0.08, 0.28, 0.56, 0.84][step]))
                                .clipShape(BrewContour(style: style))
                        }
                    }
                }.padding(12).foregroundStyle(style.palette().color).background(style.palette().canvas)
            }
            HStack(spacing: 32) {
                Text("毛笔画勾").font(.headline)
                ForEach(0 ..< 5) { step in
                    BrewCheckboxArtwork(style: .ink, palette: BrewVisualStyle.ink.palette(), progress: Double(step) / 4)
                }
            }.padding(16).foregroundStyle(BrewVisualStyle.ink.palette().color).background(BrewVisualStyle.ink.palette().canvas)
        }.padding(16).background(Color.gray.opacity(0.1))
        try png(render(gallery)).write(to: directory.appendingPathComponent("click-and-brush-frames.png"))
        for style in [BrewVisualStyle.ink, .porcelain, .cyberpunk] {
            let model = ButtonReviewModel()
            let host = NSHostingView(rootView: ButtonReviewHarness(model: model, style: style))
            host.sizingOptions = []
            host.frame = CGRect(x: 0, y: 0, width: 220, height: 100)
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 220, height: 100),
                styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.orderFront(nil)
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            let center = host.convert(CGPoint(x: 110, y: 50), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: center, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                NSApp.postEvent(event, atStart: false)
                try await Task.sleep(for: .milliseconds(45))
            }
            #expect(model.count == 1, Comment(rawValue: style.rawValue))
            let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            try png(image).write(to: directory.appendingPathComponent(style.rawValue + "-actual-press.png"))
            try await Task.sleep(for: .milliseconds(650))
            #expect(model.count == 1)
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("主题点击和毛笔对钩原生证据：" + directory.path)
    }

    private func render<Content: View>(_ content: Content) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func png(_ image: NSBitmapImageRep) throws -> Data {
        try #require(image.representation(using: .png, properties: [:]))
    }
}

@MainActor private final class ButtonReviewModel: ObservableObject {
    @Published var count = 0
}

private struct ButtonReviewHarness: View {
    @ObservedObject var model: ButtonReviewModel
    let style: BrewVisualStyle
    var body: some View {
        Button("保存配置") { model.count += 1 }
            .buttonStyle(BrewButtonStyle())
            .frame(width: 220, height: 100).background(style.palette().canvas)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
    }
}
