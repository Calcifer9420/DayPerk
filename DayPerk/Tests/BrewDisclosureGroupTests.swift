import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewDisclosureGroupTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func collapsingClipsOpaqueContentWithoutClearingOrFadingTheText() async throws {
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkDisclosureReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var firstRow: Data?
        for fraction: CGFloat in [1, 0.7, 0.35, 0] {
            let bitmap = try await capture(fraction: fraction)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: directory.appendingPathComponent("collapse-\(Int(fraction * 100)).png"))
            let row = pixels(bitmap, y: 0 ..< 25)
            if fraction > 0 {
                if let firstRow { #expect(row == firstRow) }
                else { firstRow = row }
                #expect(darkPixels(bitmap, y: 0 ..< 25) > 100)
            } else {
                #expect(darkPixels(bitmap, y: 0 ..< 260) == 0)
            }
        }
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier != ProcessInfo.processInfo.processIdentifier)
        print("折叠保留文字后台截图：" + directory.path)
    }

    private func capture(fraction: CGFloat) async throws -> NSBitmapImageRep {
        let content = BrewDisclosureContent(fraction: fraction) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0 ..< 8) { index in
                    HStack {
                        Text("政策与适用规则 \(index)")
                        Spacer()
                        Text("8% / 16%")
                    }.frame(height: 30)
                }
            }.font(.system(size: 16)).foregroundStyle(.black)
        }.frame(width: 440, height: 260, alignment: .topLeading).background(Color.white)
        let host = NSHostingView(rootView: content.transaction { $0.disablesAnimations = true })
        host.safeAreaRegions = []
        let size = NSSize(width: 440, height: 260)
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -10000, y: -10000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        defer { window.contentView = nil; window.close() }
        for _ in 0 ..< 10 {
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return bitmap
    }

    private func pixels(_ bitmap: NSBitmapImageRep, y: Range<Int>) -> Data {
        var result = Data()
        for row in y {
            for x in 0 ..< bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: row)?.usingColorSpace(.deviceRGB) else { continue }
                result.append(UInt8((color.redComponent * 255).rounded()))
            }
        }
        return result
    }

    private func darkPixels(_ bitmap: NSBitmapImageRep, y: Range<Int>) -> Int {
        pixels(bitmap, y: y).filter { $0 < 128 }.count
    }
}
