import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct OvertimeMultiplierInputTests {
    @Test func editsAllowFiveCharactersAndTwoDecimalsWithoutChangingInvalidPastes() {
        let en = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE")
        for text in ["", "0", "0.", "1.", "0.1", "1.5", "1.25", "99.99", "99999"] {
            #expect(OvertimeRateInput.editedText(text, replacing: "2", locale: en) == text)
        }
        for text in ["1.234", "100000", ".99", "1,5", "1e2", "-1", "+1", " 2", "2 ", "1..", "nine"] {
            #expect(OvertimeRateInput.editedText(text, replacing: "2", locale: en) == "2")
        }
        for text in ["0,", "0,1", "1,5", "1,25", "99,99", "99999"] {
            #expect(OvertimeRateInput.editedText(text, replacing: "2", locale: de) == text)
        }
        for text in [",99", "1,234", "100000", "1.5"] {
            #expect(OvertimeRateInput.editedText(text, replacing: "2", locale: de) == "2")
        }
        for locale in [en, de] {
            let separator = locale.decimalSeparator ?? "."
            for input in ["0" + separator + "1", "1" + separator + "25", "99" + separator + "99", "99999"] {
                let edited = OvertimeRateInput.editedText(input, replacing: "2", locale: locale)
                let value = LocalizedNumberInput.value(edited, locale: locale)
                #expect(value.map(OvertimeRateInput.isValid) == true)
                #expect(value?.formatted(.number.locale(locale).grouping(.never)).count ?? 6 <= 5)
            }
        }
        #expect(!OvertimeRateInput.isValid(0) && !OvertimeRateInput.isValid(-1))
        #expect(!OvertimeRateInput.isValid(100000) && !OvertimeRateInput.isValid(.infinity))
    }

    @Test func legacyValuesKeepTheirPrecisionAcrossRejectedEditsAndLocaleChanges() throws {
        let en = Locale(identifier: "en_US"), fr = Locale(identifier: "fr_FR")
        let original = "1.25"
        #expect(OvertimeRateInput.editedText("1.255", replacing: original, locale: en) == original)
        #expect(OvertimeRateInput.isValid(try #require(LocalizedNumberInput.value(original, locale: en))))
        let localized = try #require(LocalizedNumberInput.value(original, locale: en))
            .formatted(.number.locale(fr).grouping(.never).precision(.fractionLength(0 ... 2)))
        #expect(localized == "1,25")
        #expect(LocalizedNumberInput.value(localized, locale: fr) == 1.25)
        var value = original, writes = 0
        let binding = Binding(get: { value }, set: { value = $0; writes += 1 })
        _ = try render(OvertimeMultiplierField(text: binding, locale: en))
        _ = try render(OvertimeMultiplierField(text: binding, locale: fr))
        #expect(value == original && writes == 0)
        #expect(OvertimeRateInput.editedText("1.5", replacing: original, locale: en) == "1.5")
    }

    @Test func inkFeedbackOnlyTouchesThePerimeterAndPaperSidesStayStraight() throws {
        for field in [false, true] {
            let content = Color.clear.frame(width: 150, height: 32).overlay {
                if field { BrewFormFieldAccent(style: .ink, palette: BrewVisualStyle.ink.palette(), active: true) }
                else { BrewButtonInteractionAccent(style: .ink, palette: BrewVisualStyle.ink.palette(), active: true) }
            }
            let image = ImageRenderer(content: content); image.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try #require(image.cgImage))
            var alphas: [CGFloat] = []
            for y in 10 ..< 54 {
                for x in 12 ..< 288 { alphas.append(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent) }
            }
            let lowest = try #require(alphas.min()), highest = try #require(alphas.max())
            #expect(highest <= 0.1 && highest - lowest < 0.01)
        }
        let shape = BrewFormFieldShape(style: .ink).path(in: CGRect(x: 0, y: 0, width: 150, height: 32))
        for y in [5.0, 16, 27] {
            #expect(shape.contains(CGPoint(x: 1, y: y)))
            #expect(shape.contains(CGPoint(x: 149, y: y)))
            #expect(!shape.contains(CGPoint(x: 0.1, y: y)))
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func exportSharedInkControlsOverActualArtworkAndCompactMultipliersWithoutWritingSettings() throws {
        let previous = UserDataStore.shared.dictionaryRepresentation()
        BrewStyleArtworkPreparation.prepare(.ink, windowPixelSize: 1536, panelPixelSize: 1024)
        let palette = BrewVisualStyle.ink.palette()
        let artwork = VStack(alignment: .leading, spacing: 24) {
            Text("水墨 · 正常 / 悬浮 / 按下与聚焦").font(.headline)
            HStack(alignment: .top, spacing: 35) {
                ForEach(0 ..< 3) { index in
                    VStack(alignment: .leading, spacing: 18) {
                        Button("应用排班") {}.buttonStyle(BrewButtonStyle())
                            .environment(\.brewButtonInteractionOverride, index == 1 ? .hovered : index == 2 ? .pressed : .normal)
                        TextField("", text: .constant("30,000.00")).textFieldStyle(.plain).foregroundStyle(.primary)
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(BrewFieldSurface(focused: index == 2, hovered: index == 1)).frame(width: 150)
                        OvertimeMultiplierField(text: .constant(index == 0 ? "99.99" : index == 1 ? "99999" : "99,99"),
                            locale: Locale(identifier: index == 2 ? "de_DE" : "en_US"))
                    }
                }
            }
        }.padding(32).frame(width: 650, height: 350, alignment: .topLeading)
            .background(BrewBackground(appearance: .shared))
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, palette).environment(\.colorScheme, .light)
            .transaction { $0.disablesAnimations = true }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkInkMultiplierReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bitmap = try render(artwork)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent("ink-on-artwork.png"))
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        #expect(("99999" as NSString).size(withAttributes: [.font: font]).width + 16 <= 60)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: previous))
        print("水墨与五字符倍率原生对照：" + directory.path)
    }

    private func render<V: View>(_ content: V) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: content)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 720, height: 500), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = CGRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * 2)), pixelsHigh: Int(ceil(size.height * 2)),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible && !window.isKeyWindow)
        return bitmap
    }
}
