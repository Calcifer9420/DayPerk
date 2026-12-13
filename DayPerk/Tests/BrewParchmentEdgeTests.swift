import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@Suite(.serialized)
struct BrewParchmentEdgeTests {
    @Test func paperContourStaysInsideItsBoundsAndPreservesTheReadingArea() {
        for size in [CGSize(width: 100, height: 80), CGSize(width: 430, height: 620), CGSize(width: 980, height: 820), CGSize(width: 900, height: 740)] {
            let rect = CGRect(origin: CGPoint(x: 11, y: 19), size: size)
            let path = BrewParchmentOutline().path(in: rect)
            #expect(rect.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
            #expect(path.contains(CGPoint(x: rect.midX, y: rect.midY)))
            for fraction in [0.1, 0.3, 0.5, 0.7, 0.9] {
                let x = rect.minX + rect.width * fraction, y = rect.minY + rect.height * fraction
                #expect(path.contains(CGPoint(x: x, y: rect.minY + 12)))
                #expect(path.contains(CGPoint(x: x, y: rect.maxY - 12)))
                #expect(path.contains(CGPoint(x: rect.minX + 12, y: y)))
                #expect(path.contains(CGPoint(x: rect.maxX - 12, y: y)))
            }
            let fold = BrewParchmentFold(rect: rect)
            #expect(!path.contains(fold.point(4, 3)))
            #expect(path.contains(fold.point(20, 20)))
            #expect(fold.backside.contains(fold.point(12, 14)))
            #expect(!fold.backside.contains(fold.point(20, 20)))
            #expect(BrewPanelOutline(style: .ukiyoe).path(in: rect) == path)
        }
        #expect(BrewParchmentOutline().path(in: .zero).isEmpty)
        #expect(BrewParchmentOutline().path(in: CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 200)).isEmpty)
    }

    @MainActor @Test func edgeMaterialLeavesTheCenterTransparentWithoutChangingLayout() async throws {
        let size = CGSize(width: 430, height: 620)
        let image = try await render(BrewParchmentEdge(), size: size)
        let center = try #require(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2))
        #expect(center.alphaComponent < 0.01)
        let unagedTop = try #require(image.colorAt(x: image.pixelsWide * 9 / 10, y: 8))
        #expect(unagedTop.alphaComponent < 0.01)
        let tear = BrewParchmentOutline().path(in: CGRect(origin: .zero, size: size))
        #expect(!tear.contains(CGPoint(x: size.width - 8, y: size.height - 8)))
        #expect(tear.contains(CGPoint(x: size.width - 25, y: size.height - 25)))
        #expect(!tear.contains(CGPoint(x: size.width - 3, y: size.height - 36)))
        #expect(tear.contains(CGPoint(x: size.width - 1, y: size.height - 55)))
        #expect(!tear.contains(CGPoint(x: size.width - 55, y: size.height - 3)))
        #expect(tear.contains(CGPoint(x: size.width - 38, y: size.height - 1)))
        let wornEdge = try #require(image.colorAt(x: image.pixelsWide - 8, y: image.pixelsHigh - 130))
        #expect(wornEdge.alphaComponent > 0.02)
        let localizedTopAge = try #require(image.colorAt(x: 360, y: 6))
        #expect(localizedTopAge.alphaComponent > 0.02)
        for point in [CGPoint(x: 3, y: size.height * 0.47 + 54),
                      CGPoint(x: size.width - 3, y: size.height * 0.30 + 59),
                      CGPoint(x: size.width * 0.18 + 66, y: size.height - 3)] {
            let aged = try #require(image.colorAt(x: Int(point.x * 2), y: Int(point.y * 2)))
            #expect(aged.alphaComponent > 0.06)
        }
        let clearLeftGap = try #require(image.colorAt(x: 6, y: 400))
        #expect(clearLeftGap.alphaComponent < 0.01)
    }

    @MainActor @Test func smallCornerAndShortWrinklesLeaveTheWholeReadingAreaClear() async throws {
        let size = CGSize(width: 430, height: 620)
        let image = try await render(BrewParchmentEdge(), size: size)
        var visible = 0, clear = 0, maximum: CGFloat = 0
        for y in 84 ..< image.pixelsHigh - 84 {
            for x in 84 ..< image.pixelsWide - 84 {
                let alpha = try #require(image.colorAt(x: x, y: y)).alphaComponent
                maximum = max(maximum, alpha)
                if alpha > 0.015 { visible += 1 } else { clear += 1 }
            }
        }
        #expect(visible == 0 && clear > 100000)
        #expect(maximum < 0.01)
        var stronglyShaded = 0, globalMaximum: CGFloat = 0
        for y in 0 ..< image.pixelsHigh {
            for x in 0 ..< image.pixelsWide {
                let alpha = try #require(image.colorAt(x: x, y: y)).alphaComponent
                globalMaximum = max(globalMaximum, alpha)
                if alpha > 0.60 { stronglyShaded += 1 }
            }
        }
        #expect(globalMaximum > 0.85 && globalMaximum <= 1)
        #expect(stronglyShaded > 900)
        #expect(Double(stronglyShaded) / Double(image.pixelsWide * image.pixelsHigh) < 0.003)
        let cornerFace = try #require(image.colorAt(x: 24, y: image.pixelsHigh - 20))
        #expect(cornerFace.alphaComponent > 0.85)
        for point in [CGPoint(x: 20, y: 20), CGPoint(x: 24, y: 24), CGPoint(x: 28, y: 20)] {
            let footerControls = try #require(image.colorAt(x: Int(point.x * 2), y: image.pixelsHigh - Int(point.y * 2)))
            #expect(footerControls.alphaComponent < 0.01)
        }
        let center = try #require(image.colorAt(x: image.pixelsWide / 2, y: image.pixelsHigh / 2))
        #expect(center.alphaComponent < 0.01)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkParchmentEdgeReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try save(image, to: directory.appendingPathComponent("ukiyoe-corner-transparent.png"))
        let material = BrewParchmentEdge().background(Color(red: 0.94, green: 0.90, blue: 0.80))
            .clipShape(BrewParchmentOutline())
        let paper = try await render(material, size: size)
        try save(paper, to: directory.appendingPathComponent("ukiyoe-corner-material.png"))
        let normalScale = try await render(material, size: size, pixelScale: 1)
        try save(normalScale, to: directory.appendingPathComponent("ukiyoe-corner-material-1x.png"))
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func nativeParchmentReviewKeepsOriginalPreviewSizeAndSharesRealPaperMaterial() async throws {
        await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(.ukiyoe) }.value
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkParchmentEdgeReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for surface in BrewStylePreviewSurface.allCases {
            let image = try await render(BrewStylePreviewView(style: .ukiyoe, surface: surface)
                .transaction { $0.disablesAnimations = true }, size: CGSize(width: 900, height: 740))
            try save(image, to: directory.appendingPathComponent("ukiyoe-preview-" + surface.rawValue + ".png"))
            let overview = try await render(BrewStylePreviewView(style: .ukiyoe, surface: surface)
                .transaction { $0.disablesAnimations = true }, size: CGSize(width: 900, height: 740), pixelScale: 1)
            try save(overview, to: directory.appendingPathComponent("ukiyoe-preview-" + surface.rawValue + "-overview.png"))
        }
        let palette = BrewVisualStyle.ukiyoe.palette()
        let appPaper = BrewBackground(appearance: .shared, artwork: .countryRoadNight)
            .overlay(BrewPanelTrim(appearance: .shared)).clipShape(BrewParchmentOutline())
            .environment(\.brewVisualStyleOverride, .ukiyoe).environment(\.brewPaletteOverride, palette)
        let appImage = try await render(appPaper, size: CGSize(width: 980, height: 820))
        try save(appImage, to: directory.appendingPathComponent("ukiyoe-app-paper.png"))
        let panel = BrewStylePreviewPanel(style: .ukiyoe, session: .constant(BrewStylePreviewSession()))
            .environment(\.colorScheme, palette.scheme).transaction { $0.disablesAnimations = true }
        let panelImage = try await render(panel, size: CGSize(width: 430, height: 620), allowsIntrinsicHeight: true)
        #expect(panelImage.pixelsWide == 860)
        #expect(panelImage.pixelsHigh > 700 && panelImage.pixelsHigh < 1800)
        try save(panelImage, to: directory.appendingPathComponent("ukiyoe-panel-native.png"))
        let cgImage = try #require(appImage.cgImage)
        let crop = try #require(cgImage.cropping(to: CGRect(x: 0, y: 0,
            width: min(600, cgImage.width), height: min(250, cgImage.height))))
        try save(NSBitmapImageRep(cgImage: crop), to: directory.appendingPathComponent("ukiyoe-edge-closeup.png"))
        print("浮世绘羊皮纸原生纸边截图：" + directory.path)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func actualAppAndPanelKeepTheNaturalErosionVisibleWithoutChangingPreferences() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let model = DayPerkModel(authenticate: { _, done in done(true) })
        model.access.unlockAllData(); model.access.unlockSettings()
        defer {
            model.tracking.discardForRestore(); model.shortcuts.stop()
            try? UserDataStore.shared.replace(with: before)
            AppearanceSettings.shared.reloadFromStorage()
        }
        await Task.detached(priority: .userInitiated) { BrewStyleArtworkPreparation.prepare(.ukiyoe) }.value
        model.appearance.selectStyle(.ukiyoe)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkParchmentEdgeReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let app = DayPerkPreferencesView(model: model, initialPage: .salary)
            .frame(width: 980, height: 820).environment(\.colorScheme, .light)
            .transaction { $0.disablesAnimations = true }
        let appImage = try await render(app, size: CGSize(width: 980, height: 820))
        try save(appImage, to: directory.appendingPathComponent("ukiyoe-actual-app.png"))
        let overview = try await render(app, size: CGSize(width: 980, height: 820), pixelScale: 1)
        try save(overview, to: directory.appendingPathComponent("ukiyoe-actual-app-overview.png"))
        let panel = DayPerkDashboardView(model: model, openSettings: { _ in })
            .fixedSize(horizontal: false, vertical: true).frame(width: 430)
            .environment(\.colorScheme, .light).transaction { $0.disablesAnimations = true }
        let panelImage = try await render(panel, size: CGSize(width: 430, height: 700), allowsIntrinsicHeight: true)
        try save(panelImage, to: directory.appendingPathComponent("ukiyoe-actual-panel.png"))
        let panelOverview = try await render(panel, size: CGSize(width: 430, height: 700), allowsIntrinsicHeight: true, pixelScale: 1)
        try save(panelOverview, to: directory.appendingPathComponent("ukiyoe-actual-panel-overview.png"))
        for (name, bitmap) in [("app", appImage), ("panel", panelImage)] {
            let vacatedCorner = try #require(bitmap.colorAt(x: 8, y: bitmap.pixelsHigh - 6))
            #expect(vacatedCorner.alphaComponent < 0.01, Comment(rawValue: name))
            let connectedBackside = try #require(bitmap.colorAt(x: 24, y: bitmap.pixelsHigh - 28))
            #expect(connectedBackside.alphaComponent > 0.98, Comment(rawValue: name))
            let image = try #require(bitmap.cgImage)
            let corner = try #require(image.cropping(to: CGRect(x: image.width - 300, y: image.height - 240,
                width: 300, height: 240)))
            try save(NSBitmapImageRep(cgImage: corner), to: directory.appendingPathComponent("ukiyoe-" + name + "-erosion-closeup.png"))
            let fold = try #require(image.cropping(to: CGRect(x: Double(image.width) * 0.65,
                y: Double(image.height) * 0.025, width: Double(image.width) * 0.19, height: Double(image.height) * 0.27)))
            try save(NSBitmapImageRep(cgImage: fold), to: directory.appendingPathComponent("ukiyoe-" + name + "-title-clear.png"))
            let paperCorner = try #require(image.cropping(to: CGRect(x: 0, y: image.height - 180, width: 180, height: 180)))
            try save(NSBitmapImageRep(cgImage: paperCorner), to: directory.appendingPathComponent("ukiyoe-" + name + "-corner-closeup.png"))
        }
        model.tracking.discardForRestore(); model.shortcuts.stop()
        try UserDataStore.shared.replace(with: before)
        AppearanceSettings.shared.reloadFromStorage()
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("浮世绘真实App与浮窗自然磨蚀截图：" + directory.path)
    }

    @MainActor private func render<Content: View>(_ view: Content, size: CGSize, allowsIntrinsicHeight: Bool = false, pixelScale: CGFloat = 2) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear; window.isOpaque = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(350))
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        #expect(host.frame.width == size.width && host.bounds.width == size.width)
        if !allowsIntrinsicHeight { #expect(host.frame.height == size.height && host.bounds.height == size.height) }
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * pixelScale),
            pixelsHigh: Int(host.bounds.height * pixelScale), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        image.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }

    private func save(_ image: NSBitmapImageRep, to url: URL) throws {
        try #require(image.representation(using: .png, properties: [:])).write(to: url)
    }
}
