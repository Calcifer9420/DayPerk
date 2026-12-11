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

private enum BrewInkArtwork {
    static let preparation = BrewArtworkPreparation()
    static let mountain = artwork(named: "InkAutumnMountains",
        painting: CGRect(x: 0.17, y: 0.25, width: 0.67, height: 0.70), paperWhite: 0.78)
    static let river = artwork(named: "InkRiverLandscape",
        painting: CGRect(x: 0, y: 0, width: 1, height: 1), paperWhite: 0.86)
    static let pond = artwork(named: "InkFishShrimp",
        painting: CGRect(x: 0.3875, y: 0.1491002571, width: 0.2625, height: 0.6992287918), paperWhite: 0.84, inkRange: 0.28)
    static let fish = artwork(named: "InkFishWater",
        painting: CGRect(x: 0.01, y: 0.15, width: 0.84, height: 0.72), paperWhite: 0.67)

    static func prepare() {
        preparation.prepare { _ = mountain; _ = river; _ = pond; _ = fish }
    }

    private static func artwork(named name: String, painting: CGRect, paperWhite: Double, inkRange: Double = 0.61) -> NSImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),

              let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 3840,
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
    @State private var artworkReady = false
    nonisolated static func prepareArtwork() { BrewInkArtwork.prepare() }

    var body: some View {
        GeometryReader { geometry in
            if artworkReady || BrewInkArtwork.preparation.isReady,
               let image = mountainScene ? BrewInkArtwork.mountain : secondaryLevel == 1 ? BrewInkArtwork.river : secondaryLevel > 1 ? BrewInkArtwork.fish : BrewInkArtwork.pond,
               geometry.size.width > 0, geometry.size.height > 0 {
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
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
            .task {
                if !BrewInkArtwork.preparation.isReady {
                    await Task.detached(priority: .userInitiated) { Self.prepareArtwork() }.value
                }
                await MainActor.run { if !Task.isCancelled { artworkReady = true } }
            }
    }
}
