import AppKit
import SwiftUI

struct BrewMenuTheme {
    var style: BrewVisualStyle
    var palette: BrewPalette
}

struct BrewMenuPointerExit {
    var openingPoint: NSPoint
    private(set) var isArmed = false
    private(set) var outsideSince: TimeInterval?

    mutating func shouldDismiss(location: NSPoint, frames: [NSRect], now: TimeInterval) -> Bool {
        guard location.x.isFinite, location.y.isFinite, now.isFinite, !frames.isEmpty else {
            outsideSince = nil
            return false
        }
        if hypot(location.x - openingPoint.x, location.y - openingPoint.y) > 2 { isArmed = true }
        if frames.contains(where: { $0.insetBy(dx: -5, dy: -5).contains(location) }) {
            outsideSince = nil
            return false
        }
        guard isArmed else { return false }
        if let outsideSince { return now - outsideSince >= 0.18 }
        outsideSince = now
        return false
    }
}

enum BrewNativeMenuTheme {
    static func apply(_ menu: NSMenu, style: BrewVisualStyle, palette: BrewPalette) {
        let theme = BrewMenuTheme(style: style, palette: palette)
        BrewMenuThemeCoordinator.shared.remember(theme, for: menu)
        render(menu, theme: theme)
    }

    static func render(_ menu: NSMenu, theme: BrewMenuTheme) {
        menu.appearance = NSAppearance(named: theme.palette.scheme == .dark ? .darkAqua : .aqua)
        BrewMenuThemeCoordinator.shared.installDelegate(for: menu, theme: theme)
        let font = font(for: theme)
        var width = max(140, menu.minimumWidth)
        var columnWidth: CGFloat = 0
        var nameWidth: CGFloat = 0
        for item in menu.items {
            if let columns = BrewMenuRowView.columns(item) {
                let digits = BrewMenuRowView.durationFont(font)
                columnWidth = max(columnWidth, ceil(columns.duration.size(withAttributes: [.font: digits]).width))
                nameWidth = max(nameWidth, ceil(columns.name.size(withAttributes: [.font: font]).width))
            } else {
                width = max(width, (item.title as NSString).size(withAttributes: [.font: font]).width + (item.image == nil ? 72 : 94))
            }
        }
        if columnWidth > 0 {
            width = max(width, columnWidth + min(300, max(92, nameWidth)) + 64)
        }
        for item in menu.items where !item.isSeparatorItem {
            if item.view is BrewMenuRowView, !isStandardItem(item) { item.view = nil }
            if isStandardItem(item) {
                item.attributedTitle = nil
                let row = item.view as? BrewMenuRowView ?? BrewMenuRowView(theme: theme, width: width)
                row.update(theme: theme, width: width, columnWidth: columnWidth)
                if item.view == nil { item.view = row }
            } else {
                item.view?.appearance = menu.appearance
            }
            if let submenu = item.submenu { render(submenu, theme: theme) }
        }
    }

    private static func isStandardItem(_ item: NSMenuItem) -> Bool {
        guard item.view == nil || item.view is BrewMenuRowView, !item.hasSubmenu, !item.isAlternate,
              !item.title.isEmpty, !item.isSectionHeader else { return false }
        guard let title = item.attributedTitle else { return true }
        guard title.string == item.title else { return false }
        let supported: Set<NSAttributedString.Key> = [.font, .foregroundColor, .paragraphStyle]
        var plain = true
        title.enumerateAttributes(in: NSRange(location: 0, length: title.length)) { attributes, _, _ in
            if !Set(attributes.keys).isSubset(of: supported) { plain = false }
        }
        return plain
    }

    static func font(for theme: BrewMenuTheme) -> NSFont {
        let base = NSFont.menuFont(ofSize: 0)
        return switch theme.style.skin.fontDesign {
        case .monospaced: NSFont.monospacedSystemFont(ofSize: base.pointSize, weight: .regular)
        case .serif: base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: base.pointSize) } ?? base
        case .rounded: base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: base.pointSize) } ?? base
        default: base
        }
    }
}

final class BrewMenuThemeAnchor: NSView {
    var theme: BrewMenuTheme?
    var isPreviewScope = false
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        BrewMenuThemeCoordinator.shared.register(self)
    }
}

private struct BrewMenuThemeRegistration: NSViewRepresentable {
    var theme: BrewMenuTheme
    var isPreviewScope = false
    func makeNSView(context: Context) -> BrewMenuThemeAnchor {
        let view = BrewMenuThemeAnchor(); view.theme = theme; view.isPreviewScope = isPreviewScope
        return view
    }
    func updateNSView(_ view: BrewMenuThemeAnchor, context: Context) {
        view.theme = theme; view.isPreviewScope = isPreviewScope
        BrewMenuThemeCoordinator.shared.register(view)
    }
    static func dismantleNSView(_ view: BrewMenuThemeAnchor, coordinator: ()) {
        BrewMenuThemeCoordinator.shared.unregister(view)
    }
}

private struct BrewMenuThemeModifier: ViewModifier {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewVisualStyleOverride) private var styleOverride
    @Environment(\.brewPaletteOverride) private var paletteOverride
    func body(content: Content) -> some View {
        content.background(BrewMenuThemeRegistration(theme: BrewMenuTheme(style: styleOverride ?? appearance.style,
            palette: paletteOverride ?? appearance.palette)).allowsHitTesting(false).accessibilityHidden(true))
    }
}

extension View {
    func brewMenuTheme() -> some View { modifier(BrewMenuThemeModifier()) }
    func brewPreviewMenuTheme(style: BrewVisualStyle, palette: BrewPalette) -> some View {
        background(BrewMenuThemeRegistration(theme: BrewMenuTheme(style: style, palette: palette), isPreviewScope: true)
            .allowsHitTesting(false).accessibilityHidden(true))
    }
}

final class BrewMenuThemeCoordinator {
    static let shared = BrewMenuThemeCoordinator()
    private final class WeakAnchor {
        weak var value: BrewMenuThemeAnchor?
        init(_ value: BrewMenuThemeAnchor) { self.value = value }
    }
    private final class WeakMenuTheme {
        weak var value: NSMenu?
        var theme: BrewMenuTheme
        var delegate: BrewMenuThemeDelegate?
        init(_ value: NSMenu, theme: BrewMenuTheme) { self.value = value; self.theme = theme }
    }
    private var anchors: [WeakAnchor] = []
    private var themesByMenu: [ObjectIdentifier: WeakMenuTheme] = [:]
    private var trackingMenus: [ObjectIdentifier] = []
    private var beginObserver: NSObjectProtocol?
    private var endObserver: NSObjectProtocol?
    private var eventMonitor: Any?
    private var confirmationObserver: CFRunLoopObserver?
    private var pointerTimer: Timer?
    private var pointerExit: BrewMenuPointerExit?
    private var confirmationGeneration = 0
    private var confirmationReady = false
    private var readingConfirmation = false
    private static let confirmationPeekMode = RunLoop.Mode("app.dayperk.menu-confirmation.peek")
    var isMonitoringMenuConfirmations: Bool { confirmationObserver != nil }
    private var pendingTheme: BrewMenuTheme?
    private weak var pendingWindow: NSWindow?
    private var pendingAt = Date.distantPast

    private init() {
        beginObserver = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let menu = note.object as? NSMenu else { return }
            let theme = self.activePreviewTheme() ?? self.rememberedTheme(for: menu)
                ?? menu.supermenu.flatMap { self.rememberedTheme(for: $0) }
                ?? self.currentTheme()
            self.remember(theme, for: menu)
            BrewNativeMenuTheme.render(menu, theme: theme)
            self.trackingMenus.removeAll { $0 == ObjectIdentifier(menu) }
            self.trackingMenus.append(ObjectIdentifier(menu))
            self.startMenuConfirmations()
            self.startMenuPointerDismissal()
        }
        endObserver = NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] note in
            guard let menu = note.object as? NSMenu else { return }
            self?.finish(menu)
        }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            self?.recordSource(event)
            return event
        }
    }

    func register(_ view: BrewMenuThemeAnchor) {
        anchors.removeAll { $0.value == nil || $0.value === view }
        if view.window != nil { anchors.append(WeakAnchor(view)) }
    }

    func unregister(_ view: BrewMenuThemeAnchor) {
        anchors.removeAll { $0.value == nil || $0.value === view }
    }

    func remember(_ theme: BrewMenuTheme, for menu: NSMenu) {
        themesByMenu = themesByMenu.filter { $0.value.value != nil }
        if let entry = themesByMenu[ObjectIdentifier(menu)], entry.value === menu { entry.theme = theme }
        else { themesByMenu[ObjectIdentifier(menu)] = WeakMenuTheme(menu, theme: theme) }
    }

    func installDelegate(for menu: NSMenu, theme: BrewMenuTheme) {
        remember(theme, for: menu)
        guard let entry = themesByMenu[ObjectIdentifier(menu)] else { return }
        if let delegate = entry.delegate, menu.delegate === delegate { delegate.theme = theme; return }
        let delegate = BrewMenuThemeDelegate(original: menu.delegate, theme: theme)
        entry.delegate = delegate; menu.delegate = delegate
    }

    private func finish(_ menu: NSMenu) {
        trackingMenus.removeAll { $0 == ObjectIdentifier(menu) }
        if trackingMenus.isEmpty { stopMenuConfirmations() }
        guard let entry = themesByMenu.removeValue(forKey: ObjectIdentifier(menu)) else { return }
        if let delegate = entry.delegate, menu.delegate === delegate { menu.delegate = delegate.original }
        for item in menu.items { (item.view as? BrewMenuRowView)?.setHighlighted(false) }
    }

    func handleMenuConfirmation(_ event: NSEvent) -> Bool {
        guard let row = confirmationRow(for: event) else { return false }
        guard !event.isARepeat else { return true }
        trackingMenus.removeAll()
        stopMenuConfirmations()
        _ = row.activate()
        return true
    }

    private func confirmationRow(for event: NSEvent) -> BrewMenuRowView? {
        guard event.type == .keyDown, [UInt16(36), 76, 49].contains(event.keyCode),
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              let identifier = trackingMenus.last,
              let root = themesByMenu[identifier]?.value else { return nil }
        var menu = root
        var visited = Set<ObjectIdentifier>()
        while visited.insert(ObjectIdentifier(menu)).inserted {
            guard let item = menu.highlightedItem, item.isEnabled else { return nil }
            if let submenu = item.submenu { menu = submenu; continue }
            guard item.action != nil, let row = item.view as? BrewMenuRowView, row.item === item else { return nil }
            return row
        }
        return nil
    }

    private func startMenuConfirmations() {
        confirmationReady = false
        confirmationGeneration += 1
        let generation = confirmationGeneration
        if confirmationObserver == nil {
            confirmationObserver = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeSources.rawValue, true, 0) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.readTrackingConfirmation() }
            }
            if let confirmationObserver {
                CFRunLoopAddObserver(CFRunLoopGetMain(), confirmationObserver, CFRunLoopMode(RunLoop.Mode.eventTracking.rawValue as CFString))
            }
        }
        RunLoop.main.perform(inModes: [.eventTracking]) { [weak self] in
            guard let self, self.confirmationObserver != nil, self.confirmationGeneration == generation else { return }
            self.confirmationReady = true
        }
        CFRunLoopWakeUp(CFRunLoopGetMain())
    }

    private func stopMenuConfirmations() {
        confirmationReady = false
        confirmationGeneration += 1
        if let confirmationObserver {
            CFRunLoopRemoveObserver(CFRunLoopGetMain(), confirmationObserver, CFRunLoopMode(RunLoop.Mode.eventTracking.rawValue as CFString))
        }
        confirmationObserver = nil
        pointerTimer?.invalidate()
        pointerTimer = nil
        pointerExit = nil
    }

    private func startMenuPointerDismissal() {
        guard pointerTimer == nil else { return }
        pointerExit = BrewMenuPointerExit(openingPoint: NSEvent.mouseLocation)
        let timer = Timer(timeInterval: 0.06, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.readMenuPointer() }
        }
        pointerTimer = timer
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .common)
    }

    private func readMenuPointer() {
        let menus = trackingMenus.compactMap { themesByMenu[$0]?.value }
        let frames = Self.visibleMenuFrames(from: menus)
        guard pointerExit?.shouldDismiss(location: NSEvent.mouseLocation, frames: frames,
            now: ProcessInfo.processInfo.systemUptime) == true else { return }
        pointerTimer?.invalidate()
        pointerTimer = nil
        pointerExit = nil
        for menu in menus.reversed() { menu.cancelTracking() }
    }

    static func visibleMenuFrames(from menus: [NSMenu]) -> [NSRect] {
        var visited = Set<ObjectIdentifier>()
        var windows = Set<Int>()
        var frames: [NSRect] = []
        func collect(_ menu: NSMenu) {
            guard visited.insert(ObjectIdentifier(menu)).inserted else { return }
            for item in menu.items {
                if let window = item.view?.window, window.isVisible, windows.insert(window.windowNumber).inserted {
                    frames.append(window.frame)
                }
                if let submenu = item.submenu { collect(submenu) }
            }
        }
        for menu in menus { collect(menu) }
        return frames
    }

    private func readTrackingConfirmation() {
        guard confirmationReady, !readingConfirmation else { return }
        readingConfirmation = true
        defer { readingConfirmation = false }
        guard let candidate = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: Self.confirmationPeekMode, dequeue: false),
              confirmationRow(for: candidate) != nil,
              let event = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: Self.confirmationPeekMode, dequeue: true) else { return }
        _ = handleMenuConfirmation(event)
    }

    private func rememberedTheme(for menu: NSMenu) -> BrewMenuTheme? {
        guard let entry = themesByMenu[ObjectIdentifier(menu)], entry.value === menu else { return nil }
        return entry.theme
    }

    private func recordSource(_ event: NSEvent) {
        guard let window = event.window else { return }
        pendingTheme = nil; pendingWindow = window; pendingAt = Date()
        let candidates = anchors.compactMap(\.value).filter { $0.window === window && !$0.isHiddenOrHasHiddenAncestor }
        if event.type != .keyDown {
            pendingTheme = candidates.last { $0.bounds.contains($0.convert(event.locationInWindow, from: nil)) }?.theme
        }
        if pendingTheme == nil { pendingTheme = candidates.last?.theme }
    }

    func currentTheme() -> BrewMenuTheme {
        if let theme = activePreviewTheme() { return theme }
        let window = activeThemeWindow(for: NSApp.keyWindow ?? NSApp.mainWindow)
        if Date().timeIntervalSince(pendingAt) < 2, pendingWindow === window, let pendingTheme { return pendingTheme }
        return theme(for: window)
    }

    func theme(for window: NSWindow?) -> BrewMenuTheme {
        let window = activeThemeWindow(for: window)
        if let theme = anchors.compactMap(\.value).last(where: { $0.window === window && !$0.isHiddenOrHasHiddenAncestor })?.theme { return theme }
        return BrewMenuTheme(style: AppearanceSettings.shared.style, palette: AppearanceSettings.shared.palette)
    }

    private func activeThemeWindow(for window: NSWindow?) -> NSWindow? {
        var current = window
        while let sheet = current?.attachedSheet { current = sheet }
        return current
    }

    private func activePreviewTheme() -> BrewMenuTheme? {
        anchors.compactMap(\.value).last(where: {
            $0.isPreviewScope && $0.window?.isVisible == true && !$0.isHiddenOrHasHiddenAncestor
        })?.theme
    }
}
