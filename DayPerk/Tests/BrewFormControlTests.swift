import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewFormControlTests {
    @Test func everyThemeKeepsItsCheckboxFrameAndShowsAnUnambiguousMark() throws {
        for style in BrewVisualStyle.allCases {
            let off = try render(checkbox(style, checked: false))
            let on = try render(checkbox(style, checked: true))
            #expect(off.size == on.size)
            #expect(try png(off) != png(on), "\(style.rawValue) 勾选状态没有变化")
            let base = try render(indicator(style, progress: 1, enabled: false))
            let hovered = try render(indicator(style, progress: 1, enabled: false, hovered: true, pressed: true))
            #expect(try png(base) == png(hovered), "\(style.rawValue) 禁用时出现交互反馈")
        }
    }

    @Test func inkBrushHasARealTaperedSilhouetteAndStaysClearOfTheLabel() throws {
        let bounds = BrewCheckboxArtwork.inkMark.boundingRect
        #expect(bounds.minX < 0 && bounds.minY < 0)
        #expect(bounds.maxX < 20 && bounds.maxY < 18)
        let off = try render(indicator(.ink, progress: 0).padding(6))
        let on = try render(indicator(.ink, progress: 1).padding(6))
        var exteriorInk = 0
        for y in 0 ..< on.pixelsHigh {
            for x in 0 ..< on.pixelsWide where x < 12 || y < 12 {
                let a = try #require(off.colorAt(x: x, y: y))
                let b = try #require(on.colorAt(x: x, y: y))
                if b.alphaComponent > a.alphaComponent + 0.15 { exteriorInk += 1 }
            }
        }
        #expect(exteriorInk > 4)
        let middle = try render(indicator(.ink, progress: 0.5).padding(6))
        #expect(try png(middle) != png(off) && png(middle) != png(on))
    }

    @Test func fieldFocusAndHoverKeepTheEditingRectStableAndLeaveTextClear() throws {
        for style in BrewVisualStyle.allCases {
            let idle = try render(field(style))
            let focus = try render(field(style, focused: true))
            let hover = try render(field(style, hovered: true))
            #expect(idle.size == focus.size && idle.size == hover.size)
            #expect(try png(idle) != png(focus))
            let disabled = try render(field(style, enabled: false))
            #expect(try png(disabled) == png(render(field(style, focused: true, hovered: true, enabled: false))))
        }
        let resting = try accent(.postImpressionism, active: true)
        #expect(try allPixels(resting) { $0.alphaComponent == 0 })
        for style in [BrewVisualStyle.ink, .gothic, .ukiyoe, .anime, .bauhaus, .western, .cubism, .persian] {
            let image = try accent(style, active: true)
            for y in 20 ..< 44 {
                for x in 40 ..< 260 { #expect(try #require(image.colorAt(x: x, y: y)).alphaComponent == 0) }
            }
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func exportActualNativeFieldsCheckboxesAndShortcutAutomationWithoutChangingSettings() throws {
        let saved = UserDataStore.shared.dictionaryRepresentation()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkFormControlReview")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let gallery = VStack(spacing: 9) {
            ForEach(BrewVisualStyle.allCases) { style in
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 14) {
                        Text(style.title).font(.system(size: 12, weight: .semibold)).frame(width: 135, alignment: .leading)
                        checkbox(style, checked: false)
                        checkbox(style, checked: true)
                        checkbox(style, checked: true).disabled(true)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 14) {
                        TextField("Amount", text: .constant("30,000.00")).textFieldStyle(BrewTextFieldStyle()).frame(width: 150)
                        field(style, focused: true).frame(width: 150)
                        TextField("Amount", text: .constant("30,000.00")).textFieldStyle(BrewTextFieldStyle()).frame(width: 150).disabled(true)
                    }
                }.padding(12).foregroundStyle(style.palette().color).background(style.palette().canvas)
                    .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                    .environment(\.colorScheme, style.palette().scheme)
            }
        }.padding(12).background(Color.gray.opacity(0.12))
        try png(render(gallery)).write(to: directory.appendingPathComponent("all-form-controls.png"))
        for style in [BrewVisualStyle.ink, .porcelain, .gothic, .postImpressionism] {
            let controller = GlobalShortcutController(defaults: UserDataStore(directory: directory.appendingPathComponent(UUID().uuidString)))
            let binding = GlobalShortcutBinding(name: "离开办公桌", actions: [.workingOff, .caffeineOff], triggersAutomation: true)
            let content = GlobalShortcutSettingsView(controller: controller, draft: .constant([binding]))
                .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
                .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
                .environment(\.colorScheme, style.palette().scheme)
                .frame(width: 430).padding(12).background(style.palette().canvas)
            try png(render(content)).write(to: directory.appendingPathComponent("shortcut-" + style.rawValue + ".png"))
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: saved))
        print("主题表单原生对照：" + directory.path)
    }

    private func checkbox(_ style: BrewVisualStyle, checked: Bool) -> some View {
        Toggle("Option", isOn: .constant(checked)).toggleStyle(BrewToggleStyle(checkbox: true))
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).transaction { $0.disablesAnimations = true }
    }

    private func indicator(_ style: BrewVisualStyle, progress: Double, enabled: Bool = true, hovered: Bool = false, pressed: Bool = false) -> some View {
        BrewToggleIndicator(progress: progress, style: style, palette: style.palette(), checkbox: true, hovered: hovered, enabled: enabled)
            .environment(\.brewTogglePressed, pressed).transaction { $0.disablesAnimations = true }
    }

    private func field(_ style: BrewVisualStyle, focused: Bool = false, hovered: Bool = false, enabled: Bool = true) -> some View {
        TextField("Amount", text: .constant("30,000.00")).textFieldStyle(.plain).foregroundStyle(.primary).padding(.horizontal, 8).padding(.vertical, 5)
            .background(BrewFieldSurface(focused: focused, hovered: hovered)).frame(width: 150)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme).disabled(!enabled).transaction { $0.disablesAnimations = true }
    }

    private func accent(_ style: BrewVisualStyle, active: Bool) throws -> NSBitmapImageRep {
        let image = ImageRenderer(content: Color.clear.frame(width: 150, height: 32)
            .overlay(BrewFormFieldAccent(style: style, palette: style.palette(), active: active)))
        image.scale = 2
        return NSBitmapImageRep(cgImage: try #require(image.cgImage))
    }

    private func allPixels(_ bitmap: NSBitmapImageRep, matching predicate: (NSColor) -> Bool) throws -> Bool {
        for y in 0 ..< bitmap.pixelsHigh {
            for x in 0 ..< bitmap.pixelsWide { if try !predicate(#require(bitmap.colorAt(x: x, y: y))) { return false } }
        }
        return true
    }

    private func render<V: View>(_ view: V) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 760, height: 800), styleMask: .borderless, backing: .buffered, defer: false)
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

    private func png(_ bitmap: NSBitmapImageRep) throws -> Data { try #require(bitmap.representation(using: .png, properties: [:])) }

}
