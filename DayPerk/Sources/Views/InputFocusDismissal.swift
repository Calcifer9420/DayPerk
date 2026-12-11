import AppKit
import SwiftUI

struct InputFocusDismissal: NSViewRepresentable {
    func makeNSView(context: Context) -> FocusDismissalView { FocusDismissalView() }
    func updateNSView(_ view: FocusDismissalView, context: Context) {}
    static func dismantleNSView(_ view: FocusDismissalView, coordinator: ()) { view.stopMonitoring() }
}

final class FocusDismissalView: NSView {
    private var monitor: Any?
    private var closeObserver: NSObjectProtocol?
    private var generation = 0

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopMonitoring()
        guard let window else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.handleMouseDown(event) ?? event
        }
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification,
            object: window, queue: .main) { [weak self] _ in self?.stopMonitoring() }
    }

    func handleMouseDown(_ event: NSEvent) -> NSEvent {
        guard let window, event.window === window, !isHiddenOrHasHiddenAncestor,
              bounds.intersection(visibleRect).contains(convert(event.locationInWindow, from: nil)) else { return event }
        generation += 1
        let pendingGeneration = generation
        guard let responder = window.firstResponder as? NSView,
              let client = Self.textClient(responder), !client.hasMarkedText(),
              client.selectedRange().location != NSNotFound else { return event }
        let editingRect = Self.editingRect(responder)
        guard !editingRect.contains(event.locationInWindow),
              !Self.targetsControl(event, window: window) else { return event }
        let delegate = (responder as? NSTextView)?.delegate as AnyObject?
        RunLoop.main.perform(inModes: [.default]) { [weak self, weak window, weak responder] in
            guard let self, let window, let responder, self.window === window,
                  self.generation == pendingGeneration, window.firstResponder === responder,
                  !self.isHiddenOrHasHiddenAncestor, responder.window === window,
                  let currentClient = Self.textClient(responder), !currentClient.hasMarkedText(),
                  currentClient as AnyObject === client as AnyObject,
                  (responder as? NSTextView)?.delegate as AnyObject? === delegate,
                  Self.editingRect(responder) == editingRect else { return }
            PreferencesWindowLayout.resetFocus(in: window)
        }
        return event
    }

    func stopMonitoring() {
        generation += 1
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
        monitor = nil; closeObserver = nil
    }

    private static func textClient(_ view: NSView) -> (any NSTextInputClient)? {
        if let text = view as? NSTextView, !text.isEditable { return nil }
        return view as? NSTextInputClient ?? view.inputContext?.client
    }

    private static func editingRect(_ responder: NSView) -> NSRect {
        if let text = responder as? NSTextView, text.isFieldEditor,
           let field = text.delegate as? NSTextField, field.currentEditor() === text {
            return field.convert(field.bounds, to: nil)
        }
        if responder is NSTextView { return responder.convert(responder.bounds.intersection(responder.visibleRect), to: nil) }
        guard let window = responder.window, let client = textClient(responder) else { return .zero }
        return window.convertFromScreen(client.firstRect(forCharacterRange: client.selectedRange(), actualRange: nil))
    }

    private static func targetsControl(_ event: NSEvent, window: NSWindow) -> Bool {
        guard let content = window.contentView else { return false }
        var view = content.hitTest(content.convert(event.locationInWindow, from: nil))
        while let candidate = view {
            if candidate is NSTextField || candidate is NSTextView || candidate is NSDatePicker || candidate is NSPopUpButton { return true }
            view = candidate.superview
        }
        let point = window.convertPoint(toScreen: event.locationInWindow)
        var element = content.accessibilityHitTest(point) as? NSAccessibilityProtocol
        for _ in 0 ..< 8 {
            guard let current = element else { break }
            if let role = current.accessibilityRole(), [.textField, .textArea, .comboBox, .popUpButton].contains(role),
               current.accessibilityFrame().contains(point) { return true }
            element = current.accessibilityParent() as? NSAccessibilityProtocol
        }
        return false
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let closeObserver { NotificationCenter.default.removeObserver(closeObserver) }
    }
}
