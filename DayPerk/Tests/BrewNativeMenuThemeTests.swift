import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor struct BrewNativeMenuThemeTests {
    @Test func confirmationComesFromTheTrackingRunLoopQueueAndStopsOnSelection() throws {
        let menu = MenuThemeHighlightedMenu(); menu.autoenablesItems = false
        let target = MenuThemeActionTarget()
        let item = NSMenuItem(title: "Queue", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "")
        item.target = target; menu.addItem(item); menu.candidate = item
        BrewNativeMenuTheme.apply(menu, style: .anime, palette: BrewVisualStyle.anime.palette())
        let coordinator = BrewMenuThemeCoordinator.shared
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        defer { NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu) }
        #expect(coordinator.isMonitoringMenuConfirmations)
        NSApp.postEvent(try confirmationEvent(36), atStart: true)
        let mouse = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: .zero, modifierFlags: [], timestamp: 1,
            windowNumber: 0, context: nil, eventNumber: 99, clickCount: 0, pressure: 0))
        NSApp.postEvent(mouse, atStart: true)
        let blockedUntil = Date().addingTimeInterval(0.02)
        while Date() < blockedUntil { _ = RunLoop.main.run(mode: .eventTracking, before: blockedUntil) }
        #expect(target.count == 0)
        let peekMode = RunLoop.Mode("app.dayperk.tests.menu-queue-peek")
        let queued = NSApp.nextEvent(matching: .any, until: .distantPast, inMode: peekMode, dequeue: true)
        #expect(queued?.type == .mouseMoved && queued?.eventNumber == 99)
        let deadline = Date().addingTimeInterval(0.25)
        while target.count == 0 && Date() < deadline {
            _ = RunLoop.main.run(mode: .eventTracking, before: deadline)
        }
        #expect(target.count == 1 && target.sender === item)
        #expect(!coordinator.isMonitoringMenuConfirmations)
    }

    @Test func rootTrackingNotificationCanConfirmTheHighlightedSubmenuLeaf() throws {
        let root = MenuThemeHighlightedMenu(); root.autoenablesItems = false
        let child = MenuThemeHighlightedMenu(); child.autoenablesItems = false
        let parent = NSMenuItem(title: "Submenu", action: nil, keyEquivalent: "")
        parent.submenu = child; root.addItem(parent); root.candidate = parent
        let target = MenuThemeActionTarget()
        let leaf = NSMenuItem(title: "Leaf", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "")
        leaf.target = target; child.addItem(leaf); child.candidate = leaf
        BrewNativeMenuTheme.apply(root, style: .anime, palette: BrewVisualStyle.anime.palette())
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: root)
        defer { NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: root) }
        #expect(parent.view == nil && leaf.view is BrewMenuRowView)
        let coordinator = BrewMenuThemeCoordinator.shared
        #expect(try coordinator.handleMenuConfirmation(confirmationEvent(36)))
        #expect(target.count == 1 && target.sender === leaf)
    }

    @Test func trackingMenuConfirmKeysActivateTheHighlightedOwnedRowExactlyOnce() throws {
        for code in [UInt16(36), 76, 49] {
            let menu = MenuThemeHighlightedMenu(); menu.autoenablesItems = false
            let target = MenuThemeActionTarget()
            let item = NSMenuItem(title: "Language", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "")
            item.target = target; menu.addItem(item); menu.candidate = item
            BrewNativeMenuTheme.apply(menu, style: .anime, palette: BrewVisualStyle.anime.palette())
            let coordinator = BrewMenuThemeCoordinator.shared
            let key = try confirmationEvent(code)
            #expect(!coordinator.handleMenuConfirmation(key))
            NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
            defer { NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu) }
            #expect(coordinator.handleMenuConfirmation(key) && target.count == 1 && target.sender === item)
            #expect(!coordinator.handleMenuConfirmation(key) && target.count == 1)
        }
    }

    @Test func menuConfirmationLeavesDisabledSubmenusAndOtherKeysOnTheNativePath() throws {
        let menu = MenuThemeHighlightedMenu(); menu.autoenablesItems = false
        let target = MenuThemeActionTarget()
        let item = NSMenuItem(title: "Language", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "")
        item.target = target; menu.addItem(item); menu.candidate = item
        BrewNativeMenuTheme.apply(menu, style: .anime, palette: BrewVisualStyle.anime.palette())
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        defer { NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu) }
        let coordinator = BrewMenuThemeCoordinator.shared
        item.isEnabled = false
        #expect(!(try coordinator.handleMenuConfirmation(confirmationEvent(36))))
        item.isEnabled = true; item.submenu = NSMenu()
        #expect(!(try coordinator.handleMenuConfirmation(confirmationEvent(36))))
        item.submenu = nil
        for code in [UInt16(125), 126, 53, 0] {
            #expect(!(try coordinator.handleMenuConfirmation(confirmationEvent(code))))
        }
        #expect(!(try coordinator.handleMenuConfirmation(confirmationEvent(36, modifiers: [.command]))))
        #expect(try coordinator.handleMenuConfirmation(confirmationEvent(36, repeatKey: true)))
        #expect(target.count == 0)
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu)
        #expect(!(try coordinator.handleMenuConfirmation(confirmationEvent(36))))
        #expect(target.count == 0)
    }

    private func confirmationEvent(_ code: UInt16, modifiers: NSEvent.ModifierFlags = [], repeatKey: Bool = false) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 1, windowNumber: 0,
            context: nil, characters: code == 49 ? " " : "\r", charactersIgnoringModifiers: code == 49 ? " " : "\r", isARepeat: repeatKey, keyCode: code))
    }

    @Test func openingMouseReleaseDoesNotSelectAndOnlyAnArmedClickOrDragActivates() throws {
        let menu = NSMenu(); menu.autoenablesItems = false
        let target = MenuThemeActionTarget()
        let item = NSMenuItem(title: "Language", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "")
        item.target = target; menu.addItem(item)
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        let row = try #require(item.view as? BrewMenuRowView)
        func event(_ type: NSEvent.EventType, inside: Bool = true) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: type, location: inside ? NSPoint(x: 20, y: 13) : NSPoint(x: -20, y: -20),
                modifierFlags: [], timestamp: 1, windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
        }
        let up = try event(.leftMouseUp), down = try event(.leftMouseDown)
        row.setHighlighted(true)
        row.mouseUp(with: up)
        #expect(target.count == 0)
        row.mouseDown(with: down); row.mouseUp(with: up)
        #expect(target.count == 1 && target.sender === item)
        row.mouseUp(with: up)
        #expect(target.count == 1)
        row.mouseDown(with: down); row.mouseUp(with: try event(.leftMouseUp, inside: false))
        #expect(target.count == 1)
        row.mouseDown(with: down); row.setHighlighted(false); row.mouseUp(with: up)
        #expect(target.count == 1)
        row.mouseDragged(with: try event(.leftMouseDragged)); row.mouseUp(with: up)
        #expect(target.count == 2)
        item.isEnabled = false
        row.mouseDown(with: down); row.mouseUp(with: up)
        #expect(target.count == 2)
    }

    @Test func keyboardHighlightRoundTripRedrawsReadableTextAndThemedFeedback() throws {
        let menu = NSMenu(); menu.autoenablesItems = false
        let first = NSMenuItem(title: "简体中文 Français", action: nil, keyEquivalent: "")
        let second = NSMenuItem(title: "繁體中文 Deutsch", action: nil, keyEquivalent: "")
        menu.addItem(first); menu.addItem(second)
        let palette = BrewVisualStyle.cyberpunk.palette()
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: palette)
        let row = try #require(first.view as? BrewMenuRowView)
        let other = try #require(second.view as? BrewMenuRowView)
        _ = try renderedPixels(row)
        let before = try renderedPixels(row)
        let background = try #require(palette.surfaceNSColor.usingColorSpace(.sRGB))
        let backgroundBytes = [background.redComponent, background.greenComponent, background.blueComponent].map { Int(($0 * 255).rounded()) }
        var textPixels = 0
        for y in 4 ..< 23 {
            for x in 30 ..< Int(row.bounds.width - 8) {
                let offset = (y * Int(row.bounds.width) + x) * 4
                if (0 ..< 3).contains(where: { abs(Int(before[offset + $0]) - backgroundBytes[$0]) > 40 }) { textPixels += 1 }
            }
        }
        #expect(textPixels > 100)
        menu.delegate?.menu?(menu, willHighlight: first)
        let highlighted = try renderedPixels(row)
        #expect(highlighted != before && row.highlighted && !other.highlighted)
        menu.delegate?.menu?(menu, willHighlight: second)
        #expect(!row.highlighted && other.highlighted)
        menu.delegate?.menu?(menu, willHighlight: first)
        #expect(try renderedPixels(row) == highlighted)
        menu.delegate?.menu?(menu, willHighlight: nil)
        #expect(try renderedPixels(row) == before)
        #expect(first.title == "简体中文 Français" && first.attributedTitle == nil)
    }

    @Test func themedRowsKeepNativeActionsKeyEquivalentsAndAccessibilityActivation() throws {
        let menu = NSMenu(); menu.autoenablesItems = false
        let target = MenuThemeActionTarget()
        let item = NSMenuItem(title: "Language", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "k")
        item.keyEquivalentModifierMask = [.command]
        item.target = target; item.representedObject = UUID(); item.state = .on
        let represented = item.representedObject as? UUID
        menu.addItem(item)
        BrewNativeMenuTheme.apply(menu, style: .ink, palette: BrewVisualStyle.ink.palette())
        let row = try #require(item.view as? BrewMenuRowView)
        #expect(row.activate() && target.count == 1 && target.sender === item)
        #expect(row.accessibilityPerformPress() && target.count == 2)
        let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
            windowNumber: 0, context: nil, characters: "k", charactersIgnoringModifiers: "k", isARepeat: false, keyCode: 40))
        #expect(menu.performKeyEquivalent(with: key) && target.count == 3)
        item.isEnabled = false
        #expect(!row.activate() && !row.accessibilityPerformPress() && target.count == 3)
        #expect(item.representedObject as? UUID == represented && item.state == .on)
        #expect(item.target === target && item.action == #selector(MenuThemeActionTarget.choose(_:)))
        #expect(item.keyEquivalent == "k" && item.keyEquivalentModifierMask == [.command])
    }

    @Test func delegateCallbacksRunOnceAndComplexItemsKeepTheirOriginalRendering() throws {
        let menu = NSMenu(); menu.autoenablesItems = false
        let original = MenuThemeDelegateSpy(); menu.delegate = original
        let plain = NSMenuItem(title: "Before", action: nil, keyEquivalent: "")
        let image = NSMenuItem(title: "Image", action: nil, keyEquivalent: "")
        image.image = NSImage(systemSymbolName: "star", accessibilityDescription: nil)
        let custom = NSMenuItem(title: "Custom", action: nil, keyEquivalent: "")
        let customView = NSView(frame: CGRect(x: 0, y: 0, width: 100, height: 24)); custom.view = customView
        let rich = NSMenuItem(title: "Rich", action: nil, keyEquivalent: "")
        let attributed = NSAttributedString(string: "Rich", attributes: [.underlineStyle: 1]); rich.attributedTitle = attributed
        let parent = NSMenuItem(title: "Submenu", action: nil, keyEquivalent: ""); parent.submenu = NSMenu()
        [plain, image, custom, rich, parent].forEach(menu.addItem)
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        let row = try #require(plain.view as? BrewMenuRowView)
        menu.delegate?.menuNeedsUpdate?(menu)
        menu.delegate?.menuWillOpen?(menu)
        menu.delegate?.menu?(menu, willHighlight: plain)
        #expect(original.updates == 1 && original.opens == 1 && original.highlights == 1)
        #expect(plain.view === row && plain.title == "Updated")
        #expect(image.view is BrewMenuRowView && image.image != nil)
        #expect(custom.view === customView && rich.attributedTitle == attributed && rich.view == nil)
        #expect(parent.view == nil && parent.submenu != nil)
        menu.delegate?.menuDidClose?(menu)
        #expect(original.closes == 1 && !row.highlighted)
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu)
        #expect(menu.delegate === original)
    }

    @Test func menuItemAndMenuCopiesKeepTheirOwnTitleThemeAndActionOwner() throws {
        let menu = NSMenu(); menu.autoenablesItems = false
        let target = MenuThemeActionTarget()
        let item = NSMenuItem(title: "Copied Français", action: #selector(MenuThemeActionTarget.choose(_:)), keyEquivalent: "k")
        item.target = target; item.state = .on; menu.addItem(item)
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        let copied = try #require(item.copy() as? NSMenuItem)
        let row = try #require(copied.view as? BrewMenuRowView)
        #expect(row.item === copied && row.item !== item)
        #expect(row.accessibilityLabel() == "Copied Français" && row.theme.style == .cyberpunk)
        #expect(row.theme.palette.nsColor == BrewVisualStyle.cyberpunk.palette().nsColor)
        let copiedMenu = try #require(menu.copy() as? NSMenu)
        let clonedItem = try #require(copiedMenu.items.first)
        let clonedRow = try #require(clonedItem.view as? BrewMenuRowView)
        #expect(clonedRow.item === clonedItem && clonedRow.item !== item)
        #expect(clonedRow.accessibilityPerformPress() && target.count == 1 && target.sender === clonedItem)
        #expect(item.state == .on && clonedItem.state == .on && clonedItem.keyEquivalent == "k")
    }

    @Test func rowsPreserveImagesButReturnRichOrBranchContentToNativeRendering() throws {
        for change in 0 ..< 4 {
            let menu = NSMenu(); menu.autoenablesItems = false
            let item = NSMenuItem(title: "Mutable", action: nil, keyEquivalent: ""); menu.addItem(item)
            BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
            #expect(item.view is BrewMenuRowView)
            switch change {
            case 0: item.image = NSImage(systemSymbolName: "star", accessibilityDescription: nil)
            case 1: item.submenu = NSMenu()
            case 2: item.attributedTitle = NSAttributedString(string: "Rich", attributes: [.underlineStyle: 1])
            default: item.isAlternate = true
            }
            BrewNativeMenuTheme.render(menu, theme: BrewMenuTheme(style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette()))
            if change == 0 {
                #expect(item.view is BrewMenuRowView && item.image != nil)
            } else { #expect(item.view == nil) }
            if change == 1 { #expect(item.submenu != nil) }
            if change == 2 { #expect(item.attributedTitle?.string == "Rich") }
        }
    }

    private func renderedPixels(_ row: BrewMenuRowView) throws -> Data {
        let width = Int(row.bounds.width), height = Int(row.bounds.height)
        var pixels = Data(count: width * height * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try #require(CGContext(data: bytes.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.translateBy(x: 0, y: CGFloat(height)); context.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            row.draw(row.bounds)
            NSGraphicsContext.restoreGraphicsState()
        }
        return pixels
    }

    @Test func nativeOptionsReceiveThemeAppearanceAndColorWithoutChangingActionsOrState() throws {
        let menu = NSMenu(); menu.autoenablesItems = false
        let target = NSObject()
        let checked = NSMenuItem(title: "Selected", action: NSSelectorFromString("choose:"), keyEquivalent: "k")
        checked.target = target; checked.state = .on
        checked.attributedTitle = NSAttributedString(string: "Selected", attributes: [
            .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.labelColor])
        let disabled = NSMenuItem(title: "Disabled", action: nil, keyEquivalent: "")
        disabled.isEnabled = false
        let nested = NSMenuItem(title: "Nested", action: nil, keyEquivalent: "")
        nested.submenu = NSMenu(); nested.submenu?.addItem(NSMenuItem(title: "Child", action: nil, keyEquivalent: ""))
        menu.addItem(checked); menu.addItem(.separator()); menu.addItem(disabled); menu.addItem(nested)
        let palette = BrewVisualStyle.cyberpunk.palette()
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: palette)
        #expect(menu.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        #expect(checked.target === target && checked.action == NSSelectorFromString("choose:") && checked.keyEquivalent == "k")
        #expect(checked.state == .on && !disabled.isEnabled)
        #expect(checked.attributedTitle == nil)
        #expect((checked.view as? BrewMenuRowView)?.accessibilityLabel() == "Selected")
        #expect((checked.view as? BrewMenuRowView)?.theme.palette.nsColor == palette.nsColor)
        #expect((disabled.view as? BrewMenuRowView)?.isAccessibilityEnabled() == false)
        #expect(checked.onStateImage != nil)
        #expect(nested.view == nil)
        #expect(menu.items[1].isSeparatorItem)
        #expect(nested.submenu?.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        #expect((nested.submenu?.items[0].view as? BrewMenuRowView)?.theme.palette.nsColor == palette.nsColor)
    }

    @Test func everySkinRecolorsThePopupBodyIncludingCheckedItems() {
        let menu = NSMenu(); menu.autoenablesItems = false
        let option = NSMenuItem(title: "Option", action: nil, keyEquivalent: "")
        option.state = .on; menu.addItem(option)
        for style in BrewVisualStyle.presets {
            let palette = style.palette()
            BrewNativeMenuTheme.apply(menu, style: style, palette: palette)
            #expect((option.view as? BrewMenuRowView)?.theme.palette.nsColor == palette.nsColor)
            #expect(menu.appearance?.bestMatch(from: [.aqua, .darkAqua]) == (palette.scheme == .dark ? NSAppearance.Name.darkAqua : .aqua))
            #expect(option.state == .on && option.title == "Option")
        }
    }

    @Test func renderingAgainUsesTheCurrentMenuItemTitle() {
        let menu = NSMenu(); menu.autoenablesItems = false
        let option = NSMenuItem(title: "Before", action: nil, keyEquivalent: "")
        menu.addItem(option)
        let theme = BrewMenuTheme(style: .ink, palette: BrewVisualStyle.ink.palette())
        BrewNativeMenuTheme.render(menu, theme: theme)
        #expect((option.view as? BrewMenuRowView)?.accessibilityLabel() == "Before")
        option.title = "After"
        BrewNativeMenuTheme.render(menu, theme: theme)
        #expect((option.view as? BrewMenuRowView)?.accessibilityLabel() == "After")
        #expect(option.attributedTitle == nil)
        #expect((option.view as? BrewMenuRowView)?.theme.palette.nsColor == theme.palette.nsColor)
    }

    @Test func previewWindowAndAnotherWindowKeepIndependentMenuThemes() {
        let first = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let second = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        first.isReleasedWhenClosed = false; second.isReleasedWhenClosed = false
        let preview = BrewMenuThemeAnchor(frame: first.contentView!.bounds)
        preview.theme = BrewMenuTheme(style: .ink, palette: BrewVisualStyle.ink.palette())
        let regular = BrewMenuThemeAnchor(frame: second.contentView!.bounds)
        regular.theme = BrewMenuTheme(style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        first.contentView?.addSubview(preview); second.contentView?.addSubview(regular)
        let coordinator = BrewMenuThemeCoordinator.shared
        coordinator.register(preview); coordinator.register(regular)
        defer { coordinator.unregister(preview); coordinator.unregister(regular); first.close(); second.close() }
        #expect(coordinator.theme(for: first).style == .ink)
        #expect(coordinator.theme(for: second).style == .cyberpunk)
        preview.theme = BrewMenuTheme(style: .porcelain, palette: BrewVisualStyle.porcelain.palette())
        coordinator.register(preview)
        #expect(coordinator.theme(for: first).style == .porcelain)
        #expect(coordinator.theme(for: second).style == .cyberpunk)
    }

    @Test func attachedPreviewSheetTakesPriorityOverItsParentTheme() throws {
        let parent = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let sheet = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 350, height: 250), styleMask: [.titled], backing: .buffered, defer: false)
        parent.isReleasedWhenClosed = false; sheet.isReleasedWhenClosed = false
        let regular = BrewMenuThemeAnchor(frame: parent.contentView!.bounds)
        regular.theme = BrewMenuTheme(style: .postImpressionism, palette: BrewVisualStyle.postImpressionism.palette())
        let preview = BrewMenuThemeAnchor(frame: sheet.contentView!.bounds)
        preview.theme = BrewMenuTheme(style: .ukiyoe, palette: BrewVisualStyle.ukiyoe.palette())
        parent.contentView?.addSubview(regular); sheet.contentView?.addSubview(preview)
        let coordinator = BrewMenuThemeCoordinator.shared
        coordinator.register(regular); coordinator.register(preview)
        defer {
            if parent.attachedSheet === sheet { parent.endSheet(sheet) }
            coordinator.unregister(regular); coordinator.unregister(preview); sheet.close(); parent.close()
        }
        #expect(coordinator.theme(for: parent).style == .postImpressionism)
        parent.beginSheet(sheet)
        try #require(parent.attachedSheet === sheet)
        #expect(coordinator.theme(for: parent).style == .ukiyoe)
        #expect(coordinator.theme(for: sheet).palette.scheme == .light)
        let menu = NSMenu(); menu.autoenablesItems = false
        let item = NSMenuItem(title: "Preview", action: nil, keyEquivalent: "")
        menu.addItem(item)
        BrewNativeMenuTheme.render(menu, theme: coordinator.theme(for: parent))
        #expect(menu.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .aqua)
        #expect((item.view as? BrewMenuRowView)?.theme.palette.nsColor == BrewVisualStyle.ukiyoe.palette().nsColor)
        parent.endSheet(sheet)
        #expect(coordinator.theme(for: parent).style == .postImpressionism)
    }

    @Test func visiblePreviewScopeOverridesHostMenusInTheSameWindowAndANonKeyPanel() {
        let host = MenuThemeTestPanel(contentRect: NSRect(x: -10000, y: -10000, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let panel = MenuThemeTestPanel(contentRect: NSRect(x: -10000, y: -10000, width: 350, height: 250), styleMask: [.nonactivatingPanel], backing: .buffered, defer: false)
        host.isReleasedWhenClosed = false; panel.isReleasedWhenClosed = false
        let regular = BrewMenuThemeAnchor(frame: host.contentView!.bounds)
        regular.theme = BrewMenuTheme(style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        let preview = BrewMenuThemeAnchor(frame: host.contentView!.bounds)
        preview.theme = BrewMenuTheme(style: .ukiyoe, palette: BrewVisualStyle.ukiyoe.palette())
        preview.isPreviewScope = true
        host.contentView?.addSubview(preview); host.contentView?.addSubview(regular)
        let coordinator = BrewMenuThemeCoordinator.shared
        coordinator.register(preview); coordinator.register(regular)
        defer { coordinator.unregister(preview); coordinator.unregister(regular); panel.close(); host.close() }
        #expect(coordinator.theme(for: host).style == .cyberpunk)
        #expect(coordinator.currentTheme().style == .ukiyoe)
        panel.contentView?.addSubview(preview)
        coordinator.register(preview)
        #expect(!panel.isKeyWindow && panel.sheetParent == nil)
        #expect(coordinator.currentTheme().style == .ukiyoe)
        let menu = NSMenu(); menu.autoenablesItems = false
        let item = NSMenuItem(title: "Preview", action: nil, keyEquivalent: "")
        menu.addItem(item)
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        #expect(menu.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .aqua)
        #expect((item.view as? BrewMenuRowView)?.theme.palette.nsColor == BrewVisualStyle.ukiyoe.palette().nsColor)
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu)
        preview.isHidden = true
        BrewNativeMenuTheme.apply(menu, style: .cyberpunk, palette: BrewVisualStyle.cyberpunk.palette())
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: menu)
        #expect(menu.appearance?.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        #expect((item.view as? BrewMenuRowView)?.theme.palette.nsColor == BrewVisualStyle.cyberpunk.palette().nsColor)
        NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: menu)
    }
}

private final class MenuThemeTestPanel: NSPanel {
    override var isVisible: Bool { true }
}

private final class MenuThemeHighlightedMenu: NSMenu {
    var candidate: NSMenuItem?
    override var highlightedItem: NSMenuItem? { candidate }
}

private final class MenuThemeActionTarget: NSObject {
    var count = 0
    weak var sender: NSMenuItem?
    @objc func choose(_ sender: NSMenuItem) { count += 1; self.sender = sender }
}

private final class MenuThemeDelegateSpy: NSObject, NSMenuDelegate {
    var updates = 0, opens = 0, closes = 0, highlights = 0
    func menuNeedsUpdate(_ menu: NSMenu) { updates += 1; menu.items.first?.title = "Updated" }
    func menuWillOpen(_ menu: NSMenu) { opens += 1 }
    func menuDidClose(_ menu: NSMenu) { closes += 1 }
    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) { highlights += 1 }
}
