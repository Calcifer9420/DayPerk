import AppKit
import ImageIO
import SwiftUI

enum BrewInkPigment {
    static func colors(paperWhite: Double, inkRange: Double) -> [SIMD4<UInt8>] {
        (0 ... 255).map { red in
            let density = pow(min(1, max(0, (paperWhite - Double(red) / 255) / inkRange)), 0.92)
            return SIMD4(UInt8(30 * density), UInt8(34 * density), UInt8(32 * density), UInt8(255 * density))
        }
    }
}

private enum BrewInkArtwork: String {
    case mountain = "InkAutumnMountains"
    case river = "InkRiverLandscape"
    case pond = "InkFishShrimp"
    case fish = "InkFishWater"

    var painting: CGRect {
        switch self {
        case .mountain: CGRect(x: 0.17, y: 0.25, width: 0.67, height: 0.70)
        case .river: CGRect(x: 0, y: 0, width: 1, height: 1)
        case .pond: CGRect(x: 0.3875, y: 0.1491002571, width: 0.2625, height: 0.6992287918)
        case .fish: CGRect(x: 0.01, y: 0.15, width: 0.84, height: 0.72)
        }
    }

    var paperWhite: Double {
        switch self {
        case .mountain: 0.78
        case .river: 0.86
        case .pond: 0.84
        case .fish: 0.67
        }
    }

    var inkRange: Double { self == .pond ? 0.28 : 0.61 }
    var cacheName: String { "ink:" + rawValue }
    var native: CGSize? { BrewArtworkSource.pixelSize(named: rawValue, extensions: ["heic"]) }
    var nativeLength: Int? { native.map { Int(min(3840, max($0.width, $0.height))) } }

    static func prepare() {
        let scale = BrewArtworkResolution.displayScale
        for (artwork, viewport) in [(Self.pond, BrewArtworkResolution.panelViewport), (.mountain, BrewArtworkResolution.windowViewport),
                                    (.river, BrewArtworkResolution.helpViewport), (.fish, BrewArtworkResolution.helpViewport)] {
            _ = BrewArtworkCache.artwork(artwork.cacheName, pixelSize: artwork.request(viewport: viewport, scale: scale),
                native: artwork.nativeLength) { artwork.image(pixelSize: $0) }
        }
    }

    func request(viewport: CGSize, scale: CGFloat) -> Int {
        guard let native, let nativeLength, viewport.width > 0, viewport.height > 0 else { return 0 }
        let cropped = CGSize(width: native.width * painting.width, height: native.height * painting.height)
        let frame = BackgroundCrop().imageFrame(image: cropped, viewport: viewport)
        let needed = BrewArtworkResolution.pixels(max(frame.width, frame.height) / max(cropped.width, cropped.height) * max(native.width, native.height), scale: scale)
        return BrewArtworkCache.normalized(min(nativeLength, needed), native: nativeLength)
    }

    func image(pixelSize: Int) -> NSImage? {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "heic"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),

              let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixelSize,
              ] as CFDictionary),
              let image = decoded.cropping(to: CGRect(x: painting.minX * CGFloat(decoded.width),
                y: painting.minY * CGFloat(decoded.height), width: painting.width * CGFloat(decoded.width),
                height: painting.height * CGFloat(decoded.height)).integral),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let colors = BrewInkPigment.colors(paperWhite: paperWhite, inkRange: inkRange)
        for i in stride(from: 0, to: image.width * image.height * 4, by: 4) {
            let color = colors[Int(pixels[i])]
            pixels[i] = color.x; pixels[i + 1] = color.y; pixels[i + 2] = color.z; pixels[i + 3] = color.w
        }
        guard let result = context.makeImage() else { return nil }
        return NSImage(cgImage: result, size: NSSize(width: result.width, height: result.height))
    }
}

struct BrewInkScene: View {
    var inkOpacity: Double = 0.56
    var mountainScene = false
    var secondaryLevel = 0
    @Environment(\.displayScale) private var displayScale
    nonisolated static func prepareArtwork() { BrewInkArtwork.prepare() }

    var body: some View {
        GeometryReader { geometry in
            let artwork: BrewInkArtwork = mountainScene ? .mountain : secondaryLevel == 1 ? .river : secondaryLevel > 1 ? .fish : .pond
            if geometry.size.width > 0, geometry.size.height > 0 {
                BrewCachedArtwork(name: artwork.cacheName, request: artwork.request(viewport: geometry.size, scale: displayScale),
                    native: artwork.nativeLength, build: { artwork.image(pixelSize: $0) }) { image in
                    Group {
                        if secondaryLevel == 1 {
                            CroppedBackgroundImage(image: image, crop: BackgroundCrop(x: 0.52, y: 0.50))
                        } else if !mountainScene && secondaryLevel == 0 {
                            CroppedBackgroundImage(image: image, crop: BackgroundCrop())
                        } else if !mountainScene {
                            CroppedBackgroundImage(image: image, crop: BackgroundCrop(x: 0.56, y: 0.28))
                        } else {
                            CroppedBackgroundImage(image: image, crop: BackgroundCrop(x: 0.5, y: 0.54))
                        }
                    }.opacity(min(1, max(0, inkOpacity)))
                }
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}
