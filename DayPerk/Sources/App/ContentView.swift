import AppKit
import Combine
import QuartzCore
import SwiftUI

final class StatusBarController: NSObject, NSPopoverDelegate, NSWindowDelegate {
    private(set) var model: DayPerkModel
    private let item: NSStatusItem?
    private let hint = NSTextField(labelWithString: "")
    private lazy var hintPanel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.ignoresMouseEvents = true
        panel.level = .popUpMenu
        panel.hasShadow = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 6
        background.layer?.masksToBounds = true
        panel.contentView = background
        hint.alignment = .center
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.maximumNumberOfLines = 2
        background.addSubview(hint)
        return panel
    }()

    @objc func mouseEntered(with event: NSEvent) {
        hideHint()
        perform(#selector(showHint), with: nil, afterDelay: 0.5, inModes: [.common])
    }

    @objc func mouseExited(with event: NSEvent) { hideHint() }

    private func hideHint() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(showHint), object: nil)
        if hint.window?.isVisible == true { hintPanel.orderOut(nil) }
    }

    @objc private func showHint() {
        guard !showPopover, let button = item?.button, let window = button.window,
              let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        guard anchor.contains(NSEvent.mouseLocation) else { hideHint(); return }
        let panel = hintPanel
        let size = (hint.stringValue as NSString).size(withAttributes: [.font: hint.font!])
        let width = ceil(size.width) + 24
        let height = ceil(size.height) + 12
        let x = min(max(anchor.midX - width / 2, screen.frame.minX + 4), screen.frame.maxX - width - 4)
        panel.setFrame(NSRect(x: x.rounded(), y: anchor.minY - height - 5, width: width, height: height), display: false)
        hint.frame = NSRect(x: 4, y: 5, width: width - 8, height: height - 10)
        panel.orderFrontRegardless()
    }

    private let popover = NSPopover()
    private let popoverLayout = StatusItemPopoverLayout()
    private var preferencesWindow: NSWindow?
    private var preferencesHostingController: NSHostingController<DayPerkPreferencesView>?
    private var preferencesNavigation: PreferencesNavigation?
    private var popoverPreparationWindow: NSWindow?
    private var windowPreparation: Task<Void, Never>?
    private var presentationCancellable: AnyCancellable?
    private var preferencesPaperMaskApplied = false
    private var dashboardWindow: NSWindow?
    private var hiddenWindowRelease: Task<Void, Never>?
    var hiddenWindowGrace: Duration = .seconds(90)
    private var cancellable: AnyCancellable?
    private var outsideMonitor: Any?
    private var localMonitor: Any?
    private var resignObserver: NSObjectProtocol?
    private var securityObservers: [(NotificationCenter, NSObjectProtocol)] = []
    private weak var authenticationWindow: NSWindow?
    private let inactiveIcon = CoffeeStatusIcon.make(active: false)
    private let activeIcon = CoffeeStatusIcon.make(active: true)

    override convenience init() {
        self.init(model: DayPerkModel(), statusItem: NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength))
        preparePanelWhenIdle()
    }

    init(model: DayPerkModel, statusItem: NSStatusItem?) {
        self.model = model
        item = statusItem
        super.init()

        if !model.access.settingsUnlocked {
            model.access.lockAllData(triggerAutomation: !model.tracking.resumedForUpdate)
        }
        bindModel()
        popover.behavior = .applicationDefined
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self
        let hosting = NSHostingController(rootView: DayPerkDashboardView(model: model) { [weak self] page in
            self?.showSettingsWindow(page: page)
        })

        hosting.sizingOptions = []; hosting.safeAreaRegions = []
        (hosting.view as? NSHostingView<DayPerkDashboardView>)?.sizingOptions = []
        popover.contentViewController = hosting
        popover.contentSize = NSSize(width: 430, height: model.preferredPanelHeight)
        item?.button?.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil))
        item?.button?.target = self
        item?.button?.action = #selector(clicked(_:))
        item?.button?.sendAction(on: StatusItemAction.triggeringEvents)
        updateStatusBar()
        let appCenter = NotificationCenter.default
        securityObservers.append((appCenter, appCenter.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.model.access.isHandlingSystemAuthentication else { return }
            HoverHelpButton.closeActive()
        }))
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            securityObservers.append((workspace, workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.model.access.handleSystemInterruption()
                self?.showPopover = false
                HoverHelpButton.closeActive()
            }))
        }
    }

    private func bindModel() {
        _ = BrewMenuThemeCoordinator.shared
        model.shortcuts.activate { [weak self] binding in self?.model.performShortcutActions(binding) }
        model.access.authenticationWillBegin = { [weak self] in self?.authenticationWindow = NSApp.keyWindow }
        model.access.authenticationDidFinish = { [weak self] in
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            if self.popover.isShown {
                self.popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
            } else if let window = self.authenticationWindow, window.isVisible {
                window.makeKeyAndOrderFront(nil)
            }
        }
        model.restoreBackup = { [weak self] archive in
            guard let self else { return }
            _ = try AppDataBackup.validate(archive)
            self.model.tracking.checkpoint()
            self.model.workStatus.checkpoint()
            let current = try AppDataBackup.create()
            let directory = UserDataStore.directory.appendingPathComponent("Backups")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try AppDataBackup.encrypted(current).write(to: directory.appendingPathComponent("before-import-" + UUID().uuidString + ".dayperk"), options: .atomic)
            try AppDataBackup.restore(archive)
            self.cancellable?.cancel()
            self.presentationCancellable?.cancel()
            self.windowPreparation?.cancel()
            self.popoverPreparationWindow?.contentView = nil
            self.popoverPreparationWindow?.close(); self.popoverPreparationWindow = nil
            self.model.shortcuts.stop()
            self.model.tracking.discardForRestore(); self.model.access.revokeAuthorization()
            HoverHelpButton.closeActive(); self.showPopover = false
            self.preferencesWindow?.close(); self.preferencesWindow = nil
            self.preferencesHostingController = nil; self.preferencesNavigation = nil
            self.dashboardWindow?.close(); self.dashboardWindow = nil
            PayrollDeductionSettings.shared.reloadFromStorage(); MoneyDisplaySettings.shared.reloadFromStorage()
            AppearanceSettings.shared.reloadFromStorage(); RegionalHolidayCalendar.shared.reloadFromStorage(); MainActor.assumeIsolated { ChinaHolidayCalendar.shared.reloadFromStorage() }
            LocalizationManager.shared.setLanguage(AppLanguage.preference(UserDataStore.shared.string(forKey: "appLanguage")))
            self.model = DayPerkModel(restoringBackup: true)
            self.model.access.lockAllData()
            MainActor.assumeIsolated { LaunchAtLoginManager.shared.restoreSavedPreference() }
            self.bindModel()
            let hosting = NSHostingController(rootView: DayPerkDashboardView(model: self.model) { [weak self] page in self?.showSettingsWindow(page: page) })
            hosting.sizingOptions = []; hosting.safeAreaRegions = []; (hosting.view as? NSHostingView<DayPerkDashboardView>)?.sizingOptions = []
            self.popover.contentViewController = hosting
            self.model.tracking.resumeImportedControls()
            self.updateStatusBar(); self.showSettingsWindow(page: .data)
            NotificationCenter.default.post(name: .dayPerkStorageNeedsAttention, object: nil)
        }
        cancellable = model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.updateStatusBar() }
        presentationCancellable = Publishers.CombineLatest(model.access.$isDataLocked, model.access.$authenticatedUntil)
            .dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _, _ in self?.preparePanelWhenIdle() }
    }

    deinit {
        windowPreparation?.cancel()
        popoverPreparationWindow?.contentView = nil; popoverPreparationWindow?.close()
        securityObservers.forEach { $0.0.removeObserver($0.1) }
    }

    @discardableResult func preparePanelWhenIdle() -> Task<Void, Never> {
        windowPreparation?.cancel()
        let preparation = Task { @MainActor [weak self] in
            guard let style = self?.model.appearance.style else { return }
            await Task.detached(priority: .utility) { BrewStyleArtworkPreparation.prepare(style) }.value
            guard !Task.isCancelled else { return }
            self?.preparePopoverContent()
        }
        windowPreparation = preparation
        return preparation
    }

    @discardableResult func preparePopoverContent() -> NSView? {
        guard let view = popover.contentViewController?.view, !popover.isShown else { return popover.contentViewController?.view }
        if view.window == nil {
            if popoverPreparationWindow == nil {
                let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 430, height: model.preferredPanelHeight),
                    styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                popoverPreparationWindow = window
            }
            popoverPreparationWindow?.contentView = view
        }
        for _ in 0 ..< 2 {
            let size = NSSize(width: 430, height: model.preferredPanelHeight)
            if popoverPreparationWindow?.contentView === view,
               popoverPreparationWindow?.contentLayoutRect.size != size { popoverPreparationWindow?.setContentSize(size) }
            if popover.contentSize != size { popover.contentSize = size }
            if view.frame.size != size { view.setFrameSize(size) }
            view.layoutSubtreeIfNeeded()
            if size.height == model.preferredPanelHeight { break }
        }
        return view
    }

    var showPopover: Bool {
        get { popover.isShown || popoverLayout.isPending }
        set {
            if newValue, let button = item?.button {
                hideHint()
                HoverHelpButton.closeActive()
                hidePanel(dashboardWindow)
                hidePanel(preferencesWindow)
                NSApp.activate(ignoringOtherApps: true)
                monitorOutsideClicks()
                if !popover.isShown {
                    windowPreparation?.cancel()
                    preparePopoverContent()
                    if popoverPreparationWindow?.contentView === popover.contentViewController?.view {
                        popoverPreparationWindow?.contentView = nil
                    }
                    popoverLayout.show(popover, from: button) { [weak self] in
                        self?.updatePanelWindowAppearance()
                        self?.popover.contentViewController?.view.window?.makeKey()
                    }
                }
            } else {
                popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                popoverLayout.close(); popover.performClose(nil); removeMonitors()
            }
        }
    }

    private func monitorOutsideClicks() {
        removeMonitors()
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] _ in
            DispatchQueue.main.async {
                guard self?.model.access.isHandlingSystemAuthentication != true else { return }
                self?.showPopover = false
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            if let self, !self.model.access.isHandlingSystemAuthentication, event.window !== self.popover.contentViewController?.view.window,
               event.window !== self.item?.button?.window,
               event.window?.identifier?.rawValue != "DayPerk-help"
            {
                self.showPopover = false
            }
            return event
        }
        resignObserver = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard self?.model.access.isHandlingSystemAuthentication != true else { return }
            self?.showPopover = false
        }
    }

    private func removeMonitors() {
        if let outsideMonitor {
            NSEvent.removeMonitor(outsideMonitor)
        }; outsideMonitor = nil
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }; localMonitor = nil
        if let resignObserver {
            NotificationCenter.default.removeObserver(resignObserver)
        }; resignObserver = nil
    }

    private func hidePanel(_ window: NSWindow?) {
        guard let window, window.isVisible || window.isMiniaturized else { return }
        window.orderOut(nil)
        model.privacy.endShowcase()
        scheduleHiddenWindowRelease()
    }

    private func scheduleHiddenWindowRelease() {
        hiddenWindowRelease?.cancel()
        hiddenWindowRelease = Task { @MainActor [weak self, grace = hiddenWindowGrace] in
            try? await Task.sleep(for: grace)
            guard !Task.isCancelled else { return }
            self?.releaseHiddenWindows()
        }
    }

    func releaseHiddenWindows() {
        if let window = preferencesWindow, !window.isVisible, !window.isMiniaturized, preferencesHostingController != nil {
            releasePreferencesContent()
        }
        if let window = dashboardWindow, !window.isVisible, !window.isMiniaturized {
            releaseDashboardWindow()
        }
    }

    private func releasePreferencesContent() {
        preferencesHostingController?.view.removeFromSuperview()
        preferencesHostingController = nil
        preferencesNavigation = nil
        BrewArtworkCache.clearDecodedImages()
    }

    private func releaseDashboardWindow() {
        guard let window = dashboardWindow else { return }
        dashboardWindow = nil
        window.delegate = nil
        window.contentViewController = nil
    }

    private func closePopoverForWindowSwitch() {
        guard showPopover else { return }
        popoverLayout.close()
        popover.animates = false
        popover.performClose(nil)
        removeMonitors()
        model.privacy.endShowcase()
    }

    func popoverDidClose(_: Notification) {
        model.privacy.endShowcase()
        popoverLayout.close()
        removeMonitors(); HoverHelpButton.closeActive()
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        hideHint()
        let event = NSApp.currentEvent
        if event?.type == .leftMouseDown, model.shortcuts.performStatusItemClick(modifiers: event?.modifierFlags ?? []) {
            if model.access.isDataLocked {
                showPopover = false
                hidePanel(dashboardWindow)
                HoverHelpButton.closeActive()
            }
            return
        }
        switch StatusItemAction.resolve(eventType: event?.type, modifiers: event?.modifierFlags ?? []) {
        case .menu:
            let menu = NSMenu()
            let settings = NSMenuItem(title: L10n.text("ui.settings.148d195e"), action: #selector(openSettings), keyEquivalent: ",")
            settings.target = self; menu.addItem(settings)
            menu.addItem(NSMenuItem(title: L10n.text("ui.quit.498e1d59"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
            BrewNativeMenuTheme.apply(menu, style: model.appearance.style, palette: model.appearance.palette)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
        case .togglePanel:
            showPopover.toggle()
        }
    }

    @objc private func openSettings() {
        showSettingsWindow()
    }

    func showDashboardWindow() {
        hidePanel(preferencesWindow)
        closePopoverForWindowSwitch()
        if dashboardWindow == nil {
            let view = DayPerkDashboardView(model: model) { [weak self] page in
                self?.showSettingsWindow(page: page)
            }
            let hosting = NSHostingController(rootView: view)
            hosting.sizingOptions = []; hosting.safeAreaRegions = []
            (hosting.view as? NSHostingView<DayPerkDashboardView>)?.sizingOptions = []
            let window = NSWindow(contentViewController: hosting)
            window.appearance = model.appearance.style.palette(custom: model.appearance.theme).appKitAppearance
            window.backgroundColor = .clear
            window.isOpaque = false
            window.setContentSize(NSSize(width: 430, height: model.preferredPanelHeight))
            window.delegate = self
            window.title = LocalPreviewMode.enabled ? L10n.text("ui.dayperk_preview_sample_data.73e6329b") : L10n.text("ui.dayperk_work_panel.951a3ff9")
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            dashboardWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        dashboardWindow?.makeKeyAndOrderFront(nil)
    }

    func showSettingsWindow(page: PreferencePage = .salary) {
        HoverHelpButton.closeActive()
        hidePanel(dashboardWindow)
        closePopoverForWindowSwitch()
        let window = prepareSettingsWindow(page: page)
        PreferencesWindowLayout.resetFocus(in: window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @discardableResult func prepareSettingsWindow(page: PreferencePage = .salary) -> NSWindow {
        if preferencesWindow == nil {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: PreferencesWindowLayout.defaultSize),
                styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.delegate = self
            window.title = LocalPreviewMode.enabled ? L10n.text("ui.dayperk_preview_sample_data.73e6329b") : L10n.text("ui.dayperk_settings.0718069b")
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.identifier = NSUserInterfaceItemIdentifier("DayPerk-preferences")
            window.setContentSize(PreferencesWindowLayout.defaultSize)
            window.minSize = PreferencesWindowLayout.minimumSize
            window.isReleasedWhenClosed = false
            window.center()
            preferencesWindow = window
        }
        let window = preferencesWindow!
        if preferencesHostingController == nil {
            let navigation = PreferencesNavigation(page: page)
            let hosting = NSHostingController(rootView: DayPerkPreferencesView(model: model, navigation: navigation))
            hosting.sizingOptions = []; hosting.safeAreaRegions = []
            (hosting.view as? NSHostingView<DayPerkPreferencesView>)?.sizingOptions = []
            PreferencesWindowLayout.install(hosting.view, in: window)
            preferencesNavigation = navigation
            preferencesHostingController = hosting
        }
        if preferencesNavigation?.page != page { preferencesNavigation?.page = page }
        preferencesHostingController?.view.layoutSubtreeIfNeeded()
        updatePreferencesWindowAppearance()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        HoverHelpButton.closeActive()
        guard let window = notification.object as? NSWindow, window === preferencesWindow || window === dashboardWindow else { return }
        if model.privacy.isStatisticsShowcaseEnabled {
            window.orderOut(nil)
            model.privacy.endShowcase()
        }
        if window === dashboardWindow {
            DispatchQueue.main.async { [weak self] in
                guard let self, let current = self.dashboardWindow, current === window, !current.isVisible else { return }
                self.releaseDashboardWindow()
            }
            return
        }
        releasePreferencesContent()
    }

    func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === preferencesWindow else { return }
        updatePreferencesWindowAppearance()
    }

    func shutdown() {
        hiddenWindowRelease?.cancel()
        hideHint()
        windowPreparation?.cancel()
        removeMonitors(); model.shortcuts.stop(); model.tracking.shutdown()
    }

    private func updateStatusBar() {
        if let height = model.measuredPanelHeight {
            let size = NSSize(width: 430, height: height)
            if popover.contentSize != size {
                let animates = popover.animates
                popover.animates = false
                popover.contentSize = size
                popover.animates = animates
            }
            if let window = dashboardWindow, window.contentView?.frame.size != size { window.setContentSize(size) }
        }
        preferencesWindow?.title = LocalPreviewMode.enabled ? L10n.text("ui.dayperk_preview_sample_data.73e6329b") : L10n.text("ui.dayperk_settings.0718069b")
        dashboardWindow?.title = LocalPreviewMode.enabled ? L10n.text("ui.dayperk_preview_sample_data.73e6329b") : L10n.text("ui.dayperk_work_panel.951a3ff9")
        updatePreferencesWindowAppearance()
        if preferencesWindow?.appearance?.name != model.appearance.palette.appKitAppearance?.name {
            preferencesWindow?.appearance = model.appearance.palette.appKitAppearance
        }
        updatePanelWindowAppearance()
        guard let button = item?.button else { return }
        button.image = model.tracking.state.caffeineEnabled ? activeIcon : inactiveIcon

        button.contentTintColor = nil
        let content = model.currency.menuBarAmountContent
        let value = content.value(earned: model.today.earned, balance: model.settledBalance)
        let amount = StatusBarPresentation.amount(value, privateMode: model.privacy.isPrivacyModeEnabled, showcase: model.privacy.isStatisticsShowcaseEnabled, decimalPlaces: model.currency.menuBarDecimalPlaces, isWorking: model.tracking.state.isWorking, hideWhenPaused: model.isTodaySettled ? model.access.hideAfterClockOut : model.access.hideWhenPaused, retainForCelebration: model.clockOutCelebration?.retainsMenuAmount(at: Date()) == true)
        let displayAmount = StatusBarPresentation.title(amount: amount)
        button.imagePosition = displayAmount.isEmpty ? .imageOnly : .imageLeading
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        var attributes: [NSAttributedString.Key: Any] = [.font: button.font!]
        if let color = StatusBarPresentation.amountColor(value, content: content, expectedIncome: model.expectedIncome(for: model.today), colorEnabled: model.currency.menuBarAmountColors,
            visible: !amount.isEmpty, decimalPlaces: model.currency.menuBarDecimalPlaces) { attributes[.foregroundColor] = color }
        button.attributedTitle = NSAttributedString(string: displayAmount.isEmpty ? "" : " " + displayAmount, attributes: attributes)
        let trackingHint = L10n.text(model.tracking.state.isWorking ? "ui.dayperk_tracking_work.2efb2bd4" : "ui.dayperk_tracking_paused.57f483bb")
        let message = content.title + "\n" + trackingHint
        if hint.stringValue != message {
            hint.stringValue = message
            if hint.window?.isVisible == true { showHint() }
        }
        button.setAccessibilityHelp(L10n.text("menu_bar.click_hint"))
        button.setAccessibilityLabel(L10n.text("ui.dayperk_caffeine_and_work_tracking.01026205"))
        button.setAccessibilityValue(amount.isEmpty ? trackingHint : content.title + " " + amount + " · " + trackingHint)
    }

    private func updatePanelWindowAppearance() {
        let palette = model.appearance.style.palette(custom: model.appearance.theme)
        if let dashboardWindow {
            if dashboardWindow.backgroundColor != .clear { dashboardWindow.backgroundColor = .clear }
            if dashboardWindow.isOpaque { dashboardWindow.isOpaque = false }
        }
        if dashboardWindow?.appearance?.name != palette.appKitAppearance?.name { dashboardWindow?.appearance = palette.appKitAppearance }
        if popover.appearance?.name != palette.appKitAppearance?.name { popover.appearance = palette.appKitAppearance }
        if let window = popover.contentViewController?.view.window {
            if window.backgroundColor != .clear { window.backgroundColor = .clear }
            if window.isOpaque { window.isOpaque = false }
        }

        if let host = popover.contentViewController?.view,
           let frame = host.window?.contentView?.superview {
            if PanelWindowOutline.apply(to: frame, content: host, style: model.appearance.style) { host.window?.invalidateShadow() }
        }
    }

    private func updatePreferencesWindowAppearance() {
        guard let window = preferencesWindow else { return }
        let paper = model.appearance.style.skin.usesParchment
        let background: NSColor = paper ? .clear : model.appearance.palette.canvasNSColor
        if window.backgroundColor != background { window.backgroundColor = background }
        if window.isOpaque == paper { window.isOpaque = !paper }
        guard let content = window.contentView, let frame = content.superview else { return }
        if paper {
            if PanelWindowOutline.apply(to: frame, content: content, style: model.appearance.style) { window.invalidateShadow() }
            preferencesPaperMaskApplied = true
        } else if preferencesPaperMaskApplied {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            frame.layer?.mask = nil
            CATransaction.commit()
            preferencesPaperMaskApplied = false
            window.invalidateShadow()
        }
    }
}

final class StatusItemPopoverLayout {
    private let anchor: NSPanel
    private var placementTimer: Timer?
    private(set) var isPending = false

    init() {
        anchor = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        anchor.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
        anchor.backgroundColor = .clear
        anchor.isOpaque = false
        anchor.hasShadow = false
        anchor.ignoresMouseEvents = true
        anchor.hidesOnDeactivate = false
        anchor.isReleasedWhenClosed = false
        anchor.level = .statusBar
        anchor.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    deinit { placementTimer?.invalidate() }

    static func canAnchor(_ rect: NSRect, screens: [NSRect]) -> Bool {
        rect.minX.isFinite && rect.minY.isFinite && rect.width > 1 && rect.height > 1
            && screens.contains { $0.insetBy(dx: -1, dy: -1).contains(rect) }
    }

    func show(_ popover: NSPopover, from button: NSStatusBarButton, onShown: @escaping () -> Void = {}) {
        close()
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        isPending = true
        let present: () -> Bool = { [weak self, weak popover, weak button] in
            guard let self, self.isPending, let popover, let button,
                  let window = button.window, let view = self.anchor.contentView else { return false }
            let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
            guard Self.canAnchor(rect, screens: NSScreen.screens.map(\.frame)) else { return false }
            self.placementTimer?.invalidate(); self.placementTimer = nil; self.isPending = false
            self.anchor.setFrameOrigin(NSPoint(x: rect.midX - 0.5, y: rect.minY))
            self.anchor.orderFrontRegardless()
            popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
            onShown()
            return true
        }
        if present() { return }
        let deadline = Date().addingTimeInterval(2)
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            if present() { timer.invalidate() }
            else if Date() >= deadline { self?.close(); timer.invalidate() }
        }
        placementTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func close() {
        placementTimer?.invalidate(); placementTimer = nil; isPending = false
        anchor.orderOut(nil)
    }

}

enum StatusItemAction {
    case togglePanel, menu
    static let triggeringEvents: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseUp]

    static func resolve(eventType: NSEvent.EventType?, modifiers: NSEvent.ModifierFlags) -> Self {
        if eventType == .rightMouseUp { return .menu }
        return .togglePanel
    }
}
