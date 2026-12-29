import AppKit
import SwiftUI

extension View {
    func withoutInitialFocus() -> some View { background(SheetInitialFocus()) }
}

struct SheetInitialFocus: NSViewRepresentable {
    func makeNSView(context: Context) -> SheetInitialFocusView { SheetInitialFocusView() }
    func updateNSView(_ view: SheetInitialFocusView, context: Context) {}
    static func dismantleNSView(_ view: SheetInitialFocusView, coordinator: ()) { view.stopObserving() }
}

final class SheetInitialFocusView: NSView {
    private var keyObserver: NSObjectProtocol?

    override var acceptsFirstResponder: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        guard let window else { return }
        window.initialFirstResponder = self
        window.makeFirstResponder(self)
        guard !window.isKeyWindow else { return }
        keyObserver = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification,
            object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                self.stopObserving()
                window.makeFirstResponder(self)
            }
        }
    }

    func stopObserving() {
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        keyObserver = nil
    }

    deinit {
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
    }
}
