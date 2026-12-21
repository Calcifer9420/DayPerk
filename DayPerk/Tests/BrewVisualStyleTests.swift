import AppKit
import CryptoKit
import ImageIO
import Testing
@testable import DayPerk

struct BrewVisualStyleTests {
    @MainActor @Test func readingTonesKeepArtworkGradationsAndLeaveOriginalPixelsUnchanged() throws {
        let bytes = Data([0, 0, 0, 255, 128, 128, 128, 255, 255, 255, 255, 255])
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let image = try #require(CGImage(width: 3, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: 12, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent))
        let before = try #require(image.dataProvider?.data)
        let light = NSBitmapImageRep(cgImage: BrewArtworkTone.lightReading.apply(to: image))
        let help = NSBitmapImageRep(cgImage: BrewArtworkTone.lightHelpReading.apply(to: image))
        let dark = NSBitmapImageRep(cgImage: BrewArtworkTone.darkReading.apply(to: image))
        let darkHelp = NSBitmapImageRep(cgImage: BrewArtworkTone.darkHelpReading.apply(to: image))
        func red(_ rep: NSBitmapImageRep, _ x: Int) throws -> CGFloat {
            try #require(rep.colorAt(x: x, y: 0)?.usingColorSpace(.sRGB)).redComponent
        }
        #expect(light.pixelsWide == 3 && dark.pixelsHigh == 1)
        #expect(try red(light, 0) > 0.35 && red(light, 0) < red(light, 1))
        #expect(try red(light, 1) < red(light, 2))
        #expect(try red(help, 0) < red(light, 0) - 0.12, "气泡暗部保留原画，不能被洗成大片浅色")
        #expect(try red(help, 2) - red(help, 0) > (red(light, 2) - red(light, 0)) * 1.3,
            "气泡保留比大表单更完整的明暗层次")
        #expect(try red(dark, 0) < red(dark, 1) && red(dark, 1) < red(dark, 2))
        #expect(try red(dark, 2) < 0.68)
        #expect(try red(darkHelp, 0) < red(darkHelp, 1) && red(darkHelp, 1) < red(darkHelp, 2))
        #expect(try red(darkHelp, 1) > red(dark, 1) + 0.015, "深色气泡保留暗部细节")
        #expect(try red(darkHelp, 2) < 0.68)
        let after = try #require(image.dataProvider?.data)
        #expect((after as Data) == (before as Data))
        #expect(BrewArtworkTone.original.apply(to: image) === image)
    }

    @MainActor @Test func porcelainBirdMotifsRetainBluePigmentAndTransparentMargins() throws {
        for candidate in [BrewPorcelainPatternScene.risingBird, BrewPorcelainPatternScene.glidingBird] {
            let source = try #require(candidate)
            let image = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
            let pixels = NSBitmapImageRep(cgImage: image)
            var visible = 0, clear = 0
            for y in stride(from: 0, to: pixels.pixelsHigh, by: 8) {
                for x in stride(from: 0, to: pixels.pixelsWide, by: 8) {
                    let color = try #require(pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    if color.alphaComponent > 0.25 && color.blueComponent > color.redComponent { visible += 1 }
                    if color.alphaComponent < 0.05 { clear += 1 }
                }
            }
            #expect(visible > 100 && clear > 100)
            for x in [0, pixels.pixelsWide - 1] {
                for y in [0, pixels.pixelsHigh - 1] {
                    let cornerColor = try #require(pixels.colorAt(x: x, y: y))
                    #expect(cornerColor.alphaComponent == 0)
                }
            }
        }
    }

    @Test func presetStylesKeepReadableAccentAndButtonContrast() {
        #expect(!BrewVisualStyle.presets.isEmpty)
        func luminance(_ source: NSColor) -> Double {
            let c = source.usingColorSpace(.sRGB)!
            func linear(_ x: CGFloat) -> Double { x <= 0.04045 ? Double(x / 12.92) : pow(Double((x + 0.055) / 1.055), 2.4) }
            return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
        }
        func contrast(_ a: NSColor, _ b: NSColor) -> Double {
            let x = luminance(a), y = luminance(b)
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }
        for style in BrewVisualStyle.presets {
            let p = style.palette()
            #expect(contrast(NSColor(p.fieldColor), p.isDark ? .white : .black) >= 7, Comment(rawValue: style.rawValue + " 输入区域"))
            let backdrop: NSColor = p.isDark ? .white : .black
            let composite = backdrop.blended(withFraction: p.fieldOpacity, of: NSColor(p.fieldColor))!
            #expect(contrast(composite, p.isDark ? .white : .black) >= 4.5,
                Comment(rawValue: style.rawValue + " 半透明输入区域在明暗极限背景上仍可读"))
            #expect(contrast(p.nsColor, p.surfaceNSColor) >= 4.5, Comment(rawValue: style.rawValue))
            #expect(contrast(p.nsColor, p.isDark ? p.canvasNSColor : .white) >= 4.5, Comment(rawValue: style.rawValue))
            if !p.isDark {
                for color in [p.success, p.danger, p.rest, p.makeup, p.leave, p.compensatory] {
                    #expect(contrast(NSColor(color), p.surfaceNSColor) >= 4.5, Comment(rawValue: style.rawValue + " 语义色"))
                }
            }
        }
    }

    @Test func unusedArtworkDoesNotShipWithTheApp() {
        for name in ["Sunflowers", "BauhausComposition", "BauhausEightTimes", "BauhausOnWhiteII",
                     "PorcelainTeapot", "PorcelainTeaLayers", "AnimeMountainPath"] {
            #expect(Bundle.main.url(forResource: name, withExtension: "jpg") == nil)
            #expect(Bundle.main.url(forResource: name, withExtension: "png") == nil)
            #expect(Bundle.main.url(forResource: name + "-Provenance", withExtension: "json") == nil)
            #expect(Bundle.main.url(forResource: name + "-NOTICE", withExtension: "txt") == nil)
            #expect(Bundle.main.url(forResource: name + "-Prompt", withExtension: "txt") == nil)
        }
        #expect(NSImage(named: "PorcelainTeapot") == nil)
        for (name, suffix) in [("PaydayGSAP", "js"), ("PaydayCelebration", "html"),
                               ("PaydayConfetti", "js"), ("PaydayGlyphs", "js"), ("GSAP-NOTICE", "txt")] {
            #expect(Bundle.main.url(forResource: name, withExtension: suffix) == nil)
        }
    }

    @Test func artworkShipsLosslesslyWhileProvenanceStaysInTheRepository() throws {
        let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let records = repository.appendingPathComponent("Artwork/Provenance", isDirectory: true)
        for name in ["StarryNight", "RhoneNight", "CountryRoadNight", "GreatWave", "CubistStillLife", "CubistHarlequin", "CubistCheckerboard", "WesternFrontierTown", "WesternDesertTrail", "WesternShowdown", "ChinesePorcelainPattern", "ChinesePorcelainBirds", "ChinesePorcelainRiver", "PersianFloral", "InkAutumnMountains", "InkRiverLandscape", "InkFishShrimp", "AnimeMeadow", "AnimeLavender", "FujiClearMorning", "FujiLakeMisaka", "InkFishWater", "GothicLeadlightPanel", "GothicLeadlightSecondary", "GothicLeadlightTertiary", "ArtDecoFans", "ArtDecoPalmettes", "ArtDecoInlays"] {
            let imageURL = try #require(BrewArtworkSource.url(named: name))
            let bundled = try Data(contentsOf: imageURL)
            let size = try pixelSize(of: imageURL)
            #expect(size.width >= 1000 && size.height >= 1000)
            let metadata = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: records.appendingPathComponent(name + "-Provenance.json"))) as? [String: Any])
            if metadata["sourceKind"] as? String == "original-generation" {
                let promptName = try #require(metadata["generationPromptFile"] as? String)
                let promptHash = SHA256.hash(data: try Data(contentsOf: records.appendingPathComponent(promptName))).map { String(format: "%02x", $0) }.joined()
                #expect(promptHash == metadata["generationPromptSha256"] as? String)
            } else if metadata["kind"] as? String == "original-generated-artwork" {
                #expect((metadata["prompt"] as? String)?.isEmpty == false)
                #expect(metadata["generator"] as? String == "Built-in image_gen")
            } else {
                let license = (metadata["license"] as? String ?? "").lowercased()
                #expect(license.contains("public domain") || license.contains("cc0"))
                #expect((metadata["source"] as? String)?.hasPrefix("https://") == true)
            }
            #expect(metadata["bundledFile"] as? String == imageURL.lastPathComponent)
            #expect(metadata["bundledBytes"] as? Int == bundled.count)
            #expect(SHA256.hash(data: bundled).map { String(format: "%02x", $0) }.joined() == metadata["sha256"] as? String)
            let originalURL = repository.appendingPathComponent("Artwork/SkinOriginals").appendingPathComponent(try #require(metadata["originalFile"] as? String))
            #expect(SHA256.hash(data: try Data(contentsOf: originalURL)).map { String(format: "%02x", $0) }.joined() == metadata["originalSha256"] as? String)
            #expect(try pixelSize(of: originalURL) == size)
            #expect(FileManager.default.fileExists(atPath: records.appendingPathComponent(name + "-NOTICE.txt").path))
            for (suffix, ext) in [("-Provenance", "json"), ("-NOTICE", "txt"), ("-Prompt", "txt"), ("-Original", "svg")] {
                #expect(Bundle.main.url(forResource: name + suffix, withExtension: ext) == nil)
            }
            #expect(Bundle.main.url(forResource: name, withExtension: "heic") == nil)
        }
    }

    private func pixelSize(of url: URL) throws -> CGSize {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        return CGSize(width: try #require(properties[kCGImagePropertyPixelWidth] as? Int), height: try #require(properties[kCGImagePropertyPixelHeight] as? Int))
    }

    @Test func presetsSuspendCustomColorsAndBackgroundWithoutDestroyingThem() throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "app.dayperk.tests.style." + UUID().uuidString))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let settings = AppearanceSettings(defaults: defaults, imageURL: url)
        settings.select(.rose)
        let background = BackgroundPreferences(enabled: true, dimming: 0.6, windowCrop: BackgroundCrop(x: 0.2), panelCrop: BackgroundCrop(x: 0.8))
        settings.updateBackground(background)
        settings.selectStyle(.ink)
        settings.select(.blue)
        settings.updateBackground(BackgroundPreferences())
        #expect(!settings.usesBackgroundImage && settings.theme == .rose && settings.background == background)
        let restored = AppearanceSettings(defaults: defaults, imageURL: url)
        #expect(restored.style == .ink && restored.background == background)
        restored.selectStyle(.custom)
        #expect(restored.theme == .rose && restored.background == background)
    }

    @Test func savedStyleKeysRestoreAfterCaseRenaming() throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "app.dayperk.tests.saved-styles." + UUID().uuidString))
        let imageURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let cases: [(String, BrewVisualStyle, String)] = [
            ("monet", .postImpressionism, "vanGogh"),
            ("diner", .western, "diner"),
            ("artNouveau", .cubism, "artNouveau"),
        ]
        for (key, style, identifier) in cases {
            defaults.set(key, forKey: "brewVisualStyle")
            let settings = AppearanceSettings(defaults: defaults, imageURL: imageURL)
            #expect(settings.style == style)
            #expect(settings.style.id == identifier)
            settings.selectStyle(.custom)
            settings.selectStyle(style)
            #expect(defaults.string(forKey: "brewVisualStyle") == key)
        }
    }

    @Test func backupRestoresStyleAndOriginalCustomPreferencesTogether() throws {
        let name = "app.dayperk.tests.style-backup." + UUID().uuidString
        let defaults = try #require(TemporaryTestDefaults(domain: name))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let settings = AppearanceSettings(defaults: defaults, imageURL: url)
        settings.select(.mint); settings.selectStyle(.gothic)
        let archive = try AppDataBackup.create(defaults: defaults, backgroundURL: url)
        settings.selectStyle(.custom); settings.select(.red)
        try AppDataBackup.restore(archive, defaults: defaults, domain: name, backgroundURL: url)
        settings.reloadFromStorage()
        #expect(settings.style == .gothic && settings.theme == .mint)
        try settings.resetToDefaults()
        #expect(settings.style == .custom && settings.theme == .cyan)
    }

    @Test func allSupportedLanguagesTranslateStyleNamesAndRules() throws {
        for language in ["zh-Hans", "zh-Hant", "en", "fr", "de", "ja", "ko"] {
            let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let keys = ["style.title", "style.preset.title", "style.scope", "style.custom_only", "style.selected"] + BrewVisualStyle.allCases.flatMap { ["style.\($0.rawValue).title", "style.\($0.rawValue).detail"] }
            for key in keys { #expect(bundle.localizedString(forKey: key, value: nil, table: nil) != key, Comment(rawValue: language + ": " + key)) }
        }
    }
}
