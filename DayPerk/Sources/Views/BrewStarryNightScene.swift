import AppKit
import CoreImage
import ImageIO
import SwiftUI

enum BrewArtworkTone: String {
    case original, lightReading, darkReading, lightHelpReading, darkHelpReading
    private static let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    func apply(to image: CGImage) -> CGImage {
        guard self != .original else { return image }

        let source = CIImage(cgImage: image)
        let adjusted = self == .darkHelpReading
            ? source.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.75])
            : source.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: self == .lightHelpReading ? 0.84 : 0.55,
            kCIInputBrightnessKey: self == .darkReading ? -0.28 : self == .lightHelpReading ? 0.05 : 0.23,
        ])
        return Self.context.createCGImage(adjusted, from: adjusted.extent,
            format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) ?? image
    }
}

enum PostImpressionistArtwork: String, CaseIterable {
    case starryNight = "StarryNight"
    case rhoneNight = "RhoneNight"
    case countryRoadNight = "CountryRoadNight"
}

enum AnimeArtwork: String, CaseIterable {
    case window = "AnimeSkyFields"
    case panel = "AnimeLakeDusk"
}

struct BrewStarryNightScene: View {
    var artwork: PostImpressionistArtwork = .starryNight
    var tone = BrewArtworkTone.original
    var body: some View {
        BrewCollectionPainting(name: artwork.rawValue, tone: tone,
            crop: BackgroundCrop(x: artwork == .starryNight ? 0.80 : 0.5, y: 0.5),
            wash: tone == .darkHelpReading || tone == .lightHelpReading ? .clear
                : Color(red: 0.07, green: 0.09, blue: 0.21).opacity(0.21))
    }
}

struct BrewCollectionPainting: View {
    var name: String
    var tone = BrewArtworkTone.original
    var crop = BackgroundCrop()
    var zoom: CGFloat = 1
    var wash = Color.clear
    @Environment(\.brewArtworkPixelSize) private var pixelSize
    @Environment(\.brewPreparedArtwork) private var preparedArtwork
    @Environment(\.displayScale) private var displayScale
    nonisolated static func painting(named name: String, tone: BrewArtworkTone, pixelSize: Int = 3072) -> NSImage? {
        artwork(named: name, tone: tone, pixelSize: pixelSize)?.image
    }

    nonisolated static func artwork(named name: String, tone: BrewArtworkTone, pixelSize: Int) -> BrewDecodedArtwork? {
        BrewArtworkCache.artwork(cacheName(name, tone), pixelSize: pixelSize, native: nativeLength(name)) { size in
            guard let decoded = BrewArtworkSource.decode(named: name, pixelSize: size) else { return nil }
            let rendered = tone.apply(to: decoded)
            return NSImage(cgImage: rendered, size: NSSize(width: rendered.width, height: rendered.height))
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let request = BrewArtworkSource.pixelSize(named: name).map {
                BrewArtworkResolution.pixelSize(image: $0, viewport: geometry.size, crop: crop, zoom: zoom, scale: displayScale, limit: pixelSize)
            } ?? pixelSize
            let name = name, tone = tone
            BrewCachedArtwork(name: Self.cacheName(name, tone), request: request, native: Self.nativeLength(name),
                pinned: pinned(request: request), build: { Self.artwork(named: name, tone: tone, pixelSize: $0)?.image }) { image in
                CroppedBackgroundImage(image: image, crop: crop).scaleEffect(zoom)
                wash
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }

    private func pinned(request: Int) -> BrewDecodedArtwork? {
        let prefix = name + ":" + tone.rawValue + ":"
        return BrewArtworkCache.preferred(preparedArtwork.paintings.compactMap { key, image in
            guard key.hasPrefix(prefix), let size = Int(key.dropFirst(prefix.count)) else { return nil }
            return BrewDecodedArtwork(image: image, pixelSize: size)
        }, request: request)
    }

    nonisolated private static func cacheName(_ name: String, _ tone: BrewArtworkTone) -> String {
        "painting:" + name + ":" + tone.rawValue
    }

    nonisolated private static func nativeLength(_ name: String) -> Int? {
        BrewArtworkSource.pixelSize(named: name).map { Int(max($0.width, $0.height)) }
    }
}

struct BrewCachedArtwork<Content: View>: View {
    var name: String
    var request: Int
    var native: Int?
    var pinned: BrewDecodedArtwork? = nil
    var build: @Sendable (Int) -> NSImage?
    @ViewBuilder var content: (NSImage) -> Content
    @State private var loaded: BrewDecodedArtwork?
    @State private var loadedName: String?

    var body: some View {
        let shown = BrewArtworkCache.preferred([pinned, BrewArtworkCache.cached(name, atLeast: request, native: native),
            loadedName == name ? loaded : nil], request: request)
        ZStack(alignment: .topLeading) {
            Color.clear
            if let shown { content(shown.image) }
        }.task(id: name + ":" + String(request)) {
            guard request > 0 else { return }
            if let shown, shown.pixelSize >= request { loaded = shown; loadedName = name; return }
            let name = name, request = request, native = native, build = build
            guard let value = await BrewArtworkQueue.run({ BrewArtworkCache.artwork(name, pixelSize: request, native: native, build: build) }),
                  !Task.isCancelled else { return }
            loaded = value; loadedName = name
        }
    }
}

private struct BrewPreparedArtworkKey: EnvironmentKey {
    static let defaultValue = BrewPreparedArtwork()
}

extension EnvironmentValues {
    var brewPreparedArtwork: BrewPreparedArtwork {
        get { self[BrewPreparedArtworkKey.self] }
        set { self[BrewPreparedArtworkKey.self] = newValue }
    }
}

private struct BrewArtworkPixelSizeKey: EnvironmentKey {
    static let defaultValue = 3072
}

extension EnvironmentValues {
    var brewArtworkPixelSize: Int {
        get { self[BrewArtworkPixelSizeKey.self] }
        set { self[BrewArtworkPixelSizeKey.self] = newValue }
    }
}

private enum BrewPersianArtwork {
    static let outline = image("PersianBoteh-Original", ext: "svg")
    static let mask = image("PersianBoteh-Mask", ext: "svg")
    static var native: CGSize? { BrewArtworkSource.pixelSize(named: "PersianFloral") }
    static var nativeLength: Int? { native.map { Int(max($0.width, $0.height)) } }

    static func prepare() {
        let scale = BrewArtworkResolution.displayScale
        _ = BrewArtworkCache.artwork(frameName(.original), pixelSize: frameRequest(BrewArtworkResolution.panelViewport, scale: scale),
            native: nativeLength) { frame(reading: false, pixelSize: $0) }
        _ = BrewArtworkCache.artwork(frameName(.darkReading), pixelSize: frameRequest(BrewArtworkResolution.windowViewport, scale: scale),
            native: nativeLength) { frame(reading: true, pixelSize: $0) }
        _ = BrewArtworkCache.artwork("persian:flowers", pixelSize: flowersRequest(scale: scale), native: nativeLength) { flowers(pixelSize: $0) }
    }

    static func frameName(_ tone: BrewArtworkTone) -> String {
        tone == .original ? "persian:frame:original" : "persian:frame:reading"
    }

    static func frameRequest(_ viewport: CGSize, scale: CGFloat) -> Int {
        guard let native, let nativeLength, viewport.width > 0, viewport.height > 0 else { return 0 }
        let needed = BrewArtworkResolution.pixels(max(viewport.width / native.width, viewport.height / native.height) * CGFloat(nativeLength), scale: scale)
        return BrewArtworkCache.normalized(min(nativeLength, needed), native: nativeLength)
    }

    static func flowersRequest(scale: CGFloat) -> Int {
        guard let native, let nativeLength else { return 0 }
        let needed = BrewArtworkResolution.pixels(max(native.width, native.height) * 0.30, scale: scale)
        return BrewArtworkCache.normalized(min(nativeLength, needed), native: nativeLength)
    }

    static func frame(reading: Bool, pixelSize: Int) -> NSImage? {
        guard let decoded = BrewArtworkSource.decode(named: "PersianFloral", pixelSize: pixelSize) else { return nil }
        let image = reading ? BrewArtworkTone.darkReading.apply(to: decoded) : decoded
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    static func flowers(pixelSize: Int) -> NSImage? {
        guard let native,
              let decoded = BrewArtworkSource.decode(named: "PersianFloral", pixelSize: pixelSize),
              let band = decoded.cropping(to: bandRect(in: CGSize(width: decoded.width, height: decoded.height))),
              let context = CGContext(data: nil, width: band.width, height: band.height, bitsPerComponent: band.bitsPerComponent,
                bytesPerRow: 0, space: band.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: band.bitmapInfo.rawValue)
                ?? CGContext(data: nil, width: band.width, height: band.height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(band, in: CGRect(x: 0, y: 0, width: band.width, height: band.height))
        guard let copy = context.makeImage() else { return nil }
        return NSImage(cgImage: copy, size: bandRect(in: native).size)
    }

    private static func bandRect(in size: CGSize) -> CGRect {
        CGRect(x: Double(size.width) * 0.2667, y: Double(size.height) * 0.0077,
            width: Double(size.width) * 0.232, height: Double(size.height) * 0.073).integral
    }

    private static func image(_ name: String, ext: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap(NSImage.init(contentsOf:))
    }

    private final class Raster {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private static let rasters: NSCache<NSString, Raster> = {
        let cache = NSCache<NSString, Raster>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    static func raster(_ image: NSImage?, name: String, size: CGSize, scale: CGFloat) -> CGImage? {
        guard let image, size.width > 0, size.height > 0, scale > 0 else { return nil }
        let width = Int((size.width * scale).rounded(.up)), height = Int((size.height * scale).rounded(.up))
        let key = name + ":" + String(width) + "x" + String(height)
        if let cached = rasters.object(forKey: key as NSString) { return cached.image }
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        guard let raster = context.makeImage() else { return nil }
        rasters.setObject(Raster(raster), forKey: key as NSString, cost: raster.bytesPerRow * raster.height)
        return raster
    }
}

struct BrewPersianPatternScene: View {
    var panel = true
    var tone = BrewArtworkTone.original
    @Environment(\.displayScale) private var displayScale
    nonisolated static func prepareArtwork() { BrewPersianArtwork.prepare() }

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width, h = geometry.size.height
            let reading = tone != .original
            ZStack {
                LinearGradient(colors: [Color(red: 0.035, green: 0.12, blue: 0.22),
                    Color(red: 0.055, green: 0.19, blue: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
                BrewCachedArtwork(name: "persian:flowers", request: BrewPersianArtwork.flowersRequest(scale: displayScale),
                    native: BrewPersianArtwork.nativeLength, build: { BrewPersianArtwork.flowers(pixelSize: $0) }) { flowers in
                    Rectangle().fill(ImagePaint(image: Image(nsImage: flowers), scale: 0.30)).opacity(0.018)
                    motifs(flowers: flowers, size: geometry.size)
                }
                BrewCachedArtwork(name: BrewPersianArtwork.frameName(tone), request: BrewPersianArtwork.frameRequest(geometry.size, scale: displayScale),
                    native: BrewPersianArtwork.nativeLength, build: { BrewPersianArtwork.frame(reading: reading, pixelSize: $0) }) { frame in
                    Image(nsImage: frame).resizable().interpolation(.high).opacity(0.52)
                }
            }.frame(width: w, height: h).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func motifs(flowers: NSImage, size: CGSize) -> some View {
        let pitch: CGFloat = panel ? 120 : 144
        let width: CGFloat = panel ? 42 : 48
        let motif = CGRect(x: -max(1, width) / 2, y: -max(1, width * 96.211044 / 77.326958) / 2,
            width: max(1, width), height: max(1, width * 96.211044 / 77.326958))
        let scale = displayScale
        let mask = BrewPersianArtwork.mask, outline = BrewPersianArtwork.outline
        let maskFrame = Self.fitted(mask?.size ?? motif.size, in: motif), outlineFrame = Self.fitted(outline?.size ?? motif.size, in: motif)
        let maskRaster = BrewPersianArtwork.raster(mask, name: "mask", size: maskFrame.size, scale: scale)
        let outlineRaster = BrewPersianArtwork.raster(outline, name: "outline", size: outlineFrame.size, scale: scale)
        return Canvas { context, _ in
            guard let maskRaster, let outlineRaster else { return }
            let resolvedMask = context.resolve(Image(decorative: maskRaster, scale: scale).resizable())
            var resolvedOutline = context.resolve(Image(decorative: outlineRaster, scale: scale).resizable().renderingMode(.template))
            resolvedOutline.shading = .color(Color(red: 0.88, green: 0.76, blue: 0.46))
            for row in 0 ..< max(1, Int(ceil(size.height / pitch))) {
                for column in 0 ..< max(1, Int(ceil(size.width / pitch))) {
                    var layer = context
                    layer.translateBy(x: (CGFloat(column) + (row.isMultiple(of: 2) ? 0.45 : 0.95)) * pitch, y: (CGFloat(row) + 0.5) * pitch)
                    if !column.isMultiple(of: 2) { layer.scaleBy(x: -1, y: 1) }
                    layer.opacity = 0.14
                    layer.drawLayer { fill in
                        fill.clipToLayer { $0.draw(resolvedMask, in: maskFrame) }
                        fill.fill(Path(motif), with: .color(Color(red: 0.12, green: 0.39, blue: 0.43)))
                        fill.opacity = 0.7
                        fill.fill(Path(motif), with: .tiledImage(Image(nsImage: flowers), origin: motif.origin, scale: width / flowers.size.width / 1.5))
                    }
                    layer.draw(resolvedOutline, in: outlineFrame)
                }
            }
        }
    }

    private static func fitted(_ size: CGSize, in rect: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return rect }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: rect.midX - fitted.width / 2, y: rect.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
    }
}
