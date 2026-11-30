import AppKit
import CoreImage
import ImageIO
import SwiftUI

enum BrewArtworkTone: String {
    case original, lightReading, darkReading, lightHelpReading, darkHelpReading
    private static let context = CIContext(options: [.useSoftwareRenderer: true,
        .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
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
    case sunflowers = "Sunflowers"
}

struct BrewStarryNightScene: View {
    var artwork: PostImpressionistArtwork = .starryNight
    var tone = BrewArtworkTone.original
    var body: some View {
        BrewCollectionPainting(name: artwork.rawValue, tone: tone,
            crop: BackgroundCrop(x: artwork == .starryNight ? 0.80 : 0.5, y: 0.5),
            wash: tone == .darkHelpReading || tone == .lightHelpReading ? .clear
                : artwork == .sunflowers ? Color(red: 1, green: 0.94, blue: 0.68).opacity(0.07)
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
    @State private var loaded: (key: String, image: NSImage)?
    private static let paintings: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()
    static func painting(named name: String, tone: BrewArtworkTone, pixelSize: Int = 3072) -> NSImage? {
        let key = (name + ":" + tone.rawValue + ":" + String(pixelSize)) as NSString
        if let image = paintings.object(forKey: key) { return image }
        guard let url = ["jpg", "png"].compactMap({ Bundle.main.url(forResource: name, withExtension: $0) }).first,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),

              let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixelSize,
                kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary) else { return nil }
        let rendered = tone.apply(to: decoded)
        let image = NSImage(cgImage: rendered, size: NSSize(width: rendered.width, height: rendered.height))
        paintings.setObject(image, forKey: key, cost: rendered.bytesPerRow * rendered.height)
        return image
    }
    var body: some View {
        let key = name + ":" + tone.rawValue + ":" + String(pixelSize)
        let image = loaded?.key == key ? loaded?.image : Self.paintings.object(forKey: key as NSString)
        return GeometryReader { _ in
            if let image {
                CroppedBackgroundImage(image: image, crop: crop).scaleEffect(zoom)
                wash
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
            .task(id: key) {
                if let cached = Self.paintings.object(forKey: key as NSString) { loaded = (key, cached); return }
                let image = await Task.detached(priority: .userInitiated) {
                    Self.painting(named: name, tone: tone, pixelSize: pixelSize)
                }.value
                guard !Task.isCancelled, let image else { return }
                loaded = (key, image)
            }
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

struct BrewPersianPatternScene: View {
    var panel = true
    var tone = BrewArtworkTone.original
    private static let frame = image("PersianFloral", ext: "png")
    private static let readingFrame: NSImage? = {
        guard let source = frame?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let adjusted = BrewArtworkTone.darkReading.apply(to: source)
        return NSImage(cgImage: adjusted, size: NSSize(width: adjusted.width, height: adjusted.height))
    }()
    private static let outline = image("PersianBoteh-Original", ext: "svg")
    private static let mask = image("PersianBoteh-Mask", ext: "svg")
    private static let flowers: NSImage? = {
        guard let original = frame?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let band = original.cropping(to: CGRect(x: Double(original.width) * 0.2667,
                y: Double(original.height) * 0.0077, width: Double(original.width) * 0.232,
                height: Double(original.height) * 0.073).integral) else { return nil }
        return NSImage(cgImage: band, size: NSSize(width: band.width, height: band.height))
    }()

    static func prepareArtwork() {
        _ = frame; _ = readingFrame; _ = outline; _ = mask; _ = flowers
    }

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width, h = geometry.size.height
            ZStack {
                LinearGradient(colors: [Color(red: 0.035, green: 0.12, blue: 0.22),
                    Color(red: 0.055, green: 0.19, blue: 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
                if let flowers = Self.flowers {
                    Rectangle().fill(ImagePaint(image: Image(nsImage: flowers), scale: 0.30)).opacity(0.018)
                }
                let pitch: CGFloat = panel ? 120 : 144
                ForEach(0 ..< max(1, Int(ceil(h / pitch))), id: \.self) { row in
                    ForEach(0 ..< max(1, Int(ceil(w / pitch))), id: \.self) { column in
                        motif(width: panel ? 42 : 48, opacity: 0.14)
                            .scaleEffect(x: column.isMultiple(of: 2) ? 1 : -1, y: 1)
                            .position(x: (CGFloat(column) + (row.isMultiple(of: 2) ? 0.45 : 0.95)) * pitch,
                                      y: (CGFloat(row) + 0.5) * pitch)
                    }
                }
                if let frame = tone == .original ? Self.frame : Self.readingFrame { Image(nsImage: frame).resizable().interpolation(.high).opacity(0.52) }
            }.frame(width: w, height: h).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func motif(width: CGFloat, opacity: Double) -> some View {
        ZStack {
            if let mask = Self.mask {
                ZStack {
                    Color(red: 0.12, green: 0.39, blue: 0.43)
                    if let flowers = Self.flowers {
                        Rectangle().fill(ImagePaint(image: Image(nsImage: flowers), scale: width / flowers.size.width / 1.5)).opacity(0.7)
                    }
                }.mask(Image(nsImage: mask).resizable().scaledToFit())
            }
            if let outline = Self.outline {
                Image(nsImage: outline).resizable().renderingMode(.template).scaledToFit()
                    .foregroundStyle(Color(red: 0.88, green: 0.76, blue: 0.46))
            }
        }.frame(width: max(1, width), height: max(1, width * 96.211044 / 77.326958)).opacity(opacity)
    }

    private static func image(_ name: String, ext: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: ext).flatMap(NSImage.init(contentsOf:))
    }
}
