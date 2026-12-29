import AppKit
import SwiftUI

final class BrewMenuRowView: NSView {
    var item: NSMenuItem? { enclosingMenuItem }
    private(set) var theme: BrewMenuTheme
    private(set) var highlighted = false
    private(set) var columnWidth: CGFloat = 0
    private var tracking: NSTrackingArea?
    private var pressArmed = false

    init(theme: BrewMenuTheme, width: CGFloat) {
        self.theme = theme
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 26))
        autoresizingMask = [.width]
        setAccessibilityElement(true); setAccessibilityRole(.menuItem)
    }

    required init?(coder: NSCoder) {
        let style = (coder.decodeObject(forKey: "BrewMenuStyle") as? String).flatMap(BrewVisualStyle.init(rawValue:)) ?? .custom
        let fallback = style.palette()
        func color(_ key: String, _ fallback: NSColor) -> NSColor { coder.decodeObject(of: NSColor.self, forKey: key) ?? fallback }
        theme = BrewMenuTheme(style: style, palette: BrewPalette(
            accent: color("BrewMenuAccent", fallback.nsColor), canvas: color("BrewMenuCanvas", fallback.canvasNSColor),
            surface: color("BrewMenuSurface", fallback.surfaceNSColor), sidebar: color("BrewMenuSidebar", fallback.sidebarNSColor),
            secondary: color("BrewMenuSecondary", fallback.secondaryNSColor), dark: coder.decodeBool(forKey: "BrewMenuDark")))
        columnWidth = coder.decodeDouble(forKey: "BrewMenuColumnWidth")
        super.init(coder: coder)
        autoresizingMask = [.width]
        setAccessibilityElement(true); setAccessibilityRole(.menuItem)
    }

    override func encode(with coder: NSCoder) {
        super.encode(with: coder)
        coder.encode(Double(columnWidth), forKey: "BrewMenuColumnWidth")
        coder.encode(theme.style.rawValue, forKey: "BrewMenuStyle")
        coder.encode(theme.palette.nsColor, forKey: "BrewMenuAccent")
        coder.encode(theme.palette.canvasNSColor, forKey: "BrewMenuCanvas")
        coder.encode(theme.palette.surfaceNSColor, forKey: "BrewMenuSurface")
        coder.encode(theme.palette.sidebarNSColor, forKey: "BrewMenuSidebar")
        coder.encode(theme.palette.secondaryNSColor, forKey: "BrewMenuSecondary")
        coder.encode(theme.palette.isDark, forKey: "BrewMenuDark")
    }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override func accessibilityLabel() -> String? { item?.title }
    override func accessibilityValue() -> Any? { item.map { $0.state == .on ? 1 : 0 } }
    override func isAccessibilityEnabled() -> Bool { item?.isEnabled == true }
    override func accessibilityPerformPress() -> Bool { activate() }

    func update(theme: BrewMenuTheme, width: CGFloat, columnWidth: CGFloat) {
        self.columnWidth = columnWidth
        self.theme = theme
        frame.size.width = width
        needsDisplay = true
    }

    func setHighlighted(_ value: Bool) {
        highlighted = value && item?.isEnabled == true
        if !highlighted { pressArmed = false }
        needsDisplay = true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { pressArmed = false }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        tracking = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        if let tracking { addTrackingArea(tracking) }
    }

    override func mouseEntered(with event: NSEvent) { setHighlighted(true) }
    override func mouseExited(with event: NSEvent) { setHighlighted(false) }
    override func mouseDown(with event: NSEvent) {
        pressArmed = event.type == .leftMouseDown && item?.isEnabled == true && bounds.contains(convert(event.locationInWindow, from: nil))
        setHighlighted(pressArmed)
    }
    override func mouseDragged(with event: NSEvent) {
        pressArmed = event.type == .leftMouseDragged && item?.isEnabled == true && bounds.contains(convert(event.locationInWindow, from: nil))
        setHighlighted(pressArmed)
    }
    override func mouseUp(with event: NSEvent) {
        let activatePress = pressArmed && bounds.contains(convert(event.locationInWindow, from: nil))
        pressArmed = false
        guard activatePress else { return }
        _ = activate()
    }

    @discardableResult func activate() -> Bool {
        guard let item, item.isEnabled, !item.hasSubmenu, let menu = item.menu, let action = item.action else { return false }
        let target = item.target
        menu.cancelTracking()
        return NSApp.sendAction(action, to: target, from: item)
    }

    static func columns(_ item: NSMenuItem) -> (duration: NSString, name: NSString)? {
        guard item.image != nil, let tab = item.title.firstIndex(of: "\t") else { return nil }
        let duration = String(item.title[..<tab])
        guard duration.count >= 8, (try? WorkDurationInput.parse(duration)) != nil else { return nil }
        return (duration as NSString, String(item.title[item.title.index(after: tab)...]) as NSString)
    }

    static func durationFont(_ font: NSFont) -> NSFont {
        .monospacedDigitSystemFont(ofSize: font.pointSize, weight: .medium)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let item, let context = NSGraphicsContext.current?.cgContext else { return }
        let palette = theme.palette
        palette.surfaceNSColor.setFill(); bounds.fill()
        let selected = highlighted && item.isEnabled
        if selected {
            context.addPath(BrewContour(style: theme.style, radius: 5).path(in: bounds.insetBy(dx: 2, dy: 1)).cgPath)
            context.setFillColor(palette.nsColor.cgColor); context.fillPath()
        }
        let color = item.isEnabled ? selected ? NSColor(palette.onAccent) : palette.nsColor : NSColor.disabledControlTextColor
        let base = BrewNativeMenuTheme.font(for: theme)
        let font = item.state == .on ? NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask) : base
        let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [.foregroundColor: color, .font: font, .paragraphStyle: paragraph]
        let columns = columnWidth > 0 ? Self.columns(item) : nil
        let iconX: CGFloat = columns == nil ? 28 : 12
        var inset = (item.image == nil ? 28.0 : iconX + 22) + CGFloat(item.indentationLevel) * 12
        if let image = item.image {
            let icon = image.isTemplate ? image.withSymbolConfiguration(.init(paletteColors: [color])) ?? image : image
            let frame = NSRect(x: iconX, y: (bounds.height - 16) / 2, width: 16, height: 16)
            icon.draw(in: frame, from: .zero, operation: .sourceOver, fraction: item.isEnabled ? 1 : 0.45, respectFlipped: true, hints: nil)
            if columns != nil {
                color.withAlphaComponent(0.28).setStroke()
                NSBezierPath(ovalIn: frame.insetBy(dx: 1, dy: 1)).stroke()
            }
        }
        if let columns {
            let digits = Self.durationFont(base)
            let align = NSMutableParagraphStyle()
            align.alignment = .right
            columns.duration.draw(in: NSRect(x: inset, y: (bounds.height - digits.ascender + digits.descender) / 2,
                width: columnWidth, height: digits.ascender - digits.descender + 2),
                withAttributes: [.font: digits, .foregroundColor: color, .paragraphStyle: align])
            inset += columnWidth + 14
        }
        let equivalent = keyEquivalent(item)
        let suffixWidth = equivalent.isEmpty ? item.hasSubmenu ? CGFloat(18) : 0 : (equivalent as NSString).size(withAttributes: attributes).width + 12
        (columns?.name ?? item.title as NSString).draw(in: NSRect(x: inset, y: (bounds.height - font.ascender + font.descender) / 2,
            width: max(0, bounds.width - inset - suffixWidth - 12), height: font.ascender - font.descender + 2), withAttributes: attributes)
        if item.state != .off {
            symbol(item.state == .on ? "checkmark" : "minus", color: color,
                frame: CGRect(x: 8, y: (bounds.height - 12) / 2, width: 12, height: 12))
        }
        if item.hasSubmenu {
            symbol("chevron.right", color: color, frame: CGRect(x: bounds.width - 16, y: (bounds.height - 10) / 2, width: 7, height: 10))
        } else if !equivalent.isEmpty {
            (equivalent as NSString).draw(at: NSPoint(x: bounds.width - suffixWidth, y: (bounds.height - font.ascender + font.descender) / 2), withAttributes: attributes)
        }
    }

    private func symbol(_ name: String, color: NSColor, frame: CGRect) {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(paletteColors: [color]))?
            .draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func keyEquivalent(_ item: NSMenuItem) -> String {
        guard !item.keyEquivalent.isEmpty else { return "" }
        let flags = item.keyEquivalentModifierMask
        return (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "")
            + (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "") + item.keyEquivalent.uppercased()
    }
}

final class BrewMenuThemeDelegate: NSObject, NSMenuDelegate {
    weak var original: (any NSMenuDelegate)?
    var theme: BrewMenuTheme

    init(original: (any NSMenuDelegate)?, theme: BrewMenuTheme) {
        self.original = original; self.theme = theme
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || original?.responds(to: selector) == true
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        original?.responds(to: selector) == true ? original : super.forwardingTarget(for: selector)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        original?.menuNeedsUpdate?(menu)
        BrewNativeMenuTheme.render(menu, theme: theme)
    }

    func menuWillOpen(_ menu: NSMenu) {
        original?.menuWillOpen?(menu)
        BrewNativeMenuTheme.render(menu, theme: theme)
    }

    func menuDidClose(_ menu: NSMenu) {
        original?.menuDidClose?(menu)
        for item in menu.items { (item.view as? BrewMenuRowView)?.setHighlighted(false) }
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        original?.menu?(menu, willHighlight: item)
        for candidate in menu.items { (candidate.view as? BrewMenuRowView)?.setHighlighted(candidate === item) }
    }
}
