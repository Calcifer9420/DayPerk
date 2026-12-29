import AppKit
import SwiftUI

final class PreferencesNavigation: ObservableObject {
    @Published var page: PreferencePage
    init(page: PreferencePage = .salary) { self.page = page }
}

@MainActor final class PreferencesPageCache: ObservableObject {
    static let retainedPages = 3
    private var hosts: [PreferencePage: PreferencesPageHostingView] = [:]
    private var recent: [PreferencePage] = []

    var cachedPages: Set<PreferencePage> { Set(hosts.keys) }

    func removeAll() { hosts.removeAll(); recent.removeAll() }

    func host(for page: PreferencePage, content: AnyView, environment: EnvironmentValues) -> PreferencesPageHostingView {
        if page != .statistics { hosts.removeValue(forKey: .statistics) }
        let host = hosts[page] ?? PreferencesPageHostingView(rootView: AnyView(EmptyView()))
        host.rootView = AnyView(content.environment(\.self, environment)
            .overlayPreferenceValue(PanelAreaAnchors.self) { [weak host] anchors in
                GeometryReader { geometry in
                    let _ = { host?.panelAreaFrames = anchors.mapValues { geometry[$0] } }()
                    Color.clear.allowsHitTesting(false).accessibilityHidden(true)
                }
            })
        host.sizingOptions = []; host.safeAreaRegions = []
        hosts[page] = host
        recent.removeAll { $0 == page || hosts[$0] == nil }
        recent.append(page)
        while recent.count > Self.retainedPages { hosts.removeValue(forKey: recent.removeFirst()) }
        return host
    }
}

final class PreferencesPageHostingView: NSHostingView<AnyView> {
    var panelAreaFrames: [String: CGRect] = [:]
}

struct PreferencesPageHost: NSViewRepresentable {
    let page: PreferencePage
    let cache: PreferencesPageCache
    var content: (PreferencePage) -> AnyView

    func makeNSView(context: Context) -> PreferencesPageContainer { PreferencesPageContainer() }

    func updateNSView(_ container: PreferencesPageContainer, context: Context) {
        let host = cache.host(for: page, content: content(page), environment: context.environment)
        container.show(host)
    }

    static func dismantleNSView(_ container: PreferencesPageContainer, coordinator: ()) {
        container.subviews.first?.removeFromSuperview()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PreferencesPageContainer, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 1000, height: 600))
    }
}

final class PreferencesPageContainer: NSView {
    override var isFlipped: Bool { true }

    func show(_ host: NSView) {
        if subviews.first !== host {
            subviews.first?.removeFromSuperview()
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            addSubview(host)
            if let window { PreferencesWindowLayout.resetFocus(in: window) }
        } else if host.frame != bounds { host.frame = bounds }
    }
}

struct PreferencesPageLifetime: NSViewRepresentable {
    let cache: PreferencesPageCache
    func makeNSView(context: Context) -> PreferencesPageLifetimeView { PreferencesPageLifetimeView(cache: cache) }
    func updateNSView(_ view: PreferencesPageLifetimeView, context: Context) { view.cache = cache }
    static func dismantleNSView(_ view: PreferencesPageLifetimeView, coordinator: ()) { view.cache?.removeAll() }
}

final class PreferencesPageLifetimeView: NSView {
    weak var cache: PreferencesPageCache?
    private var closeObserver: NSObjectProtocol?
    init(cache: PreferencesPageCache) { self.cache = cache; super.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        closeObserver = nil
        if let window {
            closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification,
                object: window, queue: .main) { [weak self] _ in self?.cache?.removeAll() }
        }
    }
    deinit { if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) } }
}
