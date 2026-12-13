import AppKit
import CryptoKit
import QuartzCore
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewToggleStyleTests {
    @Test func cyberpunkDecorationPathsNeverIntersectTheActualMovingThumb() {
        let track = BrewContour(style: .cyberpunk, radius: 12).path(in: CGRect(x: 0, y: 0, width: 44, height: 24))
        let feedback = Path(track.cgPath.copy(strokingWithWidth: 1.4, lineCap: .butt, lineJoin: .miter, miterLimit: 10))
        let decorations = [BrewCyberToggleGeometry.cyanLine, BrewCyberToggleGeometry.pinkLine]
            .map { Path($0.cgPath.copy(strokingWithWidth: BrewCyberToggleGeometry.decorationStroke.lineWidth,
                lineCap: .round, lineJoin: .round, miterLimit: 10)) }
        for decoration in decorations {
            #expect(!decoration.isEmpty)
            #expect(decoration.subtracting(track).cgPath.isEmpty)
        }
        for step in 0 ... 100 {
            let frame = BrewCyberToggleGeometry.thumbFrame(progress: Double(step) / 100)
            let thumb = BrewContour(style: .cyberpunk, radius: 10).path(in: frame)
            let clearance = Path(thumb.cgPath.copy(strokingWithWidth: 1, lineCap: .butt, lineJoin: .miter, miterLimit: 10))
            #expect(frame.width == 18 && frame.height == 14)
            #expect(thumb.intersection(feedback).cgPath.isEmpty)
            for decoration in decorations {
                #expect(thumb.intersection(decoration).cgPath.isEmpty)
                #expect(clearance.intersection(decoration).cgPath.isEmpty)
            }
        }
    }

    @Test func cyberpunkBothDecorationColorsRemainVisibleAtEveryRenderedPhase() throws {
        let palette = BrewVisualStyle.cyberpunk.palette()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("BrewToggleReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for phase in [0.0, 0.125, 0.25, 0.5, 0.75, 0.875, 1.0] {
            for hovered in [false, true] {
                let content = BrewToggleIndicator(progress: phase, style: .cyberpunk, palette: palette, hovered: hovered)
                    .background(palette.canvas).environment(\.colorScheme, palette.scheme)
                let renderer = ImageRenderer(content: content)
                renderer.scale = 4; renderer.isOpaque = true
                let image = try #require(renderer.cgImage)
                #expect(image.width == 176 && image.height == 96)
                let bitmap = NSBitmapImageRep(cgImage: image)
                for (line, expected, minimum) in [(BrewCyberToggleGeometry.cyanLine, palette.nsColor, 20),
                    (BrewCyberToggleGeometry.pinkLine, palette.secondaryNSColor, 4)] {
                    let mask = Path(line.cgPath.copy(strokingWithWidth: BrewCyberToggleGeometry.decorationStroke.lineWidth,
                        lineCap: .round, lineJoin: .round, miterLimit: 10)).applying(CGAffineTransform(scaleX: 4, y: 4))
                    let expected = try #require(expected.usingColorSpace(.sRGB))
                    var matching = 0, low = 1.0, high = 0.0
                    for y in 0 ..< image.height {
                        for x in 0 ..< image.width where mask.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)) {
                            let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                            if abs(color.redComponent - expected.redComponent) < 0.2,
                               abs(color.greenComponent - expected.greenComponent) < 0.2,
                               abs(color.blueComponent - expected.blueComponent) < 0.2 { matching += 1 }
                            let brightness = Double(max(color.redComponent, color.greenComponent, color.blueComponent))
                            low = min(low, brightness); high = max(high, brightness)
                        }
                    }
                    #expect(matching >= minimum, "装饰色不可见：phase=\(phase), hover=\(hovered)")
                    #expect(high - low > 0.2, "装饰与轨道缺少轮廓对比：phase=\(phase), hover=\(hovered)")
                }
                try bitmap.representation(using: .png, properties: [:])?
                    .write(to: directory.appendingPathComponent("cyber-decor-\(phase)-hover-\(hovered).png"))
            }
        }
    }

    @Test func togglePhasesKeepLabelPixelsAndControlBoundsStableAcrossEveryStyle() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("BrewToggleReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let cold = try render(style: .custom, phase: 0, checkbox: false)
        let ready = try render(style: .custom, phase: 0, checkbox: false)
        let textRect = CGRect(x: 0, y: 0, width: 560, height: 96)
        print("同一状态首次与第二次离屏文字是否一致：", try pixels(cold, rect: textRect) == pixels(ready, rect: textRect))
        let phases = [0.0, 0.125, 0.25, 0.5, 0.75, 0.875, 1]
        var results: [[String: String]] = []
        for style in BrewVisualStyle.allCases {
            for checkbox in [false, true] {
                var textSignatures = Set<Data>(), controlSignatures = Set<Data>()
                for (index, phase) in phases.enumerated() {
                    let image = try render(style: style, phase: phase, checkbox: checkbox)
                    #expect(image.width == 720 && image.height == 96)
                    let labelRect = checkbox ? CGRect(x: 50, y: 0, width: 670, height: 96) : CGRect(x: 0, y: 0, width: 560, height: 96)
                    let controlRect = checkbox ? CGRect(x: 0, y: 0, width: 46, height: 96) : CGRect(x: 620, y: 0, width: 100, height: 96)
                    textSignatures.insert(Data(SHA256.hash(data: try pixels(image, rect: labelRect))))
                    controlSignatures.insert(Data(SHA256.hash(data: try pixels(image, rect: controlRect))))
                    if [.custom, .cyberpunk, .ink].contains(style), !checkbox {
                        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                            .write(to: directory.appendingPathComponent("\(style.rawValue)-phase-\(index).png"))
                    }
                }
                #expect(textSignatures.count == 1, "文字发生变化：\(style.rawValue)，checkbox=\(checkbox)")
                #expect(controlSignatures.count >= 5, "控件缺少连续相位：\(style.rawValue)")
                results.append(["style": style.rawValue, "checkbox": String(checkbox),
                    "labelPixelVariants": String(textSignatures.count), "controlPixelVariants": String(controlSignatures.count)])
            }
        }
        try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("pixel-comparison.json"))
        print("开关离屏相位核验：" + directory.path)
    }

    @Test func cyberpunkHoverFeedbackKeepsTheThumbAndLabelPixelsUnchanged() throws {
        for phase in [0.0, 0.5, 1.0] {
            let idle = try render(style: .cyberpunk, phase: phase, checkbox: false)
            let hovered = try render(style: .cyberpunk, phase: phase, checkbox: false, hovered: true)
            let frame = BrewCyberToggleGeometry.thumbFrame(progress: phase).offsetBy(dx: 316, dy: 12)
            let thumbRect = frame.insetBy(dx: 1, dy: 1).applying(CGAffineTransform(scaleX: 2, y: 2))
            let thumbShape = BrewContour(style: .cyberpunk, radius: 10).path(in: frame)
                .applying(CGAffineTransform(scaleX: 2, y: 2))
            let idleThumb = try pixels(idle, rect: thumbRect, inside: thumbShape)
            #expect(!idleThumb.isEmpty)
            #expect(idleThumb == (try pixels(hovered, rect: thumbRect, inside: thumbShape)))
            #expect(try pixels(idle, rect: CGRect(x: 0, y: 0, width: 560, height: 96)) == pixels(hovered, rect: CGRect(x: 0, y: 0, width: 560, height: 96)))
            #expect(try pixels(idle, rect: CGRect(x: 620, y: 0, width: 100, height: 96)) != pixels(hovered, rect: CGRect(x: 620, y: 0, width: 100, height: 96)))
        }
    }

    private func render(style: BrewVisualStyle, phase: Double, checkbox: Bool, hovered: Bool = false) throws -> CGImage {
        let palette = style.palette()
        let content = BrewToggleRow(progress: phase, style: style, palette: palette, checkbox: checkbox, hovered: hovered,
            label: Text("正在工作 · 计费").font(.system(size: 14, weight: .medium, design: style.skin.fontDesign)))
            .frame(width: 360, height: 48, alignment: .leading)
            .background(palette.canvas)
            .environment(\.colorScheme, palette.scheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = true
        let image = try #require(renderer.cgImage)
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        return try #require(NSBitmapImageRep(data: png)?.cgImage)
    }

    private func pixels(_ image: CGImage, rect: CGRect, inside shape: Path? = nil) throws -> Data {
        let bitmap = NSBitmapImageRep(cgImage: image)
        var components = [Int](repeating: 0, count: bitmap.samplesPerPixel)
        var pixels = Data()
        for y in Int(rect.minY) ..< Int(rect.maxY) {
            for x in Int(rect.minX) ..< Int(rect.maxX) {
                if let shape, ![CGPoint(x: x, y: y), CGPoint(x: x + 1, y: y), CGPoint(x: x, y: y + 1), CGPoint(x: x + 1, y: y + 1)].allSatisfy({ shape.contains($0) }) { continue }
                bitmap.getPixel(&components, atX: x, y: y)
                for component in components {
                    var value = UInt32(component).littleEndian
                    withUnsafeBytes(of: &value) { pixels.append(contentsOf: $0) }
                }
            }
        }
        return pixels
    }
}
