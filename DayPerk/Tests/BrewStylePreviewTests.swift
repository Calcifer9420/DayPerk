import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import DayPerk

struct BrewStylePreviewTests {
    @MainActor @Test func previewPaydayUsesMockDataAndTheRealPaydayFormatter() throws {
        var session = BrewStylePreviewSession()
        let date = try #require(session.payday)
        #expect(BrewStylePreviewSession.calendar.component(.day, from: date) == 31)
        #expect(session.paydayLabel == L10n.payday(date, calendar: BrewStylePreviewSession.calendar))
        session.payday = nil
        #expect(session.paydayLabel == "—")
    }

    @MainActor @Test func previewOutsideClickKeepsItsOwnControlsAndChildWindowsInteractive() {
        let parent = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 800), styleMask: [], backing: .buffered, defer: false)
        let preview = NSView(frame: NSRect(x: 100, y: 100, width: 800, height: 600))
        parent.contentView?.addSubview(preview)
        let child = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: [], backing: .buffered, defer: false)
        parent.addChildWindow(child, ordered: .above)
        let other = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: false)
        defer { parent.removeChildWindow(child) }
        #expect(!BrewStylePreviewDismissalView.isOutside(preview: preview, eventWindow: parent, location: NSPoint(x: 500, y: 400)))
        #expect(BrewStylePreviewDismissalView.isOutside(preview: preview, eventWindow: parent, location: NSPoint(x: 20, y: 400)))
        #expect(!BrewStylePreviewDismissalView.isOutside(preview: preview, eventWindow: child, location: .zero))
        #expect(BrewStylePreviewDismissalView.isOutside(preview: preview, eventWindow: other, location: .zero))
    }

    @Test func previewClockOutAndRestartKeepWorkStateConsistent() {
        var session = BrewStylePreviewSession()
        session.clockOut()
        #expect(!session.working && session.clockedOut)
        session.setWorking(true)
        #expect(session.working && !session.clockedOut)
        session.setWorking(false)
        #expect(!session.working && !session.clockedOut)
        session = BrewStylePreviewSession()
        #expect(session.working && !session.clockedOut)
    }

    @MainActor @Test func previewActivityUsesOneConsistentDayWithoutPersistentStorage() throws {
        let timeline = BrewStylePreviewActivityView.timeline
        #expect(timeline.interval.duration == 9 * 3600)
        #expect(BrewStylePreviewActivityView.calendar.component(.hour, from: timeline.interval.start) == 9)
        #expect(BrewStylePreviewActivityView.calendar.component(.hour, from: timeline.interval.end) == 18)
        for style in BrewVisualStyle.presets {
            let definitions = BrewStylePreviewActivityView(style: style).definitions
            let totals = WorkStatusReport.totals(timeline.segments, definitions: definitions, interval: timeline.interval)
            #expect(totals.reduce(0) { $0 + $1.seconds } == 6 * 3600)
            #expect(totals.count == 10)
            let session = BrewStylePreviewSession()
            #expect(totals.filter { $0.definition.isWorking }.reduce(0) { $0 + $1.seconds } == session.recorded)
            #expect(session.statuses.definitions == definitions)
            #expect(Set(totals.map(\.id)) == Set(session.statusTotals.map(\.id)))
            #expect(Set(definitions.map(\.colorHex)).count == 10)
            #expect(timeline.segment(at: 0.39) == nil)
            var data = WorkStatusData()
            data.definitions = definitions
            data.segments = timeline.segments
            try data.validate()
        }
    }
    @Test func everyPreviewLabelIsAvailableInAllSupportedLanguages() throws {
        let keys = ["style.preview", "style.preview.title", "style.preview.description", "style.preview.sample",
                    "style.preview.window", "style.preview.panel", "correction.quick", "allocation.move",
                    "ui.disable_each_rule_in_work_linking_m.2cf23190", "ui.set_each_rule_in_work_linking_data.35bfcb06",
                    "correction.save_actual", "style.preview.previous", "style.preview.next", "style.preview.close"]
        for language in AppLanguage.allCases where language != .system {
            let path = try #require(Bundle.main.path(forResource: language.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            for key in keys {
                #expect(bundle.localizedString(forKey: key, value: nil, table: nil) != key,
                        Comment(rawValue: language.rawValue + ": " + key))
            }
        }
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func previewRendersEveryStyleWithoutChangingUserPreferences() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let style = AppearanceSettings.shared.style
        let theme = AppearanceSettings.shared.theme
        let background = AppearanceSettings.shared.background
        let language = LocalizationManager.shared.currentLanguage
        let storedLanguage = UserDataStore.shared.object(forKey: "appLanguage")
        defer {
            LocalizationManager.shared.setLanguage(language)
            UserDataStore.shared.set(storedLanguage, forKey: "appLanguage")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkStylePreviewReview", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let styles = BrewVisualStyle.presets
        #expect(Set(styles.map(\.id)).count == styles.count)
        #expect(Set(styles.map(\.rawValue)).count == styles.count)
        for item in styles {
            let activity = try await render(BrewStylePreviewActivityView(style: item).padding(24)
                .background(BrewBackground(appearance: .shared, artwork: .countryRoadNight))
                .environment(\.brewVisualStyleOverride, item).environment(\.brewPaletteOverride, item.palette())
                .preferredColorScheme(item.palette().scheme).fontDesign(item.skin.fontDesign), size: NSSize(width: 760, height: 600))
            try activity.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(item.rawValue + "-activity.png"))
            for page in BrewStylePreviewView.pages {
                let image = try await render(BrewStylePreviewView(style: item, page: page), size: NSSize(width: 900, height: 740))
                #expect(image.pixelsWide > 500 && image.pixelsHigh > 400)
                if [.postImpressionism, .ink, .gothic, .persian].contains(item) {
                    try image.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(item.rawValue + "-" + page.id + ".png"))
                }
            }
            let panel = try await render(BrewStylePreviewView(style: item, surface: .panel), size: NSSize(width: 900, height: 740))
            try panel.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(item.rawValue + "-panel.png"))
        }
        var signatures = Set<Data>()
        for treatment in WorkStatusChartTreatment.allCases {
            let color = Color(red: 0.22, green: 0.48, blue: 0.66)
            let material = HStack(spacing: 24) {
                WorkStatusChartMaterial(shape: WorkStatusRingSlice(start: 0, end: 1, treatment: treatment),
                    color: color, treatment: treatment, inkStroke: .arc(start: 0, end: 1))
                    .frame(width: 190, height: 190)
                WorkStatusChartMaterial(shape: WorkStatusTimelinePiece(treatment: treatment), color: color, treatment: treatment)
                    .frame(width: 160, height: 28)
            }.padding(20).background(.white).preferredColorScheme(.light)
            let image = try await render(material, size: NSSize(width: 420, height: 240))
            let bytes = try #require(image.representation(using: .png, properties: [:]))
            #expect(signatures.insert(Data(SHA256.hash(data: bytes))).inserted, Comment(rawValue: treatment.rawValue))
            try bytes.write(to: directory.appendingPathComponent("material-" + treatment.rawValue + ".png"))
        }
        let gallery = try await render(BrewStylePicker(appearance: .shared).padding(20), size: NSSize(width: 760, height: 850))
        try gallery.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent("gallery.png"))
        for language in AppLanguage.allCases where language != .system {
            LocalizationManager.shared.setLanguage(language)
            for surface in BrewStylePreviewSurface.allCases {
                let image = try await render(BrewStylePreviewView(style: .postImpressionism, surface: surface, page: .statistics),
                                             size: NSSize(width: 900, height: 740))
                try image.representation(using: .png, properties: [:])?.write(to: directory.appendingPathComponent(language.rawValue + "-" + surface.rawValue + ".png"))
            }
        }
        LocalizationManager.shared.setLanguage(language)
        UserDataStore.shared.set(storedLanguage, forKey: "appLanguage")
        #expect(AppearanceSettings.shared.style == style)
        #expect(AppearanceSettings.shared.theme == theme)
        #expect(AppearanceSettings.shared.background == background)
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
        print("皮肤预览截图：" + directory.path)
    }

    @MainActor private func render<V: View>(_ view: V, size: NSSize) async throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer { window.orderOut(nil); window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(350))
        host.layoutSubtreeIfNeeded()
        #expect(host.bounds.size == size)
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        return image
    }
}
