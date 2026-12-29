import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct PreferencesPageHostTests {
    @Test func onlyActivePageIsMeasuredWhileLocalDraftsSurvivePageChanges() async throws {
        let selection = PageSelection()
        let probe = DraftProbe()
        let host = NSHostingView(rootView: PageHarness(selection: selection, probe: probe))
        host.sizingOptions = []; host.frame = CGRect(x: 0, y: 0, width: 500, height: 180)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 500, height: 180),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        await settle(host)
        try edit("未保存的快捷键名称", page: 0, probe: probe)
        await settle(host)
        probe.measures = [:]
        host.setFrameSize(CGSize(width: 517, height: 180)); await settle(host)
        #expect(probe.measures[0, default: 0] > 0)
        #expect(probe.measures[1, default: 0] == 0)
        selection.active = .work; await settle(host)
        try edit("未保存的状态名称", page: 1, probe: probe); await settle(host)
        probe.measures = [:]
        host.setFrameSize(CGSize(width: 534, height: 180)); await settle(host)
        #expect(probe.measures[0, default: 0] == 0)
        #expect(probe.measures[1, default: 0] > 0)
        selection.active = .salary; await settle(host)
        #expect(probe.appears[0] == 2)
        #expect(probe.fields[0]?.stringValue == "未保存的快捷键名称")
        selection.active = .work; await settle(host)
        #expect(probe.fields[1]?.stringValue == "未保存的状态名称")
        selection.language = "fr"; await settle(host)
        #expect(probe.fields[1]?.stringValue == "未保存的状态名称")
        #expect(probe.locales[1] == "fr" && probe.timeZones[1] == 9 * 3600)
        #expect(probe.inkStyles[1] == true && probe.reducedMotion[1] == NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && probe.fonts[1] == true)
        #expect(probe.fields[1]?.isEnabled == false)
        selection.active = .salary; await settle(host)
        #expect(probe.fields[0]?.stringValue == "未保存的快捷键名称" && probe.locales[0] == "fr")
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @Test func inheritedBrewButtonToggleAndTextFieldStylesMatchDirectHosting() async throws {
        let cache = PreferencesPageCache()
        let direct = NSHostingView(rootView: styled(AnyView(BrewControlProbe())))
        let cached = NSHostingView(rootView: styled(AnyView(PreferencesPageHost(page: .salary, cache: cache) { _ in AnyView(BrewControlProbe()) })))
        let windows = [makeWindow(direct), makeWindow(cached)]
        defer { for window in windows { window.contentView = nil; window.close() }; cache.removeAll() }
        await settle(direct); await settle(cached)
        let first = try bitmap(direct), second = try bitmap(cached)
        #expect(first.pixelsWide == second.pixelsWide && first.pixelsHigh == second.pixelsHigh)
        let firstData = try #require(first.representation(using: .png, properties: [:]))
        let secondData = try #require(second.representation(using: .png, properties: [:]))
        #expect(firstData == secondData)
    }

    @Test func activeHostGeometryAndScrollPositionSurvivePageChanges() async throws {
        let selection = PageSelection()
        let cache = PreferencesPageCache()
        let host = NSHostingView(rootView: ScrollPageHarness(selection: selection, cache: cache))
        let window = makeWindow(host)
        defer { window.contentView = nil; window.close(); cache.removeAll() }
        await settle(host)
        let page = try #require(pageHosts(in: host).first)
        let scroll = try #require(scroller(in: page))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 80)); scroll.reflectScrolledClipView(scroll.contentView)
        await settle(host)
        let origin = scroll.contentView.bounds.origin
        let before = try #require(page.panelAreaFrames["scroll-first"])
        #expect(before.minY < 0)
        selection.active = .work; await settle(host)
        #expect(pageHosts(in: host).count == 1 && pageHosts(in: host).first !== page)
        selection.active = .salary; await settle(host)
        #expect(pageHosts(in: host).count == 1 && pageHosts(in: host).first === page)
        #expect(scroll.contentView.bounds.origin == origin)
        #expect(page.panelAreaFrames["scroll-first"] == before)
        host.setFrameSize(CGSize(width: 540, height: 210)); await settle(host)
        let frame = try #require(page.panelAreaFrames["scroll-first"])
        #expect(frame.width > before.width)
        #expect(host.convert(frame, from: page).maxX <= host.bounds.maxX + 1)
    }

    @Test func replacingThePreferencesRootReleasesItsCacheAndPageTree() async throws {
        let selection = PageSelection()
        let probe = DraftProbe()
        let host = NSHostingView(rootView: AnyView(PageHarness(selection: selection, probe: probe)))
        host.sizingOptions = []; host.frame = CGRect(x: 0, y: 0, width: 500, height: 180)
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 500, height: 180),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.contentView = nil; window.close() }
        await settle(host)
        #expect(probe.cache != nil)
        selection.active = .work; await settle(host)
        probe.fields = [:]
        host.rootView = AnyView(EmptyView()); await settle(host)
        #expect(probe.cache == nil)
    }

    @Test func reportsReleaseTheirViewWhenLeavingButEditorsKeepTheirDrafts() async {
        let cache = PreferencesPageCache()
        weak var editor = cache.host(for: .work, content: AnyView(EmptyView()), environment: EnvironmentValues())
        weak var report = cache.host(for: .statistics, content: AnyView(EmptyView()), environment: EnvironmentValues())
        #expect(report != nil)
        _ = cache.host(for: .display, content: AnyView(EmptyView()), environment: EnvironmentValues())
        await Task.yield()
        #expect(report == nil)
        #expect(editor != nil)
    }

    @Test func closingTheWindowReleasesCachedInactivePages() async throws {
        let cache = PreferencesPageCache()
        weak var page = cache.host(for: .salary, content: AnyView(CacheCapturingPage(cache: cache)), environment: EnvironmentValues())
        #expect(page != nil)
        let lifetime = PreferencesPageLifetimeView(cache: cache)
        let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = lifetime
        window.close(); await Task.yield()
        #expect(page == nil)
        window.contentView = nil
    }

    private func edit(_ value: String, page: Int, probe: DraftProbe) throws {
        let field = try #require(probe.fields[page])
        field.stringValue = value
        field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
    }

    private func settle(_ host: NSView) async {
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(15))
        host.layoutSubtreeIfNeeded()
    }

    private func makeWindow(_ host: NSView) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 500, height: 180),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        host.frame = CGRect(x: 0, y: 0, width: 500, height: 180)
        return window
    }

    private func bitmap(_ host: NSView) throws -> NSBitmapImageRep {
        let value = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: value)
        return value
    }

    private func styled(_ content: AnyView) -> some View {
        content.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
            .environment(\.brewVisualStyleOverride, .ink).environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle()).textFieldStyle(BrewTextFieldStyle())
    }

    private func pageHosts(in view: NSView) -> [PreferencesPageHostingView] {
        (view as? PreferencesPageHostingView).map { [$0] } ?? view.subviews.flatMap { pageHosts(in: $0) }
    }

    private func scroller(in view: NSView) -> NSScrollView? {
        (view as? NSScrollView) ?? view.subviews.lazy.compactMap { scroller(in: $0) }.first
    }
}

private struct BrewControlProbe: View {
    @State private var text = "样式"
    @State private var enabled = false
    var body: some View {
        HStack(spacing: 20) {
            Button("按钮") {}
            Toggle("开关", isOn: $enabled).labelsHidden()
            TextField("名称", text: $text).frame(width: 140)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ScrollPageHarness: View {
    @ObservedObject var selection: PageSelection
    let cache: PreferencesPageCache
    var body: some View {
        PreferencesPageHost(page: selection.active, cache: cache) { _ in
            AnyView(ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<40) { index in
                        Text("行 \(index)").frame(maxWidth: .infinity).frame(height: 32)
                            .anchorPreference(key: PanelAreaAnchors.self, value: .bounds) { index == 0 ? ["scroll-first": $0] : [:] }
                    }
                }
            })
        }
    }
}

@MainActor private final class PageSelection: ObservableObject {
    @Published var active = PreferencePage.salary
    @Published var language = "en"
}

@MainActor private final class DraftProbe {
    weak var cache: PreferencesPageCache?
    var fields: [Int: NSTextField] = [:]
    var measures: [Int: Int] = [:]
    var locales: [Int: String] = [:]
    var timeZones: [Int: Int] = [:]
    var inkStyles: [Int: Bool] = [:]
    var reducedMotion: [Int: Bool] = [:]
    var fonts: [Int: Bool] = [:]
    var appears: [Int: Int] = [:]
}

private struct PageHarness: View {
    @ObservedObject var selection: PageSelection
    let probe: DraftProbe
    @StateObject private var cache = PreferencesPageCache()
    var body: some View {
        let _ = { probe.cache = cache }()
        ZStack {
            PreferencesPageLifetime(cache: cache).frame(width: 0, height: 0)
            PreferencesPageHost(page: selection.active, cache: cache) { page in
                AnyView(DraftPage(page: page == .salary ? 0 : 1, probe: probe))
            }
        }.environment(\.locale, Locale(identifier: selection.language))
            .environment(\.timeZone, TimeZone(secondsFromGMT: 9 * 3600)!)
            .environment(\.brewVisualStyleOverride, .ink)
            .environment(\.isEnabled, false).font(.system(size: 15, design: .serif))
    }
}

private struct DraftPage: View {
    let page: Int
    let probe: DraftProbe
    @State private var text = "初始值"
    var body: some View {
        NativeDraft(page: page, text: $text, probe: probe)
            .onAppear { probe.appears[page, default: 0] += 1 }
    }
}

private struct NativeDraft: NSViewRepresentable {
    let page: Int
    @Binding var text: String
    let probe: DraftProbe
    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.delegate = context.coordinator; probe.fields[page] = field
        return field
    }
    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.text = $text; field.stringValue = text
        field.isEnabled = context.environment.isEnabled
        probe.locales[page] = context.environment.locale.identifier
        probe.timeZones[page] = context.environment.timeZone.secondsFromGMT()
        probe.inkStyles[page] = context.environment.brewVisualStyleOverride == .ink
        probe.reducedMotion[page] = context.environment.accessibilityReduceMotion
        probe.fonts[page] = context.environment.font != nil
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextField, context: Context) -> CGSize? {
        probe.measures[page, default: 0] += 1
        return CGSize(width: proposal.width ?? 300, height: proposal.height ?? 80)
    }
    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func controlTextDidChange(_ notification: Notification) {
            if let field = notification.object as? NSTextField { text.wrappedValue = field.stringValue }
        }
    }
}

private struct CacheCapturingPage: View {
    let cache: PreferencesPageCache
    var body: some View { Text("页面") }
}
