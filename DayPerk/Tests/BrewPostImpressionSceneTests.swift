import AppKit
import CryptoKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewPostImpressionSceneTests {
    @Test func risingSunAndSettingMoonAreOccludedByOpaqueForegroundClouds() throws {
        for (phase, name) in [(0.25, "PostImpressionSun"), (0.5, "PostImpressionSun"), (0.5, "PostImpressionMoon"), (0.75, "PostImpressionMoon")] {
            let scene = BrewPostImpressionScene(progress: phase)
            #expect(scene.sunOpacity == 1 && scene.moonOpacity == 1)
            let actual = try bitmap(BrewArtisticToggle(style: .postImpressionism, progress: phase, palette: BrewVisualStyle.postImpressionism.palette(), hovered: false, enabled: true))
            let foreground = try bitmap(Canvas { context, _ in
                context.addFilter(.colorMultiply(scene.cloudTint))
                context.addFilter(.brightness(scene.cloudBrightness))
                context.draw(Image("PostImpressionCloud").interpolation(.high), in: scene.cloudFrame)
            }.frame(width: 44, height: 24))
            let artwork = try #require(NSImage(named: name)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
            let celestial = NSBitmapImageRep(cgImage: artwork)
            let frame = name == "PostImpressionSun" ? scene.sunFrame : scene.moonFrame
            var covered = 0, visible = 0, largestCompositingExcess = 0.0
            for y in 0 ..< actual.pixelsHigh {
                for x in 0 ..< actual.pixelsWide {
                    let point = CGPoint(x: (Double(x) + 0.5) / 4, y: (Double(y) + 0.5) / 4)
                    guard frame.contains(point) else { continue }
                    let sx = min(celestial.pixelsWide - 1, Int((point.x - frame.minX) / frame.width * Double(celestial.pixelsWide)))
                    let sy = min(celestial.pixelsHigh - 1, Int((point.y - frame.minY) / frame.height * Double(celestial.pixelsHigh)))
                    guard try #require(celestial.colorAt(x: sx, y: sy)).alphaComponent > 0.95 else { continue }
                    let front = try #require(foreground.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    if front.alphaComponent > 0.97 {
                        let result = try #require(actual.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        for (before, after) in [(front.redComponent, result.redComponent), (front.greenComponent, result.greenComponent), (front.blueComponent, result.blueComponent)] {
                            let alpha = front.alphaComponent
                            let lower = min(alpha * before, encoded(alpha * linear(before)))
                            let upper = max(alpha * before + 1 - alpha, encoded(alpha * linear(before) + 1 - alpha))
                            largestCompositingExcess = max(largestCompositingExcess, lower - after, after - upper)
                        }
                        covered += 1
                    } else if front.alphaComponent < 0.01 { visible += 1 }
                }
            }
            #expect(covered > 10)
            #expect(visible > 20)
            #expect(largestCompositingExcess < 0.01)
        }
    }

    @Test func oneProgressKeepsForwardReverseAndAnimationDisabledFramesDeterministic() throws {
        var frames: [NSBitmapImageRep] = []
        var signatures = Set<Data>()
        for step in 0 ... 32 {
            let phase = Double(step) / 32
            let image = try bitmap(BrewToggleIndicator(progress: phase, style: .postImpressionism, palette: BrewVisualStyle.postImpressionism.palette()))
            #expect(image.pixelsWide == 176 && image.pixelsHigh == 96)
            for (x, y) in [(0, 0), (175, 0), (0, 95), (175, 95)] {
                #expect(try #require(image.colorAt(x: x, y: y)).alphaComponent < 0.01)
            }
            frames.append(image)
            signatures.insert(try digest(image))
        }
        #expect(signatures.count == 33)
        for step in stride(from: 32, through: 0, by: -1) {
            let image = try bitmap(BrewToggleIndicator(progress: Double(step) / 32, style: .postImpressionism, palette: BrewVisualStyle.postImpressionism.palette())
                .transaction { $0.animation = nil; $0.disablesAnimations = true })
            var difference = 0.0
            for y in 0 ..< image.pixelsHigh {
                for x in 0 ..< image.pixelsWide {
                    let before = try #require(frames[step].colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    let after = try #require(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    difference += abs(before.redComponent - after.redComponent) + abs(before.greenComponent - after.greenComponent) + abs(before.blueComponent - after.blueComponent) + abs(before.alphaComponent - after.alphaComponent)
                }
            }
            difference /= Double(image.pixelsWide * image.pixelsHigh * 4)
            #expect(difference < 0.005)
        }
    }

    @Test func nativeCloudDepthFramesShowActualSizeInBothDirections() async throws {
        let gallery = VStack(spacing: 12) {
            ForEach(0 ..< 2) { row in
                HStack(spacing: 12) {
                    Text(row == 0 ? "关闭 → 开启" : "开启 → 关闭").font(.system(size: 12)).frame(width: 82, alignment: .leading)
                    ForEach(0 ..< 9) { column in
                        BrewToggleIndicator(progress: Double(row == 0 ? column : 8 - column) / 8, style: .postImpressionism, palette: BrewVisualStyle.postImpressionism.palette())
                    }
                }.padding(12).background(BrewVisualStyle.postImpressionism.palette().canvas)
                    .foregroundStyle(BrewVisualStyle.postImpressionism.palette().color)
            }
        }.padding(12).frame(width: 620, height: 160).background(.white)
        let host = NSHostingView(rootView: gallery)
        host.sizingOptions = []; host.wantsLayer = true
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 620, height: 160), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkPostCloudDepthReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for scale in [1, 4] {
            let context = try #require(CGContext(data: nil, width: 620 * scale, height: 160 * scale, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.translateBy(x: 0, y: CGFloat(160 * scale)); context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
            try #require(host.layer).render(in: context)
            let image = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
            try #require(image.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("post-cloud-depth-\(scale)x.png"))
        }
        print("云前景遮挡相位：" + directory.path)
    }

    private func bitmap(_ view: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 4; renderer.isOpaque = false
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    private func digest(_ image: NSBitmapImageRep) throws -> Data {
        Data(SHA256.hash(data: try #require(image.representation(using: .png, properties: [:]))))
    }

    private func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
    private func encoded(_ value: Double) -> Double { value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055 }
}
