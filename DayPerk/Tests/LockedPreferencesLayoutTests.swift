import AppKit
import SwiftUI
import Testing
@testable import DayPerk

struct LockedPreferencesLayoutTests {
    @Test func onlySalaryPagesBlockTheirContentWhileDataIsLocked() {
        let publicPages: [PreferencePage] = [.work, .linking, .workStatus, .display]
        for page in publicPages {
            #expect(!page.blocksContent(dataLocked: true, salaryUnlocked: false))
            #expect(!page.containsSalaryData)
        }
        for page in [PreferencePage.salary, .today, .statistics, .data] {
            #expect(page.blocksContent(dataLocked: true, salaryUnlocked: false))
            #expect(!page.blocksContent(dataLocked: false, salaryUnlocked: true))
        }
        #expect(!PreferencePage.today.blocksContent(dataLocked: false, salaryUnlocked: false))
        #expect(CorrectionTab.income.blocksContent(dataLocked: false, salaryUnlocked: false))
        #expect(!CorrectionTab.income.blocksContent(dataLocked: false, salaryUnlocked: true))
        for tab in CorrectionTab.allCases {
            #expect(tab.blocksContent(dataLocked: true, salaryUnlocked: true))
        }
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.documentation.") == true))
    func exportLockedPreferencesReview() throws {
        let identifier = try #require(Bundle.main.bundleIdentifier)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkLockedPreferencesReview-" + identifier)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let store = UserDataStore.shared, appearance = AppearanceSettings.shared
        let previous = store.dictionaryRepresentation()
        let language = LocalizationManager.shared.currentLanguage
        let backgroundURL = UserDataStore.directory.appendingPathComponent("Appearance/background.png")
        let previousImage = try? Data(contentsOf: backgroundURL)
        store.set(114_514.0, forKey: "dayperkBaseSalary")
        var authentication: ((Bool) -> Void)?
        let model = DayPerkModel(authenticate: { _, done in authentication = done })
        defer {
            authentication?(false)
            model.tracking.shutdown(); model.workStatus.checkpoint()
            if let previousImage { try? previousImage.write(to: backgroundURL, options: .atomic) }
            else if FileManager.default.fileExists(atPath: backgroundURL.path) { try? FileManager.default.removeItem(at: backgroundURL) }
            LocalizationManager.shared.setLanguage(language)
            try? store.replace(with: previous)
            appearance.reloadFromStorage()
        }
        appearance.selectStyle(.custom); appearance.select(.cyan)
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let sentinel = try #require(CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8,
            bytesPerRow: 32 * 4, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
        sentinel.setFillColor(try #require(CGColor(colorSpace: colorSpace, components: [0.98, 0.02, 0.86, 1])))
        sentinel.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let sentinelImage = try #require(sentinel.makeImage())
        let imageURL = output.appendingPathComponent("private-background-sentinel.png")
        let data = try #require(NSBitmapImageRep(cgImage: sentinelImage).representation(using: .png, properties: [:]))
        let decodedSentinel = try #require(NSBitmapImageRep(data: data)?.cgImage)
        #expect(try Self.sentinelPixelCount(in: decodedSentinel, sampleStride: 1) == 32 * 32,
            "用于检测背景的 PNG 必须完整保留洋红哨兵色")
        try data.write(to: imageURL)
        try appearance.importBackground(from: imageURL)

        var background = appearance.background
        background.dimming = 0
        appearance.updateBackground(background)
        #expect(appearance.usesBackgroundImage)
        model.access.lockAllData()
        #expect(model.access.isDataLocked && !model.access.settingsUnlocked)

        func capture(_ page: PreferencePage, name: String, size: NSSize) throws {
            var frames: [String: CGRect] = [:]
            let host = NSHostingView(rootView: DayPerkPreferencesView(model: model, initialPage: page)
                .environment(\.locale, LocalizationManager.shared.currentLocale)
                .overlayPreferenceValue(PanelAreaAnchors.self) { anchors in
                    GeometryReader { geometry in
                        let _ = { frames = anchors.mapValues { geometry[$0] } }()
                        Color.clear.allowsHitTesting(false)
                    }
                })
            host.sizingOptions = []
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
            window.identifier = NSUserInterfaceItemIdentifier("DayPerk-preferences")
            let original = window.frame
            defer { window.orderOut(nil); window.close() }
            PreferencesWindowLayout.install(host, in: window, appearance: appearance.palette.appKitAppearance)
            window.orderFront(nil); host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.25)); host.layoutSubtreeIfNeeded()
            #expect(window.frame == original)
            #expect(host.frame.size == size)
            let sidebar = try #require(frames["preferences-sidebar"])
            let body = try #require(frames["preferences-body"])
            #expect(abs(sidebar.width - PreferencesWindowLayout.sidebarWidth) < 1 && sidebar.height >= size.height - 1)
            let protected = page.blocksContent(dataLocked: model.access.isDataLocked, salaryUnlocked: model.access.settingsUnlocked)
            if protected {
                let card = try #require(frames["preferences-unlock-card"])
                #expect(card.width <= 421 && (180 ... 370).contains(card.height))
                #expect(body.contains(card))
                #expect(abs(card.midX - body.midX) < 1 && abs(card.midY - body.midY) < 1)
            } else {
                #expect(frames["preferences-unlock-card"] == nil)
            }
            #expect(frames["work-controls"] == nil && frames["daily-summary"] == nil)
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let imagePixels = try Self.sentinelPixelCount(in: #require(bitmap.cgImage))
            if protected { #expect(imagePixels == 0, "薪资页锁定时不能绘制用户背景") }
            else if appearance.usesBackgroundImage { #expect(imagePixels > 0, "普通设置可直接显示外观且不解锁薪资") }
            #expect(model.access.isDataLocked && !model.access.settingsUnlocked)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: output.appendingPathComponent(name + ".png"))
        }

        LocalizationManager.shared.setLanguage(.chinese)
        for page in PreferencePage.allCases {
            try capture(page, name: "zh-Hans-locked-" + String(describing: page), size: PreferencesWindowLayout.defaultSize)
        }
        model.access.unlockAllData()
        #expect(model.access.isAuthenticating && model.access.isDataLocked)
        try capture(.salary, name: "zh-Hans-locked-pending", size: PreferencesWindowLayout.defaultSize)
        let cancel = try #require(authentication)
        cancel(false); authentication = nil
        #expect(!model.access.isAuthenticating && model.access.isDataLocked)
        try capture(.salary, name: "zh-Hans-locked-canceled", size: PreferencesWindowLayout.defaultSize)

        model.access.unlockAllData()
        model.access.revokeAuthorization(); authentication = nil
        ActionToastCenter.shared.dismiss()
        #expect(model.access.authenticationMessage.isEmpty && !model.access.isAuthenticating && model.access.isDataLocked)
        LocalizationManager.shared.setLanguage(.english)
        for page in [PreferencePage.salary, .display, .statistics] {
            try capture(page, name: "en-locked-" + String(describing: page), size: PreferencesWindowLayout.minimumSize)
        }
        appearance.selectStyle(.postImpressionism)
        for language in [AppLanguage.chinese, .english] {
            LocalizationManager.shared.setLanguage(language)
            try capture(.display, name: language.rawValue + "-public-display", size: PreferencesWindowLayout.defaultSize)
        }
        print("锁定设置页原生截图已导出：" + output.path)
    }

    private static func sentinelPixelCount(in image: CGImage, sampleStride: Int = 5) throws -> Int {
        let width = image.width, height = image.height, bytesPerRow = image.width * 4
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        try pixels.withUnsafeMutableBytes { storage in

            let context = try #require(CGContext(data: storage.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        var matches = 0
        for y in stride(from: 0, to: height, by: sampleStride) {
            for x in stride(from: 0, to: width, by: sampleStride) {
                let offset = y * bytesPerRow + x * 4
                if pixels[offset] > 191 && pixels[offset + 2] > 153 && pixels[offset + 1] < 77 { matches += 1 }
            }
        }
        return matches
    }
}
