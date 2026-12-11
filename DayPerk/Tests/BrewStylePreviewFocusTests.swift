import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewStylePreviewFocusTests {
    @Test func previewTakesInitialFocusAndPreservesIntentionalEditing() {
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 300, height: 180),
            styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let root = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 180))
        let field = NSTextField(frame: CGRect(x: 10, y: 10, width: 180, height: 24))
        root.addSubview(field); window.contentView = root
        window.initialFirstResponder = field
        let scope = BrewStylePreviewDismissalView(frame: root.bounds)
        root.addSubview(scope)
        defer { scope.stopMonitoring(); window.contentView = nil; window.close() }
        #expect(window.initialFirstResponder === scope)
        #expect(window.firstResponder === scope)
        #expect(window.makeFirstResponder(field))
        let editor = window.firstResponder
        scope.dismiss = {}
        root.layoutSubtreeIfNeeded()
        #expect(window.firstResponder === editor)
        scope.stopMonitoring()
        #expect(window.initialFirstResponder === field)
        #expect(window.firstResponder === editor)
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @Test func nativePreviewDoesNotBeginEditingDuringItsFirstLayout() async throws {
        for style in [BrewVisualStyle.ink, .artDeco, .cubism] {
            let host = NSHostingView(rootView: BrewStylePreviewView(style: style))
            host.frame = CGRect(x: 0, y: 0, width: 900, height: 740)
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 900, height: 740),
                styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            #expect(window.initialFirstResponder is BrewStylePreviewDismissalView)
            #expect(!(window.firstResponder is NSTextView) && !(window.firstResponder is NSTextField))
            #expect(!window.isVisible && !window.isKeyWindow)
        }
    }
}
