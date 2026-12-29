import AppKit
import ImageIO

final class BrewDecodedArtwork: @unchecked Sendable {
    let image: NSImage
    let pixelSize: Int

    init(image: NSImage, pixelSize: Int) {
        self.image = image
        self.pixelSize = pixelSize
    }
}

enum BrewArtworkCache {
    static let steps = [256, 512, 768, 1024, 1280, 1536, 2048, 2560, 3072, 3840]
    private static let images: NSCache<NSString, BrewDecodedArtwork> = {
        let cache = NSCache<NSString, BrewDecodedArtwork>()
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    static func clearDecodedImages() { images.removeAllObjects() }

    static func normalized(_ pixelSize: Int, native: Int?) -> Int {
        let step = steps.first { $0 >= pixelSize } ?? pixelSize
        guard let native, native > 0 else { return step }
        return min(step, native)
    }

    static func cached(_ name: String, atLeast pixelSize: Int, native: Int?) -> BrewDecodedArtwork? {
        let sizes = Set(steps.map { normalized($0, native: native) } + (native.map { [$0] } ?? []))
        return preferred(sizes.map { images.object(forKey: key(name, $0)) }, request: pixelSize)
    }

    static func artwork(_ name: String, pixelSize: Int, native: Int?, build: (Int) -> NSImage?) -> BrewDecodedArtwork? {
        let size = normalized(pixelSize, native: native)
        if let value = images.object(forKey: key(name, size)) { return value }
        if size >= 1024, let larger = cached(name, atLeast: size, native: native), larger.pixelSize >= size {
            return larger
        }
        guard let image = autoreleasepool(invoking: { build(size) }) else { return nil }
        let value = BrewDecodedArtwork(image: image, pixelSize: size)
        let cost = image.cgImage(forProposedRect: nil, context: nil, hints: nil).map { $0.bytesPerRow * $0.height } ?? 0
        for previous in steps where previous >= 1024 && previous < size {
            images.removeObject(forKey: key(name, previous))
        }
        images.setObject(value, forKey: key(name, size), cost: cost)
        return value
    }

    static func preferred(_ candidates: [BrewDecodedArtwork?], request: Int) -> BrewDecodedArtwork? {
        let available = candidates.compactMap { $0 }
        return available.filter { $0.pixelSize >= request }.min { $0.pixelSize < $1.pixelSize }
            ?? available.max { $0.pixelSize < $1.pixelSize }
    }

    private static func key(_ name: String, _ size: Int) -> NSString {
        (name + ":" + String(size)) as NSString
    }
}

enum BrewArtworkResolution {
    static func pixelSize(image: CGSize, viewport: CGSize, crop: BackgroundCrop = BackgroundCrop(), zoom: CGFloat = 1,
                          scale: CGFloat, limit: Int) -> Int {
        let frame = crop.imageFrame(image: image, viewport: viewport)
        guard frame.width > 0, frame.height > 0, scale.isFinite, zoom.isFinite else { return 0 }
        let needed = Double(pixels(max(frame.width, frame.height) * zoom, scale: scale))
        return BrewArtworkCache.normalized(Int(min(Double(limit), needed)), native: Int(max(image.width, image.height)))
    }

    static func pixels(_ points: CGFloat, scale: CGFloat) -> Int {
        Int((points * max(1, scale) * oversampling).rounded(.up))
    }

    static let oversampling: CGFloat = 1

    static var displayScale: CGFloat { displays.scale }
    static var windowViewport: CGSize { displays.size }
    static let panelViewport = CGSize(width: 430, height: 800)
    static let helpViewport = CGSize(width: 360, height: 300)

    private static var displays: (size: CGSize, scale: CGFloat) {
        var identifiers = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &identifiers, &count) == .success, count > 0 else {
            return (CGSize(width: 1728, height: 1117), 2)
        }
        var size = CGSize.zero, scale: CGFloat = 1
        for identifier in identifiers.prefix(Int(count)) {
            let bounds = CGDisplayBounds(identifier).size
            size = CGSize(width: max(size.width, bounds.width), height: max(size.height, bounds.height))
            if let mode = CGDisplayCopyDisplayMode(identifier), mode.width > 0 {
                scale = max(scale, CGFloat(mode.pixelWidth) / CGFloat(mode.width))
            }
        }
        return (size, scale)
    }
}

enum BrewArtworkSource {
    private static let lock = NSLock()
    private static var sizes: [String: CGSize] = [:]
    private static var registered: [String: (owner: String, url: URL)] = [:]

    private static let extensions = ["webp", "jpg", "png", "jpeg"]

    static func url(named name: String) -> URL? {
        if let file = lock.withLock({ registered[name]?.url }) { return file }
        return bundleURL(named: name)
    }

    static func register(_ files: [String: URL], owner: String) throws {
        try lock.withLock {
            for name in files.keys {
                let current = registered[name]?.owner
                if (current != nil && current != owner) || (current == nil && bundleURL(named: name) != nil) {
                    throw BrewSkinManifestError.resourceConflict(name)
                }
            }
            for (name, url) in files {
                registered[name] = (owner, url)
                sizes[name] = nil
            }
        }
    }

    static func unregister(owner: String) {
        lock.withLock {
            for (name, file) in registered where file.owner == owner {
                registered[name] = nil
                sizes[name] = nil
            }
        }
    }

    private static func bundleURL(named name: String) -> URL? {
        extensions.lazy.compactMap { Bundle.main.url(forResource: name, withExtension: $0) }.first
    }

    static func pixelSize(named name: String) -> CGSize? {
        lock.lock()
        if let size = sizes[name] { lock.unlock(); return size }
        lock.unlock()
        guard let url = url(named: name),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let rotated = ((properties[kCGImagePropertyOrientation] as? Int) ?? 1) >= 5
        let size = rotated ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        lock.lock(); sizes[name] = size; lock.unlock()
        return size
    }

    static func decode(named name: String, pixelSize: Int) -> CGImage? {
        guard let url = url(named: name),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary)
    }
}

enum BrewArtworkQueue {
    private final class Cancellation: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
        func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    }

    private static let queue = DispatchQueue(label: "app.dayperk.artwork", qos: .userInitiated, autoreleaseFrequency: .workItem)

    static func run<Value>(_ work: @escaping @Sendable () -> Value?) async -> Value? {
        let cancellation = Cancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                queue.async { continuation.resume(returning: cancellation.isCancelled ? nil : work()) }
            }
        } onCancel: { cancellation.cancel() }
    }
}

enum BrewStyleArtworkPreparation {
    static func prepareThumbnails() {
        for style in BrewVisualStyle.presets {
            guard let names = style.skin.collectionPaintings else { continue }
            _ = BrewCollectionPainting.painting(named: names.panel, tone: .original, pixelSize: 512)
        }
    }

    static func prepare(_ style: BrewVisualStyle, windowPixelSize: Int = 3072, panelPixelSize: Int = 3072) {
        _ = preparedPaintings(style, windowPixelSize: windowPixelSize, panelPixelSize: panelPixelSize)
        for (name, tone) in helpPaintings(for: style) {
            _ = painting(name, tone: tone, viewport: BrewArtworkResolution.helpViewport, limit: 3072)
        }
    }

    static func preparedPaintings(_ style: BrewVisualStyle, windowPixelSize: Int = 3072, panelPixelSize: Int = 3072) -> [String: NSImage] {
        BrewMaterialTexture.prepare(style)
        let skin = style.skin
        if skin.prepareProceduralArtwork() { return [:] }
        guard let names = skin.collectionPaintings else { return [:] }
        let tone: BrewArtworkTone = skin.keepsOriginalWindowTone ? .original : style.palette().isDark ? .darkReading : .lightReading
        var images: [String: NSImage] = [:]
        if let artwork = painting(names.panel, tone: .original, viewport: BrewArtworkResolution.panelViewport, limit: panelPixelSize) {
            images[names.panel + ":original:" + String(artwork.pixelSize)] = artwork.image
        }
        if let artwork = painting(names.window, tone: tone, viewport: BrewArtworkResolution.windowViewport, limit: windowPixelSize) {
            images[names.window + ":" + tone.rawValue + ":" + String(artwork.pixelSize)] = artwork.image
        }
        return images
    }

    private static func painting(_ name: String, tone: BrewArtworkTone, viewport: CGSize, limit: Int) -> BrewDecodedArtwork? {
        guard let native = BrewArtworkSource.pixelSize(named: name) else { return nil }
        let size = BrewArtworkResolution.pixelSize(image: native, viewport: viewport, scale: BrewArtworkResolution.displayScale, limit: limit)
        return BrewCollectionPainting.artwork(named: name, tone: tone, pixelSize: size)
    }

    private static func helpPaintings(for style: BrewVisualStyle) -> [(String, BrewArtworkTone)] {
        let skin = style.skin
        let tone = skin.helpPaintingTone ?? (style.palette().isDark ? .darkHelpReading : .lightHelpReading)
        return skin.helpPaintings.map { ($0, tone) }
    }
}
