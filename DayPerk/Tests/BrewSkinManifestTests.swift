import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewSkinManifestTests {
    private static func png(red: CGFloat, size: Int) throws -> Data {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        NSColor(srgbRed: red, green: 0.4, blue: 0.6, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: size, height: size).fill()
        image.unlockFocus()
        let rep = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func manifestJSON(id: String, window: String, panel: String, preview: String) -> String {
        """
        {
          "id": "\(id)",
          "version": 1,
          "titles": {"en": "Harbor Lights", "zh-Hans": "港湾灯火"},
          "details": {"en": "A remote test skin.", "zh-Hans": "远程测试皮肤。"},
          "palette": {"accent": "#F2C14E", "canvas": "#0E2233", "surface": "#173247", "sidebar": "#10283A", "secondary": "#5FB3B3", "dark": true},
          "fontDesign": "serif",
          "borderWidth": 1.2,
          "contour": "persian",
          "material": "artDeco",
          "ornaments": "gothic",
          "chartTreatment": "deco",
          "toggleArtwork": "steppedRocker",
          "buttonAccent": "treatment",
          "goalTrack": "glass",
          "backdrop": {"window": "HarborWindow", "panel": "HarborPanel"},
          "artwork": [
            {"file": "HarborWindow.png", "sha256": "\(window)"},
            {"file": "HarborPanel.png", "sha256": "\(panel)"}
          ],
          "previews": [{"file": "HarborPreview.png", "sha256": "\(preview)"}]
        }
        """
    }

    private func resources() throws -> (URL, [String: String]) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("BrewSkinManifestTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var digests: [String: String] = [:]
        for (index, name) in ["HarborWindow", "HarborPanel", "HarborPreview"].enumerated() {
            let data = try Self.png(red: 0.2 + Double(index) * 0.3, size: 64)
            try data.write(to: directory.appendingPathComponent(name + ".png"))
            digests[name] = Self.digest(data)
        }
        return (directory, digests)
    }

    private func render(_ view: some View, style: BrewVisualStyle, size: CGSize) throws -> NSBitmapImageRep {
        let palette = style.palette()
        let host = NSHostingView(rootView: view.environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, palette)
            .fontDesign(style.skin.fontDesign).frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    @Test func manifestUsingBuiltInRenderersRegistersAndRenders() throws {
        let (directory, digests) = try resources()
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = "test.harbor-lights"
        let json = Self.manifestJSON(id: id, window: digests["HarborWindow"]!, panel: digests["HarborPanel"]!, preview: digests["HarborPreview"]!)
        let manifest = try JSONDecoder().decode(BrewSkinManifest.self, from: Data(json.utf8))
        #expect(try JSONDecoder().decode(BrewSkinManifest.self, from: JSONEncoder().encode(manifest)) == manifest)
        #expect(BrewVisualStyle(rawValue: id) == nil)
        let style = try BrewSkinRegistry.shared.register(manifest, resourcesAt: directory)
        defer { BrewSkinRegistry.shared.unregister(id) }

        #expect(style.rawValue == id && BrewVisualStyle(rawValue: id) == style)
        #expect(BrewVisualStyle.registered.contains(style) && BrewVisualStyle.presets.contains(style))
        #expect(!BrewVisualStyle.allCases.contains(style))
        #expect(BrewArtworkSource.url(named: "HarborPanel") == directory.appendingPathComponent("HarborPanel.png"))
        #expect(BrewArtworkSource.url(named: "HarborPreview") == directory.appendingPathComponent("HarborPreview.png"))
        let language = LocalizationManager.shared.currentLanguage
        LocalizationManager.shared.setLanguage(.english)
        #expect(style.title == "Harbor Lights")
        LocalizationManager.shared.setLanguage(language)
        let skin = style.skin
        #expect(skin.chartTreatment == .deco && skin.toggleArtwork == .steppedRocker && skin.goalTrack == .glass)
        #expect(skin.fontDesign == .serif && skin.borderWidth == 1.2 && skin.palette(custom: .cyan).isDark)
        let rect = CGRect(x: 0, y: 0, width: 120, height: 40)
        #expect(skin.contourPath(in: rect, radius: 8) == BrewVisualStyle.persian.skin.contourPath(in: rect, radius: 8))
        #expect(!BrewStyleArtworkPreparation.preparedPaintings(style).isEmpty)

        let palette = style.palette()
        let gallery = VStack(spacing: 8) {
            BrewStyleBackdrop(style: style, palette: palette, panel: false).frame(height: 120).clipped()
            BrewSurface(appearance: .shared).frame(height: 60)
            BrewDashboardSurface(appearance: .shared).frame(height: 60)
            HStack {
                BrewToggleIndicator(progress: 1, style: style, palette: palette)
                BrewCheckboxArtwork(style: style, palette: palette, progress: 0.5)
                BrewManagementIcon(action: .trash)
                Button("Save") {}.buttonStyle(BrewButtonStyle(prominent: true))
                TextField("Value", text: .constant("42")).textFieldStyle(BrewTextFieldStyle())
            }
            ZStack { BrewPanelTrim(appearance: .shared, panel: true) }.frame(height: 160)
        }.background(palette.canvas)
        let bitmap = try render(gallery, style: style, size: CGSize(width: 420, height: 520))
        var colors = Set<Int>()
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: 7) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: 7) {
                if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    colors.insert(Int(color.redComponent * 255) << 16 | Int(color.greenComponent * 255) << 8 | Int(color.blueComponent * 255))
                }
            }
        }
        #expect(colors.count > 8)
        _ = try render(BrewStylePreviewView(style: style, surface: .panel), style: style, size: CGSize(width: 900, height: 740))

        BrewSkinRegistry.shared.unregister(id)
        #expect(BrewVisualStyle(rawValue: id) == nil && !BrewVisualStyle.presets.contains(style))
        #expect(BrewArtworkSource.url(named: "HarborPanel") == nil)
    }

    @Test func invalidManifestsAreRejectedWithoutRegistering() throws {
        let (directory, digests) = try resources()
        defer { try? FileManager.default.removeItem(at: directory) }
        func manifest(id: String, window: String? = nil) throws -> BrewSkinManifest {
            try JSONDecoder().decode(BrewSkinManifest.self, from: Data(Self.manifestJSON(id: id, window: window ?? digests["HarborWindow"]!,
                panel: digests["HarborPanel"]!, preview: digests["HarborPreview"]!).utf8))
        }
        #expect(throws: BrewSkinManifestError.checksumMismatch("HarborWindow.png")) {
            try BrewSkinRegistry.shared.register(manifest(id: "test.tampered", window: String(repeating: "0", count: 64)), resourcesAt: directory)
        }
        #expect(throws: BrewSkinManifestError.reservedIdentifier("ink")) {
            try BrewSkinRegistry.shared.register(manifest(id: "ink"), resourcesAt: directory)
        }
        var unknown = try manifest(id: "test.unknown")
        unknown.contour = "vaporwave"
        #expect(throws: BrewSkinManifestError.unknownRenderer("vaporwave")) {
            try BrewSkinRegistry.shared.register(unknown, resourcesAt: directory)
        }
        var escaping = try manifest(id: "test.escaping")
        escaping.artwork[0].file = "../HarborWindow.png"
        #expect(throws: BrewSkinManifestError.invalidResource("../HarborWindow.png")) {
            try BrewSkinRegistry.shared.register(escaping, resourcesAt: directory)
        }
        #expect(BrewSkinRegistry.shared.remoteIdentifiers.isEmpty)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BrewSkinManifest.self, from: Data(Self.manifestJSON(id: "test.kind", window: "", panel: "", preview: "")
                .replacingOccurrences(of: "\"steppedRocker\"", with: "\"laserSword\"").utf8))
        }
    }
}
