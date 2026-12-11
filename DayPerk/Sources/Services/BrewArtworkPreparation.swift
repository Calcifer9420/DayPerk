import AppKit

final class BrewArtworkPreparation: @unchecked Sendable {
    private let condition = NSCondition()
    private var loading = false
    private var ready = false

    var isReady: Bool {
        condition.lock(); defer { condition.unlock() }
        return ready
    }

    func prepare(_ operation: () -> Void) {
        condition.lock()
        while loading { condition.wait() }
        guard !ready else { condition.unlock(); return }
        loading = true
        condition.unlock()
        operation()
        condition.lock()
        ready = true; loading = false
        condition.broadcast(); condition.unlock()
    }
}

enum BrewStyleArtworkPreparation {
    static func prepareThumbnails() {
        for style in BrewVisualStyle.presets {
            guard let names = collectionPaintings(for: style) else { continue }
            _ = BrewCollectionPainting.painting(named: names.panel, tone: .original, pixelSize: 512)
        }
    }

    static func prepare(_ style: BrewVisualStyle, windowPixelSize: Int = 3072, panelPixelSize: Int = 3072) {
        _ = preparedPaintings(style, windowPixelSize: windowPixelSize, panelPixelSize: panelPixelSize)
    }

    static func preparedPaintings(_ style: BrewVisualStyle, windowPixelSize: Int = 3072, panelPixelSize: Int = 3072) -> [String: NSImage] {
        BrewMaterialTexture.prepare(style)
        switch style {
        case .ink: BrewInkScene.prepareArtwork(); return [:]
        case .porcelain: BrewPorcelainPatternScene.prepareArtwork(); return [:]
        case .persian: BrewPersianPatternScene.prepareArtwork(); return [:]
        default: break
        }
        guard let names = collectionPaintings(for: style) else { return [:] }
        let tone: BrewArtworkTone = [.gothic, .anime, .cubism, .western, .ukiyoe].contains(style) ? .original : style.palette().isDark ? .darkReading : .lightReading
        var images: [String: NSImage] = [:]
        if let image = BrewCollectionPainting.painting(named: names.panel, tone: .original, pixelSize: panelPixelSize) {
            images[names.panel + ":original:" + String(panelPixelSize)] = image
        }
        if let image = BrewCollectionPainting.painting(named: names.window, tone: tone, pixelSize: windowPixelSize) {
            images[names.window + ":" + tone.rawValue + ":" + String(windowPixelSize)] = image
        }
        return images
    }

    private static func collectionPaintings(for style: BrewVisualStyle) -> (window: String, panel: String)? {
        switch style {
        case .postImpressionism: ("CountryRoadNight", "StarryNight")
        case .ukiyoe: ("GreatWave", "GreatWave")
        case .cubism: ("CubistStillLife", "CubistHarlequin")
        case .anime: (AnimeArtwork.window.rawValue, AnimeArtwork.panel.rawValue)
        case .western: ("WesternDesertTrail", "WesternFrontierTown")
        case .gothic: ("GothicLeadlightPanel", "GothicLeadlightPanel")
        case .artDeco: ("ArtDecoPalmettes", "ArtDecoFans")
        default: nil
        }
    }
}
