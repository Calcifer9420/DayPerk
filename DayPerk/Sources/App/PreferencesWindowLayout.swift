import AppKit

enum PreferencesWindowLayout {
    static let defaultSize = NSSize(width: 980, height: 820)
    static let minimumSize = NSSize(width: 900, height: 740)
    static let sidebarWidth: CGFloat = 164

    static func install(_ view: NSView, in window: NSWindow, appearance: NSAppearance? = AppearanceSettings.shared.palette.appKitAppearance) {
        let frame = window.frame
        window.appearance = appearance
        let container = PreferencesWindowContainer(frame: window.contentView?.bounds ?? NSRect(origin: .zero, size: defaultSize))
        container.focusRingType = .none
        view.translatesAutoresizingMaskIntoConstraints = true
        view.autoresizingMask = [.width, .height]
        view.frame = container.bounds
        container.addSubview(view)
        window.contentViewController = nil
        window.contentView = container
        window.initialFirstResponder = container
        resetFocus(in: window)
        window.setFrame(frame, display: false)
    }

    static func resetFocus(in window: NSWindow) {
        window.makeFirstResponder(window.contentView as? PreferencesWindowContainer)
    }
}

final class PreferencesWindowContainer: NSView {
    override var acceptsFirstResponder: Bool { true }
}
