import AppKit
import SwiftUI

enum BrewSkinManifestError: Error, Equatable {
    case invalidIdentifier(String)
    case reservedIdentifier(String)
    case invalidVersion
    case missingTitle
    case invalidColor(String)
    case invalidBorderWidth
    case unknownRenderer(String)
    case invalidResource(String)
    case missingResource(String)
    case checksumMismatch(String)
    case resourceConflict(String)
}

enum BrewFontDesignKind: String, Codable {
    case `default`, serif, rounded, monospaced

    var design: Font.Design {
        switch self {
        case .default: .default
        case .serif: .serif
        case .rounded: .rounded
        case .monospaced: .monospaced
        }
    }
}

struct BrewSkinManifest: Codable, Equatable {
    struct Resource: Codable, Equatable {
        var file: String
        var sha256: String
        var name: String { (file as NSString).deletingPathExtension }
    }

    struct Palette: Codable, Equatable {
        var accent: String
        var canvas: String
        var surface: String
        var sidebar: String
        var secondary: String
        var dark: Bool
    }

    struct Backdrop: Codable, Equatable {
        var window: String
        var panel: String
    }

    var id: String
    var version: Int
    var titles: [String: String]
    var details: [String: String]
    var palette: Palette
    var fontDesign: BrewFontDesignKind
    var borderWidth: Double
    var contour: String
    var material: String
    var ornaments: String
    var chartTreatment: WorkStatusChartTreatment
    var toggleArtwork: BrewToggleArtwork
    var buttonAccent: BrewButtonAccentKind
    var goalTrack: BrewGoalTrackKind
    var backdrop: Backdrop?
    var artwork: [Resource]
    var previews: [Resource]

    var localizedTitle: String { localized(titles) }
    var localizedDetail: String { localized(details) }

    func validate() throws {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !id.isEmpty, id.count <= 64, id.unicodeScalars.allSatisfy(allowed.contains) else { throw BrewSkinManifestError.invalidIdentifier(id) }
        guard version > 0 else { throw BrewSkinManifestError.invalidVersion }
        guard titles.values.contains(where: { !$0.isEmpty }) else { throw BrewSkinManifestError.missingTitle }
        for hex in [palette.accent, palette.canvas, palette.surface, palette.sidebar, palette.secondary] where Self.rgb(hex) == nil {
            throw BrewSkinManifestError.invalidColor(hex)
        }
        guard borderWidth.isFinite, (0 ... 4).contains(borderWidth) else { throw BrewSkinManifestError.invalidBorderWidth }
        for renderer in [contour, material, ornaments] where BrewSkinRegistry.bundled[renderer] == nil {
            throw BrewSkinManifestError.unknownRenderer(renderer)
        }
        let names = Set(artwork.map(\.name))
        for resource in artwork + previews {
            let ext = (resource.file as NSString).pathExtension.lowercased()
            guard !resource.file.contains("/"), !resource.file.hasPrefix("."), ["webp", "png", "jpg", "jpeg"].contains(ext),
                  resource.sha256.count == 64, resource.sha256.allSatisfy(\.isHexDigit) else {
                throw BrewSkinManifestError.invalidResource(resource.file)
            }
        }
        if let backdrop, !names.contains(backdrop.window) || !names.contains(backdrop.panel) {
            throw BrewSkinManifestError.invalidResource(names.contains(backdrop.window) ? backdrop.panel : backdrop.window)
        }
    }

    var brewPalette: BrewPalette {
        let color = { (hex: String) in Self.rgb(hex) ?? 0 }
        return BrewPalette(color(palette.accent), color(palette.canvas), color(palette.surface), color(palette.sidebar),
            color(palette.secondary), dark: palette.dark)
    }

    static func rgb(_ hex: String) -> UInt32? {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return UInt32(digits, radix: 16)
    }

    private func localized(_ values: [String: String]) -> String {
        let code = LocalizationManager.shared.effectiveLanguageCode
        let language = String(code.prefix { $0 != "-" })
        return values[code] ?? values[language] ?? values["en"] ?? values.keys.sorted().first.flatMap { values[$0] } ?? id
    }
}

struct BrewManifestSkin: BrewSkin {
    let manifest: BrewSkinManifest
    private let shape: any BrewSkin
    private let surface: any BrewSkin
    private let ornament: any BrewSkin
    private let resolvedPalette: BrewPalette

    init(manifest: BrewSkinManifest) {
        self.manifest = manifest
        shape = BrewSkinRegistry.bundled[manifest.contour] ?? CustomSkin()
        surface = BrewSkinRegistry.bundled[manifest.material] ?? CustomSkin()
        ornament = BrewSkinRegistry.bundled[manifest.ornaments] ?? CustomSkin()
        resolvedPalette = manifest.brewPalette
    }

    func palette(custom theme: BrewTheme) -> BrewPalette { resolvedPalette }
    var fontDesign: Font.Design { manifest.fontDesign.design }
    var borderWidth: CGFloat { manifest.borderWidth }
    var chartTreatment: WorkStatusChartTreatment { manifest.chartTreatment }
    var toggleArtwork: BrewToggleArtwork { manifest.toggleArtwork }
    var buttonAccent: BrewButtonAccentKind { manifest.buttonAccent }
    var goalTrack: BrewGoalTrackKind { manifest.goalTrack }

    func contour(in rect: CGRect, radius r: CGFloat) -> Path { shape.contour(in: rect, radius: r) }
    func panelOutline(in rect: CGRect) -> Path { shape.panelOutline(in: rect) }
    func fieldShape(in rect: CGRect) -> Path { shape.fieldShape(in: rect) }
    var checkboxRadius: CGFloat { shape.checkboxRadius }

    var materialRelief: BrewMaterialRelief? { surface.materialRelief }
    var materialGrain: BrewMaterialGrain { surface.materialGrain }
    var materialOpacity: Double { surface.materialOpacity }
    var surfaceTextureStrength: Double? { surface.surfaceTextureStrength }

    var surfaceOrnament: Bool { ornament.surfaceOrnament }
    var surfaceInnerStroke: Bool { ornament.surfaceInnerStroke }
    func drawSurfaceOrnament(in context: GraphicsContext, size: CGSize, palette: BrewPalette) {
        ornament.drawSurfaceOrnament(in: context, size: size, palette: palette)
    }
    var panelTrimOutline: Bool { ornament.panelTrimOutline }
    func drawPanelTrim(in context: inout GraphicsContext, size: CGSize, palette p: BrewPalette, panel: Bool) {
        ornament.drawPanelTrim(in: &context, size: size, palette: p, panel: panel)
    }
    func panelTrimFrame(_ palette: BrewPalette) -> AnyView? { ornament.panelTrimFrame(palette) }

    var readsArtworkTone: Bool { manifest.backdrop != nil }
    var collectionPaintings: (window: String, panel: String)? { manifest.backdrop.map { ($0.window, $0.panel) } }
    func backdrop(_ backdrop: BrewStyleBackdrop, tone: BrewArtworkTone) -> AnyView {
        guard let paintings = manifest.backdrop else { return AnyView(EmptyView()) }
        let name = backdrop.panel && backdrop.secondaryLevel == 0 ? paintings.panel : paintings.window
        return AnyView(BrewCollectionPainting(name: name, tone: tone, wash: backdrop.palette.canvas.opacity(backdrop.secondaryLevel > 0 ? 0 : 0.12)))
    }
}
