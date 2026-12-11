import AppKit
import SwiftUI

struct GoalSheetOutsideDismissal: NSViewRepresentable {
    @Environment(\.dismiss) private var dismiss
    var onCancel: (() -> Void)? = nil
    var closesOnOtherWindows = true

    func makeNSView(context: Context) -> GoalSheetOutsideDismissalView {
        let view = GoalSheetOutsideDismissalView()
        view.onCancel = onCancel ?? { dismiss() }
        view.closesOnOtherWindows = closesOnOtherWindows
        return view
    }

    func updateNSView(_ view: GoalSheetOutsideDismissalView, context: Context) { view.onCancel = onCancel ?? { dismiss() }; view.closesOnOtherWindows = closesOnOtherWindows }
    static func dismantleNSView(_ view: GoalSheetOutsideDismissalView, coordinator: ()) { view.stopMonitoring() }
}

final class GoalSheetOutsideDismissalView: NSView {
    var onCancel: () -> Void = {}
    var closesOnOtherWindows = true
    private var monitor: Any?
    private var globalMonitor: Any?
    private var didCancel = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopMonitoring()
        didCancel = false
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
        if closesOnOtherWindows {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                self?.cancelFromAnotherApplication()
            }
        }
    }

    func handle(_ event: NSEvent) -> NSEvent? {
        guard !didCancel, !isHiddenOrHasHiddenAncestor, let sheet = window,
              let parent = sheet.sheetParent, parent.attachedSheet === sheet, sheet.attachedSheet == nil,
              let eventWindow = event.window else { return event }
        var ancestor: NSWindow? = parent
        var belongsToSheet = eventWindow === sheet
        var root = parent
        while let current = ancestor {
            belongsToSheet = belongsToSheet || eventWindow === current
            root = current
            ancestor = current.sheetParent
        }
        if closesOnOtherWindows {
            var child: NSWindow? = eventWindow.parent
            while let current = child {
                if current === sheet { return event }
                child = current.parent
            }
            if eventWindow.level >= .popUpMenu || eventWindow is NSColorPanel { return event }
            return cancelIfOutside(eventWindow.convertPoint(toScreen: event.locationInWindow)) ? nil : event
        }
        guard belongsToSheet else { return event }
        let point = eventWindow.convertPoint(toScreen: event.locationInWindow)
        guard Self.isOutside(sheet: sheet.frame, parent: root.frame, point: point) else { return event }
        cancel()
        return nil
    }

    @discardableResult func cancelIfOutside(_ point: NSPoint) -> Bool {
        guard !didCancel, !isHiddenOrHasHiddenAncestor, let sheet = window, sheet.sheetParent?.attachedSheet === sheet,
              sheet.attachedSheet == nil, !sheet.frame.contains(point) else { return false }
        cancel()
        return true
    }

    @discardableResult func cancelFromAnotherApplication() -> Bool {
        guard closesOnOtherWindows, !didCancel, !isHiddenOrHasHiddenAncestor, let sheet = window,
              sheet.sheetParent?.attachedSheet === sheet, sheet.attachedSheet == nil else { return false }
        cancel()
        return true
    }

    private func cancel() {
        didCancel = true
        stopMonitoring()
        onCancel()
    }

    static func isOutside(sheet: NSRect, parent: NSRect, point: NSPoint) -> Bool {
        parent.contains(point) && !sheet.contains(point)
    }

    func stopMonitoring() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        monitor = nil; globalMonitor = nil
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
    }
}
