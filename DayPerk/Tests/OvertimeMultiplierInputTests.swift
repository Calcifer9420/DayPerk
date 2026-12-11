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
