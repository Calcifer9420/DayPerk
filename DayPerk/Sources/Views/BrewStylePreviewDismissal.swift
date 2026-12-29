import AppKit
import SwiftUI

struct BrewStylePreviewDismissal: NSViewRepresentable {
    var dismiss: () -> Void

    func makeNSView(context: Context) -> BrewStylePreviewDismissalView {
        let view = BrewStylePreviewDismissalView()
        view.dismiss = dismiss
        return view
    }

    func updateNSView(_ view: BrewStylePreviewDismissalView, context: Context) {
        view.dismiss = dismiss
    }

    static func dismantleNSView(_ view: BrewStylePreviewDismissalView, coordinator: ()) {
        view.stopMonitoring()
    }
}

final class BrewStylePreviewDismissalView: NSView {
    var dismiss: () -> Void = {}
    private var clickMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var dismissed = false
    private weak var initialFocusWindow: NSWindow?
    private weak var previousInitialResponder: NSView?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var acceptsFirstResponder: Bool { true }

    static func containing(_ target: NSView) -> BrewStylePreviewDismissalView? {
        guard let window = target.window, let root = window.contentView else { return nil }
        let question = window.convertToScreen(target.convert(target.bounds, to: nil))
        let center = NSPoint(x: question.midX, y: question.midY)
        func candidates(in view: NSView) -> [BrewStylePreviewDismissalView] {
            guard !view.isHiddenOrHasHiddenAncestor else { return [] }
            return (view as? BrewStylePreviewDismissalView).map { [$0] } ?? view.subviews.flatMap { candidates(in: $0) }
        }
        return candidates(in: root).filter { $0.screenFrame?.contains(center) == true }.min {
            let first = $0.screenFrame ?? .zero, second = $1.screenFrame ?? .zero
            return first.width * first.height < second.width * second.height
        }
    }

    var screenFrame: NSRect? {
        guard let window, !visibleRect.isEmpty else { return nil }
        return window.convertToScreen(convert(visibleRect, to: nil))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopMonitoring()
        guard window != nil else { return }
        initialFocusWindow = window
        previousInitialResponder = window?.initialFirstResponder
        window?.initialFirstResponder = self
        window?.makeFirstResponder(self)
        dismissed = false
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            guard let self, let previewWindow = self.window, previewWindow.isVisible,
                  let eventWindow = event.window,
                  Self.isOutside(preview: self, eventWindow: eventWindow, location: event.locationInWindow) else { return event }
            self.dismissOnce()
            return nil
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
            object: nil, queue: .main) { [weak self] _ in
                guard self?.window?.attachedSheet == nil else { return }
                self?.dismissOnce()
            }
    }

    static func isOutside(preview: NSView, eventWindow: NSWindow, location: NSPoint) -> Bool {
        guard let previewWindow = preview.window, previewWindow.attachedSheet == nil else { return false }
        if eventWindow === previewWindow { return !preview.bounds.contains(preview.convert(location, from: nil)) }
        var parent = eventWindow.sheetParent ?? eventWindow.parent
        while let window = parent {
            if window === previewWindow { return false }
            parent = window.sheetParent ?? window.parent
        }
        return true
    }

    func stopMonitoring() {
        if initialFocusWindow?.initialFirstResponder === self {
            initialFocusWindow?.initialFirstResponder = previousInitialResponder
        }
        initialFocusWindow = nil
        previousInitialResponder = nil
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        clickMonitor = nil
        resignObserver = nil
    }

    private func dismissOnce() {
        guard !dismissed else { return }
        dismissed = true
        stopMonitoring()
        dismiss()
    }

    deinit {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
    }
}
