import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewPanelMaterialTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func everyPresetRendersItsPreviewPanelOffscreenWithoutWritingSettings() throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let style = AppearanceSettings.shared.style
        let theme = AppearanceSettings.shared.theme
        let background = AppearanceSettings.shared.background
        BrewInkScene.prepareArtwork()
        BrewPorcelainPatternScene.prepareArtwork()
        BrewPersianPatternScene.prepareArtwork()
        let directory = try reviewDirectory()
        var rows: [[String: Any]] = []
        for preset in BrewVisualStyle.presets {
            let firstMaterialStarted = ProcessInfo.processInfo.systemUptime
            _ = try materialImage(style: preset, strength: 1)
            let firstMaterialMilliseconds = (ProcessInfo.processInfo.systemUptime - firstMaterialStarted) * 1000
            let repeatMaterialStarted = ProcessInfo.processInfo.systemUptime
            _ = try materialImage(style: preset, strength: 1)
            let repeatMaterialMilliseconds = (ProcessInfo.processInfo.systemUptime - repeatMaterialStarted) * 1000
            prepareArtwork(style: preset, panel: true)
            let view = BrewStylePreviewPanel(style: preset, session: .constant(BrewStylePreviewSession()))
                .environment(\.colorScheme, preset.palette().scheme)
                .transaction { $0.disablesAnimations = true }
            let image = try renderNativePreview(view)
            #expect(image.width == 860)
            #expect(image.height > 700 && image.height < 1800)
            let bytes = try png(image)
            try bytes.write(to: directory.appendingPathComponent(preset.rawValue + "-panel.png"))
            if preset == .western {
                var emptyPayday = BrewStylePreviewSession()
                emptyPayday.payday = nil
                let emptyView = BrewStylePreviewPanel(style: preset, session: .constant(emptyPayday))
                    .environment(\.colorScheme, preset.palette().scheme)
                    .transaction { $0.disablesAnimations = true }
                try png(renderNativePreview(emptyView)).write(to: directory.appendingPathComponent("diner-no-payday-panel.png"))
            }
            prepareArtwork(style: preset, panel: false)
            let appView = BrewStylePreviewView(style: preset, surface: .window)
                .environment(\.colorScheme, preset.palette().scheme)
                .transaction { $0.disablesAnimations = true }
            let appImage = try renderNativePreview(appView, proposedSize: NSSize(width: 900, height: 740))
            let appBytes = try png(appImage)
            try appBytes.write(to: directory.appendingPathComponent(preset.rawValue + "-app.png"))
            rows.append(["style": preset.rawValue, "width": image.width, "height": image.height,
                         "backend": "NSHostingView/cacheDisplay",
                         "appWidth": appImage.width, "appHeight": appImage.height,
                         "firstOffscreenMaterialMilliseconds": firstMaterialMilliseconds,
                         "repeatOffscreenMaterialMilliseconds": repeatMaterialMilliseconds,
                         "appSHA256": SHA256.hash(data: appBytes).map { String(format: "%02x", $0) }.joined(),
                         "sha256": SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()])
        }
        #expect(rows.count == 12)
        #expect(AppearanceSettings.shared.style == style)
        #expect(AppearanceSettings.shared.theme == theme)
        #expect(AppearanceSettings.shared.background == background)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("preview-panel-results.json"))
        print("十二套预览浮窗离屏截图：" + directory.path)
    }

    @Test func materialChangesSurfacePixelsOnTheSameFlatBaseAndZeroStrengthIsTransparent() throws {
        let directory = try reviewDirectory()
        let base = try materialImage(style: .custom, strength: 0)
        let baseline = try pixels(base)
        var signatures = Set<Data>()
        var rows: [[String: Any]] = []
        for style in BrewVisualStyle.allCases {
            let zero = try pixels(materialImage(style: style, strength: 0))
            #expect(zero == baseline, "强度为零仍改变底色：\(style.rawValue)")
            let image = try materialImage(style: style, strength: 1)
            let current = try pixels(image)
            var changed = 0
            var absoluteDifference = 0
            for index in stride(from: 0, to: current.count, by: 4) {
                let difference = (0 ..< 3).reduce(0) { $0 + abs(Int(current[index + $1]) - Int(baseline[index + $1])) }
                absoluteDifference += difference
                if difference >= 3 { changed += 1 }
            }
            let ratio = Double(changed) / Double(image.width * image.height)
            if [.custom, .cyberpunk].contains(style) { #expect(current == baseline) }
            else {
                #expect(ratio > (style == .gothic ? 0.0002 : 0.002), "单色底未见材质像素：\(style.rawValue)")
                #expect(signatures.insert(Data(SHA256.hash(data: current))).inserted, "材质像素完全相同：\(style.rawValue)")
            }
            try png(image).write(to: directory.appendingPathComponent(style.rawValue + "-neutral-material.png"))
            rows.append(["style": style.rawValue, "changedPixelRatio": ratio,
                         "meanRGBDifference": Double(absoluteDifference) / Double(image.width * image.height * 3)])
        }
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("neutral-material-differences.json"))
    }

    @Test func presetCardsRevealTheirBackgroundAndKeepTheSameReadableMaterial() throws {
        let directory = try reviewDirectory()
        var rows: [[String: Any]] = []
        for style in BrewVisualStyle.presets {
            let palette = style.palette()
            let card = BrewDashboardMaterial(style: style, palette: palette, placement: .card)
                .frame(width: 386, height: 175).environment(\.colorScheme, palette.scheme)
            let first = try render(card.background(.black), scale: 2)
            let second = try render(card.background(.white), scale: 2)
            let center = CGRect(x: 340, y: 128, width: 80, height: 80)
            let blackPixels = try pixels(#require(first.cropping(to: center)))
            let whitePixels = try pixels(#require(second.cropping(to: center)))
            let difference = zip(blackPixels, whitePixels).enumerated().reduce(0) { sum, entry in
                entry.offset % 4 == 3 ? sum : sum + abs(Int(entry.element.0) - Int(entry.element.1))
            }
            let meanDifference = Double(difference) / Double(80 * 80 * 3)
            #expect(meanDifference > 30, "卡片未透出背景：\(style.rawValue)")
            let canvas = try render(card.background(palette.canvas), scale: 2)
            let estimate = BrewDashboardMaterial(style: style, palette: palette, placement: .estimate)
                .frame(width: 386, height: 175).environment(\.colorScheme, palette.scheme)
            let estimateImage = try render(estimate.background(palette.canvas), scale: 2)
            let interior = try pixels(#require(canvas.cropping(to: center)))
            #expect(interior == (try pixels(#require(estimateImage.cropping(to: center)))), "三块区域的中心材质不一致：\(style.rawValue)")
            var minimumContrast = Double.greatestFiniteMagnitude
            for offset in stride(from: 0, to: interior.count, by: 4) {
                func linear(_ value: UInt8) -> Double {
                    let component = Double(value) / 255
                    return component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
                }
                let luminance = linear(interior[offset]) * 0.2126 + linear(interior[offset + 1]) * 0.7152 + linear(interior[offset + 2]) * 0.0722
                minimumContrast = min(minimumContrast, palette.isDark ? 1.05 / (luminance + 0.05) : (luminance + 0.05) / 0.05)
            }
            #expect(minimumContrast >= 4.5, "主题画布下主文字对比不足：\(style.rawValue)")
            try png(canvas).write(to: directory.appendingPathComponent(style.rawValue + "-surface-on-canvas.png"))
            rows.append(["style": style.rawValue, "backgroundMeanRGBDifference": meanDifference,
                         "minimumPrimaryTextContrastOnThemeCanvas": minimumContrast])
        }
        try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("transparent-surface-results.json"))
    }

    @Test func postImpressionistSurfacesStayPlainWhileTheirBackgroundTextureRemainsAvailable() throws {
        let style = BrewVisualStyle.postImpressionism, palette = style.palette()
        let surfaces = [AnyView(BrewSurface(appearance: .shared).environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)),
            AnyView(BrewDashboardMaterial(style: style, palette: palette, placement: .card))]
        for surface in surfaces {
            let image = try render(surface.frame(width: 320, height: 160).background(palette.canvas), scale: 2)
            let data = [UInt8](try pixels(image))
            for row in [80, 160, 240] {
                for component in 0 ..< 3 {
                    let samples = (32 ..< 608).map { data[(row * image.width + $0) * 4 + component] }
                    #expect(Int(try #require(samples.max())) - Int(try #require(samples.min())) <= 1)
                }
            }
        }
        #expect(try pixels(materialImage(style: style, strength: 1)) != pixels(materialImage(style: style, strength: 0)))
    }

    @Test func animeAndCubistCardsRevealArtworkAndRespectReducedTransparency() throws {
        for style in [BrewVisualStyle.anime, .cubism] {
            let palette = style.palette()
            func interior(_ background: Color, opaque: Bool) throws -> Data {
                let content = BrewDashboardMaterial(style: style, palette: palette, placement: .card, reduceTransparency: opaque)
                    .frame(width: 320, height: 160).background(background)
                return try pixels(#require(render(content, scale: 2).cropping(to: CGRect(x: 200, y: 100, width: 160, height: 80))))
            }
            let black = try interior(.black, opaque: false), white = try interior(.white, opaque: false)
            let differences = zip(black, white).enumerated().filter { $0.offset % 4 != 3 }.map { abs(Int($0.element.0) - Int($0.element.1)) }
            #expect(Double(differences.reduce(0, +)) / Double(differences.count) > 150)
            #expect(try interior(.black, opaque: true) == interior(.white, opaque: true))
        }
    }

    @Test func ukiyoePaperAddsVisibleWarmthWithoutReintroducingCyberWeave() throws {
        let image = try materialImage(style: .ukiyoe, strength: 1)
        let data = [UInt8](try pixels(image))
        let warmth = stride(from: 0, to: data.count, by: 4).reduce(0) { $0 + Int(data[$1]) - Int(data[$1 + 2]) }
        #expect(Double(warmth) / Double(image.width * image.height) > 3)
        #expect(try pixels(materialImage(style: .cyberpunk, strength: 1)) == pixels(materialImage(style: .custom, strength: 0)))
    }

    private func materialImage(style: BrewVisualStyle, strength: Double) throws -> CGImage {
        let content = Color(red: 0.5, green: 0.5, blue: 0.5)
            .overlay(BrewMaterialTexture(style: style, palette: BrewVisualStyle.ukiyoe.palette(), strength: strength))
            .frame(width: 320, height: 180)
            .environment(\.colorScheme, .light)
        return try render(content, scale: 2)
    }

    private func render<Content: View>(_ content: Content, scale: Double) throws -> CGImage {
        let renderer = ImageRenderer(content: content)
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        let encoded = try png(image)
        return try #require(NSBitmapImageRep(data: encoded)?.cgImage)
    }

    private func prepareArtwork(style: BrewVisualStyle, panel: Bool) {
        let name: String? = switch style {
        case .postImpressionism: panel ? "StarryNight" : "CountryRoadNight"
        case .ukiyoe: "GreatWave"
        case .cubism: panel ? "CubistHarlequin" : "CubistStillLife"
        case .anime: panel ? AnimeArtwork.panel.rawValue : AnimeArtwork.window.rawValue
        case .western: panel ? "WesternFrontierTown" : "WesternDesertTrail"
        case .gothic: "GothicLeadlightPanel"
        case .artDeco: panel ? "ArtDecoFans" : "ArtDecoPalmettes"
        case .porcelain: panel ? nil : "ChinesePorcelainRiver"
        default: nil
        }
        guard let name else { return }
        let tone: BrewArtworkTone = panel || [.gothic, .porcelain, .anime, .cubism, .western].contains(style) ? .original
            : style.palette().isDark ? .darkReading : .lightReading
        #expect(BrewCollectionPainting.painting(named: name, tone: tone, pixelSize: panel ? 1024 : 2048) != nil)
    }

    private func renderNativePreview<Content: View>(_ content: Content, proposedSize: NSSize = NSSize(width: 430, height: 800)) throws -> CGImage {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]
        host.safeAreaRegions = []
        host.frame = NSRect(origin: .zero, size: proposedSize)
        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -10000, y: -10000), size: proposedSize),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        try #require(size.width.isFinite && size.width > 0 && size.width <= 1200 && size.height.isFinite && size.height > 350 && size.height < 900)
        window.setContentSize(size)
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        #expect(!window.isVisible && !window.isKeyWindow)
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * 2)),
            pixelsHigh: Int(ceil(size.height * 2)), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try #require(bitmap.cgImage)
    }

    private func png(_ image: CGImage) throws -> Data {
        try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }

    private func pixels(_ image: CGImage) throws -> Data {
        var bytes = Data(count: image.width * image.height * 4)
        try bytes.withUnsafeMutableBytes { data in
            let context = try #require(CGContext(data: data.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return bytes
    }

    private func reviewDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPanelMaterialReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
