import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized, .enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.shortcut-icons"))
struct ShortcutManagementIconTests {
    @Test func builtinNamesFollowEveryLanguageAndCustomNamesRemainLiteral() throws {
        let manager = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        defer { manager.setLanguage(previous); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        let preset = GlobalShortcutBinding.defaultStatusItemLock
        let data = try JSONEncoder().encode(preset)
        let foreign = try #require(PayrollTemplateCatalog.templates.first { $0.region == .unitedKingdom })
        let china = try #require(PayrollTemplateCatalog.templates.first { $0.chinaCityID == "hangzhou" })
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let templates = PayrollTemplateStore(defaults: defaults)
        for locale in AppLanguage.allCases where locale != .system {
            manager.setLanguage(locale)
            let path = try #require(Bundle.main.path(forResource: locale.rawValue, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let title = bundle.localizedString(forKey: "shortcut.action.dataLock", value: "missing", table: "Localizable")
            let restored = try JSONDecoder().decode(GlobalShortcutBinding.self, from: data)
            #expect(restored == preset)
            #expect(title != "missing" && restored.displayName == title && restored.name == nil)
            #expect(restored.triggerDisplayName?.isEmpty == false && restored.statusItemModifiers == preset.statusItemModifiers)
            var named = restored; named.name = "我的 Lock · ⌥"
            #expect(named.displayName == "我的 Lock · ⌥")
            for action in GlobalShortcutAction.allCases { #expect(bundle.localizedString(forKey: action.titleKey, value: "missing", table: "Localizable") != "missing") }
            for status in WorkStatusDefinition.presets {
                let key = "workstatus.preset." + status.id
                #expect(status.title == bundle.localizedString(forKey: key, value: "missing", table: "Localizable"))
            }
            #expect(china.displayName == L10n.text("杭州"))
            #expect(foreign.displayName == L10n.text(foreign.policy.city) + " · " + String(foreign.policy.taxYear) + " · " + L10n.text(foreign.policy.effectiveEmploymentKind.rawValue))
            let package = try templates.read(templates.export(foreign))
            #expect(package.template.name == foreign.displayName && package.template.displayName == foreign.displayName)
            var custom = foreign; custom.id = UUID().uuidString; custom.name = "London"
            #expect(custom.displayName == "London")
            let node = PayrollLocation(id: UUID().uuidString, name: "工作", country: .custom, kind: "country")
            #expect(node.displayName == "工作")
        }
    }

    @Test func themeIconsHaveClearMarginsAndEveryTrashRemainsRed() throws {
        for style in BrewVisualStyle.allCases {
            for action in BrewManagementAction.allCases {
                let icon = BrewManagementIcon(action: action).frame(width: 44, height: 36)
                    .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                let (host, window) = window(icon, size: CGSize(width: 44, height: 36))
                defer { window.contentView = nil; window.close() }
                let bitmap = try capture(host)
                for point in [CGPoint(x: 1, y: 1), CGPoint(x: 42, y: 1), CGPoint(x: 1, y: 34), CGPoint(x: 42, y: 34)] {
                    let color = try #require(bitmap.colorAt(x: Int(point.x * CGFloat(bitmap.pixelsWide) / 44), y: Int(point.y * CGFloat(bitmap.pixelsHigh) / 36)))
                    #expect(color.alphaComponent < 0.01)
                }
                if action == .trash {
                    var red = 0
                    for y in 0 ..< bitmap.pixelsHigh { for x in 0 ..< bitmap.pixelsWide {
                        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.6 else { continue }
                        #expect(color.redComponent > 0.8 && color.greenComponent < 0.5 && color.blueComponent < 0.5)
                        red += 1
                    } }
                    #expect(red > 100)
                }
                #expect(!window.isVisible && !window.isKeyWindow)
            }
        }
    }

    @Test func allThemesAndTheActualInkHeaderRenderWithoutOpeningWindows() async throws {
        let manager = LocalizationManager.shared, previous = LocalizationManager.shared.currentLanguage
        let stored = UserDataStore.shared.object(forKey: "appLanguage")
        manager.setLanguage(.chinese)
        defer { manager.setLanguage(previous); UserDataStore.shared.set(stored, forKey: "appLanguage") }
        let gallery = VStack(spacing: 0) {
            ForEach(BrewVisualStyle.allCases) { style in
                HStack(spacing: 22) {
                    Text(style.title).frame(width: 135, alignment: .leading)
                    ForEach(Array(BrewManagementAction.allCases.enumerated()), id: \.offset) { _, action in
                        BrewManagementIcon(action: action).frame(width: 44, height: 36)
                    }
                }.padding(.horizontal, 18).padding(.vertical, 6).frame(width: 400)
                    .foregroundStyle(style.palette().color).background(style.palette().canvas)
                    .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            }
        }
        let (host, preview) = window(gallery, size: CGSize(width: 400, height: CGFloat(BrewVisualStyle.allCases.count) * 48))
        defer { preview.contentView = nil; preview.close() }
        try save(capture(host), name: "theme-icons")
        let defaults = UserDataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let controller = GlobalShortcutController(defaults: defaults)
        var draft = controller.bindings
        let cards = GlobalShortcutSettingsView(controller: controller, workStatus: WorkStatusController(defaults: defaults), draft: Binding(get: { draft }, set: { draft = $0 }))
            .buttonStyle(BrewButtonStyle()).environment(\.brewVisualStyleOverride, .ink)
            .environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette()).environment(\.colorScheme, .light)
            .fontDesign(.serif)
        let (page, frame) = window(cards, size: CGSize(width: 760, height: 440))
        defer { frame.contentView = nil; frame.close() }
        page.layoutSubtreeIfNeeded(); try await Task.sleep(for: .milliseconds(100))
        try save(capture(page), name: "ink-header")
        #expect(!frame.isVisible && draft == controller.bindings)
    }

    private func window<V: View>(_ view: V, size: CGSize) -> (NSHostingView<V>, NSWindow) {
        let host = NSHostingView(rootView: view); host.sizingOptions = []; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.isOpaque = false; window.backgroundColor = .clear
        window.contentView = host; host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
        return (host, window)
    }

    private func capture(_ host: NSView) throws -> NSBitmapImageRep {
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    private func save(_ bitmap: NSBitmapImageRep, name: String) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkShortcutIconReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: directory.appendingPathComponent(name + ".png"))
    }
}
