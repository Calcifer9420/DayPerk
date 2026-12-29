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

    @Test func titleHeightMatchesWithAndWithoutActions() {
        for style in BrewVisualStyle.allCases {
            func height(withAction: Bool) -> CGFloat {
                let header = HStack {
                    Text("DayPerk").font(.title2)
                    if withAction {
                        Button {} label: { BrewTitleIcon(kind: .lock(open: true)) }
                    } else {
                        BrewTitleSpacer()
                    }
                }.buttonStyle(BrewTitleActionStyle()).environment(\.brewVisualStyleOverride, style)
                return NSHostingView(rootView: header).fittingSize.height
            }
            #expect(height(withAction: false) == height(withAction: true))
        }
    }

    @Test func titleButtonsKeepTransparentEdgesInEveryTheme() throws {
        for style in BrewVisualStyle.allCases {
            for kind: BrewTitleIcon.Kind in [.camera(active: false), .camera(active: true), .lock(open: true), .lock(open: false), .reset] {
                let icon = Button {} label: { BrewTitleIcon(kind: kind) }
                    .buttonStyle(BrewTitleActionStyle()).buttonStyle(BrewButtonStyle())
                    .environment(\.brewPaletteOverride, style.palette()).environment(\.brewVisualStyleOverride, style)
                    .frame(width: 40, height: 34)
                let (host, window) = window(icon, size: CGSize(width: 40, height: 34))
                defer { window.contentView = nil; window.close() }
                let bitmap = try capture(host)
                for x in [4, 35] {
                    let pixel = try #require(bitmap.colorAt(x: x * bitmap.pixelsWide / 40, y: bitmap.pixelsHigh / 2))
                    #expect(pixel.alphaComponent < 0.01)
                }
            }
        }
    }

    @Test func themeIconsHaveClearMarginsAndEveryTrashRemainsRed() throws {
        for style in BrewVisualStyle.allCases {
            for action in BrewManagementAction.allCases {
                let icon = managementControl(action).frame(width: 44, height: 36)
                    .buttonStyle(BrewButtonStyle())
                    .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                let (host, window) = window(icon, size: CGSize(width: 44, height: 36))
                defer { window.contentView = nil; window.close() }
                let bitmap = try capture(host)
                for point in [CGPoint(x: 8, y: 18), CGPoint(x: 22, y: 4), CGPoint(x: 22, y: 31), CGPoint(x: 1, y: 1), CGPoint(x: 42, y: 1), CGPoint(x: 1, y: 34), CGPoint(x: 42, y: 34)] {
                    let color = try #require(bitmap.colorAt(x: Int(point.x * CGFloat(bitmap.pixelsWide) / 44), y: Int(point.y * CGFloat(bitmap.pixelsHigh) / 36)))
                    #expect(color.alphaComponent < 0.01)
                }
                if action == .cancel {
                    let center = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2))
                    #expect(center.alphaComponent > 0.5)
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
                        managementControl(action).frame(width: 44, height: 36).buttonStyle(BrewButtonStyle())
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

    @Test func compactAdjustmentFieldsAndUnits() throws {
        let manager = LocalizationManager.shared
        let previous = manager.currentLanguage
        defer { manager.setLanguage(previous) }
        for language in AppLanguage.allCases where language != .system {
            manager.setLanguage(language)
            #expect(L10n.text("minute") == "min")
            #expect(!L10n.text("steps.title").contains("min"))
            #expect(L10n.text("steps.help") != "steps.help")
            let sample = VStack(alignment: .leading, spacing: 12) {
                CorrectionStepsEditor()
                ForEach(["30000", "8", "0.5"], id: \.self) { value in
                    HStack {
                        Spacer()
                        TextField("", text: .constant(value)).multilineTextAlignment(.trailing)
                            .textFieldStyle(BrewTextFieldStyle()).frame(width: ParameterUnit.inputWidth)
                        ParameterUnit(text: value == "30000" ? "元" : "%", peers: ["元", "%"])
                    }
                }
            }.padding(12).frame(width: 640)
                .environment(\.brewVisualStyleOverride, .bauhaus)
                .environment(\.brewPaletteOverride, BrewVisualStyle.bauhaus.palette())
                .environment(\.colorScheme, .light).background(Color.white)
            let (host, panel) = window(sample, size: CGSize(width: 640, height: 240))
            defer { panel.contentView = nil; panel.close() }
            #expect(host.fittingSize.width <= 640)
            if language == .chinese { try save(capture(host), name: "compact-fields") }
        }
    }

    @ViewBuilder private func managementControl(_ action: BrewManagementAction) -> some View {
        if action == .trash { ConfirmDeleteButton {} }
        else { BrewManagementButton(action: action) {} }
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
