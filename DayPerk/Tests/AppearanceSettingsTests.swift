import AppKit
import Combine
import SwiftUI
@testable import DayPerk
import Testing

struct AppearanceSettingsTests {
    @Test func stalePreparedSelectionsCannotOverwriteANewerSelectionOrStorageReload() throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "appearance-requests-\(UUID().uuidString)"))
        let settings = AppearanceSettings(defaults: defaults,
            imageURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"))
        let first = settings.beginStyleSelection()
        let last = settings.beginStyleSelection()
        settings.selectStyle(.cyberpunk, request: last)
        settings.selectStyle(.anime, request: first)
        #expect(settings.style == .cyberpunk)
        let beforeReload = settings.beginStyleSelection()
        defaults.set(BrewVisualStyle.custom.rawValue, forKey: "brewVisualStyle")
        settings.reloadFromStorage()
        settings.selectStyle(.anime, request: beforeReload)
        #expect(settings.style == .custom)
        let beforeDirectSelection = settings.beginStyleSelection()
        settings.selectStyle(.custom)
        settings.selectStyle(.anime, request: beforeDirectSelection)
        #expect(settings.style == .custom)
    }

    @Test func selectingTheSameAppearanceDoesNotPublishOrRewriteIt() throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "appearance-publications-\(UUID().uuidString)"))
        let settings = AppearanceSettings(defaults: defaults,
            imageURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"))
        var publications = 0
        let token = settings.objectWillChange.sink { publications += 1 }
        settings.selectStyle(.custom); settings.select(.cyan); settings.updateBackground(settings.background)
        #expect(publications == 0)
        settings.selectStyle(.cyberpunk)
        #expect(publications == 1 && settings.style == .cyberpunk)
        settings.selectStyle(.cyberpunk); settings.select(.purple)
        #expect(publications == 1)
        settings.selectStyle(.custom); settings.select(.purple); settings.select(.purple)
        #expect(publications == 3 && settings.theme == .purple)
        #expect(defaults.string(forKey: "brewVisualStyle") == BrewVisualStyle.custom.rawValue)
        #expect(defaults.string(forKey: "brewTheme") == BrewTheme.purple.rawValue)
        withExtendedLifetime(token) {}
    }

    @Test func newUsersStartWithCustomAndSavedStylesAreNeverReset() throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "appearance-mode-\(UUID().uuidString)"))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        #expect(AppearanceSettings(defaults: defaults, imageURL: url).style == .custom)
        #expect(defaults.string(forKey: "brewVisualStyle") == nil)
        for style in BrewVisualStyle.allCases {
            defaults.set(style.rawValue, forKey: "brewVisualStyle")
            #expect(AppearanceSettings(defaults: defaults, imageURL: url).style == style)
            #expect(defaults.string(forKey: "brewVisualStyle") == style.rawValue)
        }
    }

    @MainActor @Test func modeOptionsInterpolateOnlyTheirOwnHeight() throws {
        for phase in [0.0, 0.25, 0.5, 0.75, 1.0, 0.5, 0.0] {
            let content = BrewStyleOptionsLayout(progress: phase) {
                Color.red.frame(height: 100).opacity(1 - phase)
                Color.blue.frame(height: 300).opacity(phase)
            }.clipped().frame(width: 320)
            let renderer = ImageRenderer(content: content)
            let image = try #require(renderer.cgImage)
            #expect(image.width == 320)
            #expect(image.height == 100 + Int(200 * phase))
        }
    }

    @MainActor @Test func modeChangesPreserveCustomValuesAndUseTheSelectedContentHeight() throws {
        let defaults = try #require(TemporaryTestDefaults(domain: "appearance-mode-layout-\(UUID().uuidString)"))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        let settings = AppearanceSettings(defaults: defaults, imageURL: url)
        settings.select(.rose)
        let background = BackgroundPreferences(enabled: true, dimming: 0.6,
            windowCrop: BackgroundCrop(x: 0.2, zoom: 1.5), panelCrop: BackgroundCrop(x: 0.8))
        settings.updateBackground(background)
        func imageHeight() throws -> Int {
            let content = BrewStylePicker(appearance: settings, artworkPrepared: false) {
                Text("Custom controls").frame(height: 160)
            }.frame(width: 760).transaction { $0.disablesAnimations = true }
            return try #require(ImageRenderer(content: content).cgImage).height
        }
        let customHeight = try imageHeight()
        settings.selectStyle(.ink)
        #expect(try imageHeight() > customHeight + 200)
        settings.selectStyle(.custom)
        #expect(try imageHeight() == customHeight)
        #expect(settings.theme == .rose && settings.background == background)
    }

    @Test func cropFillsBothWindowsAndHonorsSelection() {
        let image = CGSize(width: 1600, height: 900)
        for size in [CGSize(width: 980, height: 740), CGSize(width: 430, height: 560)] {
            let left = BackgroundCrop(x: 0, y: 0).imageFrame(image: image, viewport: size)
            let right = BackgroundCrop(x: 1, y: 1).imageFrame(image: image, viewport: size)
            #expect(left.width >= size.width && left.height >= size.height)
            #expect(left.minX == 0 && left.minY == 0)
            #expect(abs(right.maxX - size.width) < 0.001)
            #expect(abs(right.maxY - size.height) < 0.001)
            let zoomed = BackgroundCrop(zoom: 2).imageFrame(image: image, viewport: size)
            #expect(zoomed.width == left.width * 2)
        }
    }

    @Test func invalidCropValuesAndEmptyImageCannotEscapeBounds() {
        let crop = BackgroundCrop(x: .nan, y: -20, zoom: .infinity).sanitized
        #expect(crop == BackgroundCrop(x: 0.5, y: 0, zoom: 1))
        #expect(BackgroundCrop(x: 4, y: 8, zoom: 20).sanitized == BackgroundCrop(x: 1, y: 1, zoom: 3))
        #expect(crop.imageFrame(image: .zero, viewport: CGSize(width: 10, height: 10)) == .zero)
    }

    @Test func backgroundPreferencesPersistIndependentlyForEachWindow() {
        let defaults = TemporaryTestDefaults(domain: "appearance-\(UUID().uuidString)")!
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        let settings = AppearanceSettings(defaults: defaults, imageURL: url)
        var value = settings.background
        value.enabled = true; value.windowCrop.x = 0.1; value.panelCrop.x = 0.9; value.panelCrop.zoom = 2
        settings.updateBackground(value)
        let restored = AppearanceSettings(defaults: defaults, imageURL: url)
        #expect(restored.background == value)
        value.dimming = 9; value.windowCrop.zoom = -2
        settings.updateBackground(value)
        #expect(settings.background.dimming == 0.8 && settings.background.windowCrop.zoom == 1)
    }

    @Test func importedImageSurvivesReloadAndInvalidReplacementKeepsIt() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("brew-background-test-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let input = folder.appendingPathComponent("input.png")
        let output = folder.appendingPathComponent("stored/background.png")
        let pixels = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 120, pixelsHigh: 80, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try #require(pixels.representation(using: .png, properties: [:])).write(to: input)
        let defaults = TemporaryTestDefaults(domain: "appearance-\(UUID().uuidString)")!
        let settings = AppearanceSettings(defaults: defaults, imageURL: output)
        try settings.importBackground(from: input)
        #expect(settings.background.enabled && settings.backgroundImage != nil)
        #expect(AppearanceSettings(defaults: defaults, imageURL: output).backgroundImage != nil)
        let previous = try Data(contentsOf: output)
        let invalid = folder.appendingPathComponent("invalid.png")
        try Data("invalid".utf8).write(to: invalid)
        #expect(throws: DayPerkInputError.self) { try settings.importBackground(from: invalid) }
        #expect(try Data(contentsOf: output) == previous)
        try settings.importBackground(from: input)
        #expect(try Data(contentsOf: output.deletingPathExtension().appendingPathExtension("backup.png")) == previous)
    }
}
