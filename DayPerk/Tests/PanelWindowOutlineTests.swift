import AppKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct PanelWindowOutlineTests {
    @Test func unchangedGeometryReusesItsMaskAndChangedGeometryUpdatesIt() throws {
        let frame = NSView(frame: CGRect(x: 0, y: 0, width: 450, height: 650))
        let content = NSView(frame: CGRect(x: 7, y: 9, width: 430, height: 620))
        frame.addSubview(content)
        #expect(PanelWindowOutline.apply(to: frame, content: content, style: .ink))
        let mask = try #require(frame.layer?.mask as? CAShapeLayer)
        let original = try #require(mask.path)
        #expect(!PanelWindowOutline.apply(to: frame, content: content, style: .ink))
        #expect(frame.layer?.mask === mask)
        content.frame.origin.x += 1
        #expect(PanelWindowOutline.apply(to: frame, content: content, style: .ink))
        #expect(frame.layer?.mask === mask)
        #expect(mask.path != original)
        #expect(!PanelWindowOutline.apply(to: frame, content: content, style: .ink))
        mask.contentsScale = 1
        #expect(PanelWindowOutline.apply(to: frame, content: content, style: .ink))
        #expect(mask.contentsScale == 2)
        #expect(frame.layer?.mask === mask)
    }

    @Test func allThemesMaskOnlyTheirHostingBoundsInBothCoordinateDirections() throws {
        for flipped in [false, true] {
            for style in BrewVisualStyle.allCases {
                let frame: NSView = flipped ? FlippedPanelEdgeView(frame: CGRect(x: 0, y: 0, width: 450, height: 650))
                    : NSView(frame: CGRect(x: 0, y: 0, width: 450, height: 650))
                let content = NSView(frame: CGRect(x: 7.5, y: 9.5, width: 430, height: 620))
                frame.addSubview(content)
                PanelWindowOutline.apply(to: frame, content: content, style: style)
                let mask = try #require(frame.layer?.mask as? CAShapeLayer)
                let path = try #require(mask.path)
                let rect = content.convert(content.bounds, to: frame)
                #expect(mask.frame == frame.bounds)
                #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingBoxOfPath))
                #expect(path.contains(CGPoint(x: rect.midX, y: rect.midY)))
                for fraction in [0.1, 0.25, 0.5, 0.75, 0.9] {
                    let y = rect.minY + rect.height * fraction
                    #expect(!path.contains(CGPoint(x: rect.minX - 0.5, y: y)))
                    #expect(!path.contains(CGPoint(x: rect.maxX + 0.5, y: y)))
                    if style == .ink {
                        #expect(path.contains(CGPoint(x: rect.minX + 0.5, y: y)))
                        #expect(path.contains(CGPoint(x: rect.maxX - 0.5, y: y)))
                    }
                }
            }
        }
    }

    @Test func actualPopoverUsesTheSameContentOutlineForEveryTheme() async throws {
        let anchorWindow = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 80, height: 40),
            styleMask: [.borderless], backing: .buffered, defer: false)
        anchorWindow.isReleasedWhenClosed = false
        let anchor = NSView(frame: CGRect(x: 0, y: 0, width: 80, height: 40))
        anchorWindow.contentView = anchor
        let palette = BrewVisualStyle.ink.palette()
        let host = NSHostingView(rootView: BrewBackground(appearance: .shared, panel: true)
            .overlay(BrewPanelTrim(appearance: .shared, panel: true))
            .clipShape(BrewPanelOutline(style: .ink))
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette))
        host.sizingOptions = []
        let controller = NSViewController()
        controller.view = host
        let popover = NSPopover()
        popover.animates = false; popover.behavior = .applicationDefined
        popover.contentViewController = controller
        popover.contentSize = CGSize(width: 430, height: 620)
        defer { popover.close(); anchorWindow.close() }
        anchorWindow.orderBack(nil)
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        let window = try #require(host.window)
        window.setFrameOrigin(CGPoint(x: -10000, y: -10000))
        window.isOpaque = false; window.backgroundColor = .clear
        let frame = try #require(window.contentView?.superview)
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let contentRect = host.convert(host.bounds, to: frame)
        #expect(contentRect.width == 430)
        #expect(contentRect.height == 620)
        let originalFrame = host.frame
        let before = try render(frame)
        for style in BrewVisualStyle.allCases {
            PanelWindowOutline.apply(to: frame, content: host, style: style)
            let mask = try #require(frame.layer?.mask as? CAShapeLayer)
            let path = try #require(mask.path)
            #expect(contentRect.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingBoxOfPath))
            #expect(path.contains(CGPoint(x: contentRect.midX, y: contentRect.midY)))
            #expect(mask.frame == frame.bounds)
            #expect(host.frame == originalFrame)
            #expect(host.hitTest(CGPoint(x: host.bounds.midX, y: host.bounds.midY)) != nil)
        }
        PanelWindowOutline.apply(to: frame, content: host, style: .ink)
        let image = try render(frame)
        let bitmap = NSBitmapImageRep(cgImage: image)
        let visible = stride(from: Int(contentRect.minY * 2 + 40), to: Int(contentRect.maxY * 2 - 40), by: 12)
        for edge in [contentRect.minX + 0.75, contentRect.maxX - 0.75] {
            let paper = try visible.map { try #require(bitmap.colorAt(x: Int(edge * 2), y: $0)?.usingColorSpace(.sRGB)) }
            #expect(paper.allSatisfy { $0.alphaComponent > 0.99 && $0.greenComponent > 0.8 })
        }
        for outside in [contentRect.minX - 1, contentRect.maxX + 1] {
            let chrome = try visible.map { try #require(bitmap.colorAt(x: Int(outside * 2), y: $0)) }
            #expect(chrome.allSatisfy { $0.alphaComponent < 0.01 })
        }
        let output = try reviewDirectory()
        try save(before, to: output.appendingPathComponent("ink-actual-popover-native-chrome.png"))
        try save(image, to: output.appendingPathComponent("ink-actual-popover-edges.png"))
    }

    @Test func preferencesHostingCoversAllFourEdgesForEveryTheme() async throws {
        let output = try reviewDirectory()
        for style in BrewVisualStyle.allCases {
            let palette = style.palette()
            let host = NSHostingView(rootView: BrewBackground(appearance: .shared)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(BrewPanelTrim(appearance: .shared))
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette))
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 980, height: 820),
                styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.backgroundColor = .magenta
            defer { window.close() }
            PreferencesWindowLayout.install(host, in: window, appearance: palette.appKitAppearance)
            host.wantsLayer = true
            host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            #expect(host.frame == window.contentView?.bounds)
            let bitmap = NSBitmapImageRep(cgImage: try render(host))
            var opaque = true
            for offset in stride(from: 20, to: min(bitmap.pixelsWide, bitmap.pixelsHigh) - 20, by: 20) {
                for point in [(1, offset), (bitmap.pixelsWide - 2, offset), (offset, 1), (offset, bitmap.pixelsHigh - 2)] {
                    let pixel = try #require(bitmap.colorAt(x: point.0, y: point.1))
                    opaque = opaque && pixel.alphaComponent > 0.99
                }
            }
            #expect(opaque, "\(style.rawValue) background must reach all four hosting edges")
            if style == .ink {
                try #require(bitmap.representation(using: .png, properties: [:]))
                    .write(to: output.appendingPathComponent("ink-native-preferences-edges.png"))
            }
        }
    }

    private func render(_ view: NSView) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: Int(view.bounds.width * 2), height: Int(view.bounds.height * 2),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: 2, y: 2)
        try #require(view.layer).render(in: context)
        return try #require(context.makeImage())
    }

    private func reviewDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPanelEdgeReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func save(_ image: CGImage, to url: URL) throws {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])).write(to: url)
    }
}

private final class FlippedPanelEdgeView: NSView {
    override var isFlipped: Bool { true }
}
