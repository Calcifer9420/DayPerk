import SwiftUI

struct HelpOption {
    var title: String
    var isOn: Bool
    var change: (Bool) -> Void
}

struct PanelAreaAnchors: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, next in next })
    }
}

enum RuleHelpText {
    static func bulleted(_ text: String) -> String {
        guard !text.contains("÷"), !text.contains("• ") else { return text }
        let separator = text.contains("。") ? "。" : ". "
        let items = text.components(separatedBy: "\n").flatMap { $0.components(separatedBy: separator) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return items.count > 1 ? items.map { "• " + $0 }.joined(separator: "\n\n") : text
    }
}

struct InfoHelp: NSViewRepresentable {
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance = AppearanceSettings.shared
    let text: String
    var formula: [HelpFormulaRow]? = nil
    var options: [HelpOption] = []
    var hours: WorkHoursExplanation? = nil
    var preferredEdge: NSRectEdge? = nil
    var access: SalaryAccessController? = nil
    var maskValues = false
    func makeNSView(context _: Context) -> HoverHelpButton {
        HoverHelpButton()
    }

    func updateNSView(_ button: HoverHelpButton, context _: Context) {
        button.access = access
        button.explanation = protectedText(text)
        button.formula = formula?.map {
            var row = $0; row.label = protectedText(row.resolvedLabel(translate: L10n.text))
            row.amount = protectedText(row.amount); return row
        }
        button.options = options.map { HelpOption(title: protectedText($0.title), isOn: $0.isOn, change: $0.change) }
        button.hours = hours.map { WorkHoursExplanation(title: protectedText($0.title), detail: protectedText($0.detail), rows: $0.rows.map { HelpFormulaRow(amount: protectedText($0.amount), label: protectedText($0.label), isTotal: $0.isTotal) }) }
        button.preferredEdge = preferredEdge
        button.setAccessibilityLabel(access?.canViewIncomeDetails == false ? L10n.text("ui.unlock_income_breakdown.aedc0dfa") : button.explanation)
        button.refreshIfVisible()
    }

    func protectedText(_ value: String) -> String {
        let resolved = L10n.text(value)
        return maskValues ? WorkReportPresentation.maskNumbers(resolved) : resolved
    }
}

private final class HelpBackdropHostingView: NSHostingView<BrewSecondarySurface> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class HelpContainer: NSView {
    var entered: (() -> Void)?
    var exited: (() -> Void)?
    private var area: NSTrackingArea?
    private let backdrop = HelpBackdropHostingView(rootView: BrewSecondarySurface())
    var showsBackdrop = true { didSet { backdrop.isHidden = !showsBackdrop } }
    var pointer: HelpBubblePointer? { didSet { refreshBackdrop() } }
    var level = 1 { didSet { refreshBackdrop() } }

    private func refreshBackdrop() {
        var surface = BrewSecondarySurface()
        surface.pointer = pointer; surface.level = level
        backdrop.rootView = surface
    }
    override var isOpaque: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        backdrop.sizingOptions = []
        backdrop.frame = bounds
        backdrop.autoresizingMask = [.width, .height]
        addSubview(backdrop)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("帮助背景不支持归档初始化")
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area {
            removeTrackingArea(area)
        }
        let next = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(next); area = next
    }

    override func mouseEntered(with _: NSEvent) {
        entered?()
    }

    override func mouseExited(with _: NSEvent) {
        exited?()
    }
}

final class HoverHelpButton: NSButton {
    private weak static var activeHelp: HoverHelpButton?
    private weak static var pendingHelp: HoverHelpButton?
    var explanation = ""
    var formula: [HelpFormulaRow]?
    var formulaTitle = "ui.monthly_take_home_estimate.9787e060"
    var formulaFooter = "ui.after_tax_and_employee_contribution.34397ee8"
    var options: [HelpOption] = []
    var hours: WorkHoursExplanation?
    var preferredEdge: NSRectEdge?
    weak var access: SalaryAccessController?
    private weak var parentHelp: HoverHelpButton?
    private weak var childHelp: HoverHelpButton?
    private var tracking: NSTrackingArea?
    private var helpPanel: HelpBubblePanel?
    private var localClicks: Any?
    private var globalClicks: Any?
    private var deactivate: NSObjectProtocol?
    private var pendingClose: DispatchWorkItem?
    private var pendingShow: DispatchWorkItem?
    private var hoverMonitor: Any?
    private var globalMoves: Any?
    private var lastPointerLocation: NSPoint?
    private var pointerWasInside = false
    private var rendered = ""

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 18, height: 18))
        image = NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: nil)
        imagePosition = .imageOnly; isBordered = false; contentTintColor = .secondaryLabelColor
        target = self; action = #selector(showExplanation); setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError(L10n.text("ui.cannot_create_the_help_button_from.a3f3680b"))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area); tracking = area
    }

    override func mouseEntered(with _: NSEvent) {
        pointerWasInside = true
        keepBranchOpen()
        scheduleShow()
    }

    private func scheduleShow() {
        guard pendingShow == nil, helpPanel?.isVisible != true else { return }
        cancelClose(); Self.pendingHelp?.pendingShow?.cancel()
        Self.pendingHelp?.pendingShow = nil
        Self.pendingHelp = self
        let task = DispatchWorkItem { [weak self] in
            self?.pendingShow = nil
            guard let self, self.window?.isVisible == true, !self.isHiddenOrHasHiddenAncestor else { return }
            self.showExplanation()
        }
        pendingShow = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: task)
    }

    override func mouseExited(with _: NSEvent) {
        pointerWasInside = false
        pendingShow?.cancel(); pendingShow = nil
        scheduleClose()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let hoverMonitor { NSEvent.removeMonitor(hoverMonitor); self.hoverMonitor = nil }
        guard let window else { return }
        window.acceptsMouseMovedEvents = true

        hoverMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            guard let self, !self.isHiddenOrHasHiddenAncestor,
                  event.window === self.window || self.helpPanel?.isVisible == true else { return event }
            let local = self.convert(event.locationInWindow, from: nil)
            let onButton = event.window === self.window && self.isEnabled
                && self.visibleRect.contains(local) && self.bounds.contains(local)
            let screenPoint = event.window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
            self.trackPointer(at: screenPoint, onButton: onButton)
            return event
        }
    }

    deinit {
        if let hoverMonitor { NSEvent.removeMonitor(hoverMonitor) }
        if let globalMoves { NSEvent.removeMonitor(globalMoves) }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            closeExplanation()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    private var fingerprint: String {
        AppearanceSettings.shared.style.rawValue + AppearanceSettings.shared.theme.rawValue + String(access?.canViewIncomeDetails ?? true) + String(access?.settingsUnlocked ?? false) + String(access?.isAuthenticating ?? false) + explanation + (hours?.title ?? "") + (hours?.detail ?? "") + (formula ?? []).map { $0.amount + $0.label }.joined() + options.map { $0.title + String($0.isOn) }.joined()
    }

    @objc private func showExplanation() {
        guard let window else { return }
        keepBranchOpen()
        guard helpPanel?.isVisible != true else { return }
        if let parentHelp {
            parentHelp.childHelp?.closeExplanation()
            parentHelp.childHelp = self
        } else {
            Self.activeHelp?.rootHelp.closeExplanation()
        }
        Self.activeHelp = self
        let panel = HelpBubblePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false; panel.isOpaque = false; panel.backgroundColor = .clear
        panel.hasShadow = true; panel.hidesOnDeactivate = false; panel.level = .popUpMenu
        panel.acceptsMouseMovedEvents = true
        panel.identifier = NSUserInterfaceItemIdentifier("DayPerk-help")
        guard position(panel) else { closeExplanation(); return }
        helpPanel = panel; rendered = fingerprint
        contentTintColor = AppearanceSettings.shared.palette.nsColor
        window.addChildWindow(panel, ordered: .above); panel.orderFront(nil)
        monitorClicks()
    }

    private var idealContentWidth: CGFloat { formula != nil ? 378 : 342 }
    private var minimumContentWidth: CGFloat {
        if let access, !access.canViewIncomeDetails { return 342 }
        if formula != nil { return 340 }
        return options.isEmpty && hours == nil ? 240 : 320
    }

    private func position(_ panel: HelpBubblePanel) -> Bool {
        guard let source = window, let screen = source.screen?.visibleFrame else { return false }
        let question = source.convertToScreen(convert(bounds, to: nil))
        let local = parentHelp == nil && source.identifier?.rawValue == "DayPerk-preferences"
        let edge = preferredEdge ?? (question.midX < source.frame.midX ? NSRectEdge.minX : .maxX)
        var obstacles: [NSRect] = local ? [] : [source.frame]
        if local, preferredEdge == .maxX {
            obstacles += HelpBubbleLayout.preferencesHeaderObstacles(source: source.frame, question: question,
                sidebarWidth: PreferencesWindowLayout.sidebarWidth)
        }
        var ancestor = parentHelp
        while let help = ancestor {
            if let frame = help.helpPanel?.frame { obstacles.append(frame) }
            ancestor = help.parentHelp
        }

        guard let frame = HelpBubbleLayout.frame(screen: screen, anchor: local ? question.integral : source.frame,
            question: question, preferred: edge, idealWidth: idealContentWidth + 2 * HelpBubblePointer.inset,
            minimumWidth: minimumContentWidth + 2 * HelpBubblePointer.inset, obstacles: obstacles, allowsLocalFallback: parentHelp == nil && !local,
            measure: { self.makeContent(width: $0 - 2 * HelpBubblePointer.inset).frame.height + 2 * HelpBubblePointer.inset }) else { return false }
        let inset = HelpBubblePointer.inset
        let bodyFrame = NSRect(origin: .zero, size: frame.size).insetBy(dx: inset, dy: inset)
        let content = makeContent(width: bodyFrame.width)
        (content as? HelpContainer)?.showsBackdrop = false
        let wrapper = HelpContainer(frame: NSRect(origin: .zero, size: frame.size))
        wrapper.level = parentHelp == nil ? 1 : 2
        let pointer = HelpBubblePointer.make(frame: frame, question: question)
        wrapper.pointer = pointer; panel.pointer = pointer
        wrapper.entered = { [weak self] in self?.keepBranchOpen() }
        wrapper.exited = { [weak self] in self?.scheduleClose() }
        panel.appearance = AppearanceSettings.shared.palette.appKitAppearance
        if content.frame.height > bodyFrame.height + 0.5 {
            let scroll = NSScrollView(frame: bodyFrame)
            scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true
            scroll.documentView = content
            scroll.contentView.scroll(to: NSPoint(x: 0, y: content.frame.height - bodyFrame.height))
            wrapper.addSubview(scroll)
        } else { content.frame.origin = bodyFrame.origin; wrapper.addSubview(content) }
        panel.contentView = wrapper
        panel.setFrame(frame, display: false)
        return true
    }

    func refreshIfVisible() {
        guard let helpPanel, helpPanel.isVisible, rendered != fingerprint else { return }
        guard position(helpPanel) else { closeExplanation(); return }
        rendered = fingerprint
    }

    func makeContent(width requestedWidth: CGFloat? = nil) -> NSView {
        if let access, !access.canViewIncomeDetails {
            let view = NSHostingView(rootView: SalaryUnlockView(access: access).frame(width: 342, height: 230)
                .preferredColorScheme(AppearanceSettings.shared.palette.scheme))
            view.sizingOptions = []
            view.frame = NSRect(x: 0, y: 0, width: 342, height: 230)
            return view
        }
        let width = requestedWidth ?? idealContentWidth
        let bodyWidth = width - 32
        let label = NSTextField(wrappingLabelWithString: RuleHelpText.bulleted(explanation))
        label.font = .systemFont(ofSize: 13); label.textColor = .labelColor
        let textHeight = ceil(label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: bodyWidth, height: 1200)).height ?? 18)
        let optionHeight = options.isEmpty ? 0 : CGFloat(options.count) * 26 + 14
        let showsRevoke = access?.settingsUnlocked == true
        let revoke = showsRevoke ? NSButton(title: L10n.text("ui.revoke_access.1d966710"), target: self, action: #selector(revokeAuthorization)) : nil
        revoke?.bezelStyle = .rounded
        let revokeWidth = min(bodyWidth, max(88, ceil(revoke?.fittingSize.width ?? 0) + 12))
        let footerWidth = max(1, bodyWidth - (showsRevoke ? revokeWidth + 12 : 0))
        let footer = NSTextField(wrappingLabelWithString: L10n.text(formulaFooter))
        footer.font = .systemFont(ofSize: 11); footer.textColor = .secondaryLabelColor
        let footerHeight = max(showsRevoke ? 24 : 0, ceil(footer.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: footerWidth, height: 200)).height ?? 16))
        let rowHeights = formula?.map { row -> CGFloat in
            let name = NSTextField(wrappingLabelWithString: row.label)
            name.font = .systemFont(ofSize: 13, weight: row.isTotal ? .semibold : .regular)
            return max(22, ceil(name.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: bodyWidth - 150, height: 400)).height ?? 18) + 4)
        } ?? []
        let bodyHeight = formula.map { _ in 18 + 12 + rowHeights.reduce(0, +) + 12 + footerHeight } ?? textHeight
        let hoursHeight: CGFloat = hours == nil ? 0 : 34
        let height = 32 + optionHeight + hoursHeight + bodyHeight
        let view = HelpContainer(frame: NSRect(x: 0, y: 0, width: width, height: height))
        view.level = parentHelp == nil ? 1 : 2
        view.entered = { [weak self] in self?.keepBranchOpen() }
        view.exited = { [weak self] in self?.scheduleClose() }
        var y = height - 16
        for (index, option) in options.enumerated() {
            y -= 26
            let checkbox = NSButton(checkboxWithTitle: option.title, target: self, action: #selector(changeOption(_:)))
            checkbox.font = .systemFont(ofSize: 13); checkbox.state = option.isOn ? .on : .off; checkbox.tag = index
            checkbox.frame = NSRect(x: 16, y: y, width: bodyWidth, height: 22)
            view.addSubview(checkbox)
        }
        if !options.isEmpty {
            y -= 14
        }
        if let hours {
            y -= 26
            let title = NSTextField(labelWithString: hours.title)
            title.font = .systemFont(ofSize: 13, weight: .medium)
            let titleWidth = min(bodyWidth - 28, title.cell?.cellSize.width ?? 180)
            title.frame = NSRect(x: 16, y: y + 3, width: titleWidth, height: 18)
            let nested = HoverHelpButton()
            nested.explanation = hours.detail; nested.parentHelp = self
            nested.formula = hours.rows
            nested.formulaTitle = L10n.text("ui.reference_work_hours.e292f271")
            nested.formulaFooter = L10n.text("ui.from_saved_settings_actual_time_fol.a72ee8fd")
            nested.setAccessibilityLabel(hours.detail)
            nested.frame = NSRect(x: 16 + titleWidth + 6, y: y + 3, width: 18, height: 18)
            view.addSubview(title); view.addSubview(nested)
            y -= 8
        }
        if let formula {
            y -= 18
            let heading = NSTextField(labelWithString: L10n.text(formulaTitle))
            heading.font = .systemFont(ofSize: 13, weight: .semibold)
            heading.frame = NSRect(x: 16, y: y, width: bodyWidth, height: 18); view.addSubview(heading)
            y -= 12
            for (index, row) in formula.enumerated() {
                let rowHeight = rowHeights[index]
                y -= rowHeight
                let amount = NSTextField(labelWithString: row.amount)
                amount.font = .monospacedDigitSystemFont(ofSize: 13, weight: row.isTotal ? .semibold : .regular); amount.alignment = .right
                amount.frame = NSRect(x: 16, y: y + (rowHeight - 18) / 2, width: 136, height: 18)
                let name = NSTextField(wrappingLabelWithString: row.label)
                name.font = .systemFont(ofSize: 13, weight: row.isTotal ? .semibold : .regular)
                name.frame = NSRect(x: 166, y: y + 2, width: bodyWidth - 150, height: rowHeight - 4)
                if row.isTotal {
                    amount.textColor = .labelColor; name.textColor = .labelColor
                }
                view.addSubview(amount); view.addSubview(name)
            }
            footer.frame = NSRect(x: 16, y: 16, width: footerWidth, height: footerHeight); view.addSubview(footer)
            if let revoke {
                revoke.setAccessibilityLabel(L10n.text("ui.revoke_all_access.47d109d6"))
                revoke.frame = NSRect(x: width - 16 - revokeWidth, y: 16, width: revokeWidth, height: 24)
                view.addSubview(revoke)
            }
        } else {
            label.frame = NSRect(x: 16, y: 16, width: bodyWidth, height: textHeight); view.addSubview(label)
        }
        return view
    }

    @objc private func changeOption(_ sender: NSButton) {
        guard options.indices.contains(sender.tag) else { return }
        options[sender.tag].change(sender.state == .on)
    }

    @objc private func revokeAuthorization() {
        access?.revokeAuthorization()
    }

    private func cancelClose() {
        pendingClose?.cancel(); pendingClose = nil
    }

    private func keepBranchOpen() {
        cancelClose(); parentHelp?.keepBranchOpen()
    }

    private func trackPointer(at point: NSPoint, onButton: Bool) {
        lastPointerLocation = point
        if onButton {
            pointerWasInside = true
            keepBranchOpen(); scheduleShow()
        } else {
            if pointerWasInside {
                pointerWasInside = false
                pendingShow?.cancel(); pendingShow = nil
            }
            guard helpPanel?.isVisible == true else { return }
            if containsInBranch(point) { keepBranchOpen() }
            else { scheduleClose() }
        }
    }

    private func scheduleClose() {
        guard pendingClose == nil else { return }
        let task = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingClose = nil
            guard self.access?.isHandlingSystemAuthentication != true else { return }
            let point = self.lastPointerLocation ?? NSEvent.mouseLocation
            let onButton = self.window.map { $0.convertToScreen(self.convert(self.bounds, to: nil)).contains(point) } ?? false
            let inPanel = self.containsInBranch(point)
            if !onButton && !inPanel {
                self.closeExplanation()
            }
        }
        pendingClose = task
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: task)
    }

    private func monitorClicks() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localClicks = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            guard let self, self.access?.isHandlingSystemAuthentication != true else { return event }
            if event.window === self.window, self.bounds.contains(self.convert(event.locationInWindow, from: nil)) {
                return event
            }
            if self.isWindowInBranch(event.window) {
                return event
            }
            self.closeExplanation(); return event
        }

        if window?.ignoresMouseEvents == false {
            globalClicks = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in DispatchQueue.main.async {
                guard self?.access?.isHandlingSystemAuthentication != true else { return }
                self?.closeExplanation()
            } }
            globalMoves = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
                guard let self, self.helpPanel?.isVisible == true else { return }
                let point = NSEvent.mouseLocation
                self.trackPointer(at: point, onButton: false)
                if let pending = Self.pendingHelp, pending !== self { pending.trackPointer(at: point, onButton: false) }
            }
            deactivate = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
                guard self?.access?.isHandlingSystemAuthentication != true else { return }
                self?.closeExplanation()
            }
        }
    }

    private func closeExplanation() {
        pendingShow?.cancel(); pendingShow = nil
        cancelClose()
        childHelp?.closeExplanation(); childHelp = nil
        if let helpPanel { helpPanel.parent?.removeChildWindow(helpPanel); helpPanel.orderOut(nil) }
        helpPanel = nil
        contentTintColor = .secondaryLabelColor
        if Self.activeHelp === self {
            Self.activeHelp = parentHelp
        }
        if parentHelp?.childHelp === self {
            parentHelp?.childHelp = nil
        }
        if let localClicks {
            NSEvent.removeMonitor(localClicks)
        }; localClicks = nil
        if let globalClicks {
            NSEvent.removeMonitor(globalClicks)
        }; globalClicks = nil
        if let globalMoves {
            NSEvent.removeMonitor(globalMoves)
        }; globalMoves = nil
        lastPointerLocation = nil
        if let deactivate {
            NotificationCenter.default.removeObserver(deactivate)
        }; deactivate = nil
    }

    static func closeActive() {
        pendingHelp?.pendingShow?.cancel(); pendingHelp?.pendingShow = nil; pendingHelp = nil
        activeHelp?.rootHelp.closeExplanation()
    }

    private var rootHelp: HoverHelpButton {
        parentHelp?.rootHelp ?? self
    }

    private func containsInBranch(_ point: NSPoint) -> Bool {
        if let panel = helpPanel, panel.isVisible {
            if panel.frame.contains(point) { return true }
            if let source = window, let pointer = panel.pointer {
                let question = source.convertToScreen(convert(bounds, to: nil))
                if HelpBubbleLayout.hoverBridge(question: question, frame: panel.frame, pointer: pointer).contains(point) { return true }
            }
        }
        return childHelp?.containsInBranch(point) ?? false
    }

    private func isWindowInBranch(_ window: NSWindow?) -> Bool {
        window != nil && (window === helpPanel || (childHelp?.isWindowInBranch(window) ?? false))
    }
}

struct SalaryUnlockView: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.brewPaletteOverride) private var paletteOverride
    @ObservedObject var access: SalaryAccessController
    var settings = false
    var openSettings: (() -> Void)?
    var controls: DayPerkModel?

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield").font(.system(size: 38)).foregroundStyle((paletteOverride ?? appearance.palette).color)
            Text(access.isDataLocked ? L10n.text("ui.all_data_locked.4d971861") : settings ? L10n.text("ui.personal_pay_data_locked.7c5c22a5") : L10n.text("ui.income_breakdown_locked.d9f49566")).font(.title3.weight(.semibold))
            Text(L10n.text("ui.unlock_with_touch_id_or_your_mac_lo.63a2ffa2")).foregroundStyle(.secondary)
            Button(L10n.text("ui.unlock.7bf1885f")) {
                if access.isDataLocked {
                    access.unlockAllData()
                } else if settings {
                    access.unlockSettings()
                } else {
                    access.unlockIncomeDetails()
                }
            }.buttonStyle(BrewButtonStyle(prominent: true)).disabled(access.isAuthenticating)
            if let controls {
                Divider()
                LockedWorkControls(tracking: controls.tracking)
            }
            if let openSettings {
                Button(L10n.text("ui.settings.df3d58c7"), action: openSettings)
            }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle())
    }
}

private struct LockedWorkControls: View {
    @ObservedObject var tracking: WorkTrackingController

    var body: some View {
        Toggle(L10n.text("ui.caffeine_keep_awake.06a5f5a3"), isOn: Binding(get: { tracking.state.caffeineEnabled }, set: { tracking.setCaffeine($0) }))
        Toggle(L10n.text("ui.working_track_earnings.6c6c56ea"), isOn: Binding(get: { tracking.state.isWorking }, set: { tracking.setWorking($0) }))
    }
}

struct DayPerkDashboardView: View {
    @ObservedObject private var appearance = AppearanceSettings.shared
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var language = LocalizationManager.shared
    var openSettings: (PreferencePage) -> Void
    private var panelPalette: BrewPalette { appearance.style.palette(custom: appearance.theme) }
    private var dashboardLabelColor: Color {
        [.custom, .cyberpunk, .gothic].contains(appearance.style) ? .secondary : .primary.opacity(0.86)
    }
    private var showcaseMode: Bool { model.privacy.isStatisticsShowcaseEnabled }
    private var workStatus: DashboardWorkStatus {
        DashboardWorkStatus(isWorking: model.tracking.state.isWorking, isSettled: model.isTodaySettled,
            isRegisteredOvertime: model.isOvertime, exceededReference: model.hasExceededReferenceHours)
    }

    var body: some View {
        Group {
            if model.access.isDataLocked {
                SalaryUnlockView(access: model.access, controls: model).frame(width: 430)
            } else {
                dashboardContent
            }
        }.padding(.top, appearance.style == .gothic ? 34 : 0).fixedSize(horizontal: false, vertical: true)
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["panel-content"] = anchor }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in

                model.recordPanelContentHeights([model.panelLayoutMode: height])
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .preferredColorScheme(panelPalette.scheme).tint(panelPalette.color).environment(\.locale, language.currentLocale)
            .buttonStyle(BrewButtonStyle()).toggleStyle(BrewToggleStyle())
            .background(BrewBackground(appearance: appearance, panel: true))
            .fontDesign(appearance.style.fontDesign)
            .overlay(BrewPanelTrim(appearance: appearance, panel: true))
            .onChange(of: appearance.style) { _, _ in HoverHelpButton.closeActive() }
            .modifier(PaydayBackdrop(started: model.paydayCelebration?.started))
            .overlay {
                if let celebration = model.clockOutCelebration, !model.access.isDataLocked, !model.privacy.isPrivacyModeEnabled {
                    ClockOutCelebration(started: celebration.started).allowsHitTesting(false).accessibilityHidden(true)
                }
                if let celebration = model.paydayCelebration, !model.access.isDataLocked, !model.privacy.isPrivacyModeEnabled {
                    PaydayCelebrationView(language: language.effectiveLanguageCode, theme: appearance.theme, accent: panelPalette.nsColor,
                        didStart: { model.paydayAnimationDidStart(id: celebration.id) },
                        didFinish: { model.endPaydayCelebration(id: celebration.id) })
                        .id(celebration.id).allowsHitTesting(false).accessibilityHidden(true)
                        .onDisappear { model.endPaydayCelebration(id: celebration.id) }
                }
            }.clipped()
            .actionToastHost()
            .onChange(of: model.access.authenticationMessage) { _, text in ActionToastCenter.shared.show(text, isError: true) }
            .onChange(of: model.actionError ?? model.tracking.errorMessage) { _, text in
                if let text { ActionToastCenter.shared.show(text, isError: true) }
            }
            .onChange(of: model.privacy.isPrivacyModeEnabled) { _, hidden in
                if hidden { HoverHelpButton.closeActive(); model.endClockOutCelebration() }
            }
            .onChange(of: model.access.isDataLocked) { _, locked in if locked { model.endClockOutCelebration() } }
            .onChange(of: showcaseMode) { _, _ in HoverHelpButton.closeActive() }
            .clipShape(BrewPanelOutline(style: appearance.style))
            .environment(\.brewPaletteOverride, panelPalette)
    }

    private var dashboardContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center) {
                let earned = amount(model.today.earned, currencyCode: model.today.currencyCode)
                OverflowAmount(text: earned, size: 38, weight: .medium)
                    .foregroundStyle(panelPalette.color)
                    .background(alignment: .leading) {
                        GeometryReader { geometry in
                            BrewDashboardSurface(appearance: appearance, placement: .heading)
                                .frame(width: min(geometry.size.width, OverflowAmount.width(earned, size: 38, weight: .medium)))
                        }
                    }
                Spacer()
                Text(L10n.text(workStatus.titleKey))
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(workStatus == .unpaidOvertime ? panelPalette.danger : workStatus == .clockedOut ? panelPalette.success : workStatus == .paused ? .gray : panelPalette.color)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .background(BrewDashboardSurface(appearance: appearance, placement: .heading))
            }.transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["header"] = anchor }
            HStack {
                let summary = L10n.text(model.today.trackingSummary(registeredOvertime: model.overtimeDates[model.today.id] != nil))
                Text(showcaseMode ? WorkReportPresentation.maskNumbers(summary) : summary)
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(appearance.style == .custom ? Color.secondary : Color.primary).monospacedDigit()
                    .background {
                        if appearance.style == .cubism {
                            Capsule().fill(panelPalette.surface.opacity(0.88)).padding(.horizontal, -6).padding(.vertical, -3)
                        } else if appearance.style == .western {
                            BrewDashboardSurface(appearance: appearance, placement: .heading)
                        }
                    }
                Spacer()
            }.transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["tracking-summary"] = anchor }
            VStack(spacing: 16) {
                switchRow(L10n.text("ui.caffeine_keep_awake.06a5f5a3"), value: Binding(get: { model.tracking.state.caffeineEnabled }, set: { model.tracking.setCaffeine($0) }),
                          help: model.caffeineRuleExplanation)
                Divider()
                switchRow(L10n.text("ui.working_track_earnings.6c6c56ea"), value: Binding(get: { model.tracking.state.isWorking }, set: { model.tracking.setWorking($0) }),
                          help: model.trackingRuleExplanation)
            }.padding(16).background(BrewDashboardSurface(appearance: appearance)).transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["work-controls"] = anchor }
            ZStack {
                VStack(spacing: 14) {
                    GeometryReader { geometry in
                        let title = L10n.text(model.settledBalanceTitle)
                        let value = amount(abs(model.settledBalance), currencyCode: model.today.currencyCode, isBalance: true)
                        let measuredValue = OverflowAmount.width(value, size: 30, weight: .semibold)
                        let titleWidth = min((title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 18, weight: .semibold)]).width + 2,
                                             geometry.size.width - min(measuredValue, geometry.size.width * 0.6) - 12)
                        let valueWidth = min(measuredValue, geometry.size.width - titleWidth - 12)
                        HStack(spacing: 12) {
                            Text(title).font(.system(size: 18, weight: .semibold)).lineLimit(2).minimumScaleFactor(0.85)
                                .multilineTextAlignment(.trailing).frame(width: titleWidth, alignment: .trailing)
                            OverflowAmount(text: value, size: 30).foregroundStyle(balanceColor).frame(width: valueWidth)
                        }.fixedSize(horizontal: true, vertical: false)
                            .background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in
                                if model.isTodaySettled { value["daily-balance"] = anchor }
                            }
                            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .center)
                    }.frame(height: 48)
                    Divider()
                    HStack(alignment: .top, spacing: 12) {
                        rateMetric()
                        monthMetric()
                        expectedMetric()
                    }
                }.opacity(model.isTodaySettled ? 1 : 0)
                    .allowsHitTesting(model.isTodaySettled).accessibilityHidden(!model.isTodaySettled)
                VStack(spacing: 14) {
                    HStack(alignment: .lastTextBaseline, spacing: 16) { rateMetric(large: true); monthMetric(large: true) }
                    HStack(alignment: .lastTextBaseline, spacing: 16) {
                        expectedMetric(large: true)
                        metric(L10n.text("dashboard.today_balance"), value: amount(model.settledBalance, currencyCode: model.today.currencyCode, isBalance: true), alignment: .center,
                               help: L10n.text("ui.a_positive_balance_is_time_value_ga.546054ae"),
                               warning: (!model.privacy.isPrivacyModeEnabled || showcaseMode) && model.settledBalance < -0.005,
                               success: (!model.privacy.isPrivacyModeEnabled || showcaseMode) && model.hasSecuredDepartureSurplus && model.settledBalance > 0.005, large: true)
                            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in
                                if !model.isTodaySettled { value["daily-balance"] = anchor }
                            }
                    }
                }.opacity(model.isTodaySettled ? 0 : 1)
                    .allowsHitTesting(!model.isTodaySettled).accessibilityHidden(model.isTodaySettled)
            }.padding(16).background(BrewDashboardSurface(appearance: appearance)).transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["daily-summary"] = anchor }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    HStack(spacing: 8) {
                        Text(L10n.text("ui.estimated_take_home_pay.c2558b90")).font(.caption)
                            .foregroundStyle(dashboardLabelColor)
                        InfoHelp(text: model.salaryExplanation, formula: model.salaryFormulaRows, options: model.withdrawableBenefits.map { item in
                            HelpOption(title: L10n.format("benefits.show_item", item.displayName), isOn: item.showInEstimate) {
                                model.updateBenefitOptions(id: item.id, showInEstimate: $0)
                            }
                        }, access: model.access, maskValues: showcaseMode).frame(width: 18, height: 18)
                    }.background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                    Spacer()
                    Button { openSettings(.work) } label: {
                        HStack(spacing: 6) {
                            Text(L10n.text("ui.payday.3ea9afa9")).font(.caption)
                                .foregroundStyle(dashboardLabelColor)
                            Text(model.paydayLabel).font(.caption).monospacedDigit()
                            Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).help(L10n.text("ui.pay_schedule.40744a36"))
                        .accessibilityLabel(L10n.text("ui.pay_schedule.40744a36"))
                        .accessibilityValue(model.paydayLabel)
                        .background(BrewDashboardSurface(appearance: appearance, placement: .readout))
                }
                let estimate = model.takeHomeEstimateFormula
                let estimateSize: CGFloat = model.benefitForEstimate > 0 ? 14 : 17
                OverflowAmount(text: estimate, size: estimateSize, weight: .medium)
                    .background(alignment: .leading) {
                        GeometryReader { geometry in
                            BrewDashboardSurface(appearance: appearance, placement: .readout)
                                .frame(width: min(geometry.size.width, OverflowAmount.width(estimate, size: estimateSize, weight: .medium)))
                        }
                    }
            }.padding(.horizontal, 8).background(BrewDashboardSurface(appearance: appearance, placement: .estimate))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["pay-summary"] = anchor }
            HStack(spacing: 6) {
                settingsButton; lockButton; privacyButton
                if model.workStatus.data.enabled { WorkStatusMenu(controller: model.workStatus) }
                Spacer(minLength: 0)
                clockOutButton
                ShowcaseModeButton(model: model, helpKey: "dashboard.showcase_help", showsFeedback: false)
                    .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["showcase"] = anchor }
                quitButton
                    .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["quit"] = anchor }
            }.controlSize(.small).lineLimit(1)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["footer"] = anchor }

        }.padding(22).frame(width: 430).preferredColorScheme(panelPalette.scheme).tint(panelPalette.color)
            .environment(\.locale, language.currentLocale)
    }

    private func rateMetric(large: Bool = false) -> some View {
        metric(L10n.text("ui.time_value_rate.7f5be965"), value: L10n.text(L10n.format("ui.1.aee4ea58", String(describing: amount(model.minuteRate, currencyCode: model.isTodaySettled ? model.today.currencyCode : nil)))), alignment: .center, help: model.rateExplanation, options: [
                        HelpOption(title: L10n.text("ui.include_annual_bonus.e30ae43d"), isOn: model.payroll.includeAnnualBonus) { model.updateRateOptions(annualBonus: $0) },
                    ] + model.withdrawableBenefits.map { item in
                        HelpOption(title: L10n.format("benefits.include_item", item.displayName), isOn: item.includeInRate) {
                            model.updateBenefitOptions(id: item.id, includeInRate: $0)
                        }
                    } + [
                        HelpOption(title: L10n.text("ui.deduct_tax_employee_contributions.176b107c"), isOn: model.payroll.isEnabled) { model.updateRateOptions(deduct: $0) },
                    ], hours: model.workHoursExplanation, large: large)
    }
    private func monthMetric(large: Bool = false) -> some View {
        metric(L10n.text("ui.monthly_time_value.f7582b0b"), value: amount(model.monthEarned), alignment: .center, large: large)
    }
    private func expectedMetric(large: Bool = false) -> some View {
        metric(L10n.text("ui.today_s_expected_income.2bf2322e"), value: amount(model.expectedIncome(for: model.today), currencyCode: model.today.currencyCode), alignment: .center, large: large)
    }

    private var balanceColor: Color {
        guard !model.privacy.isPrivacyModeEnabled || showcaseMode else { return .primary }
        if model.settledBalance < -0.005 { return panelPalette.danger }
        return model.settledBalance > 0.005 ? panelPalette.success : .primary
    }
    private var settingsButton: some View {
        Button { openSettings(.salary) } label: {
            Label(L10n.text("ui.settings.df3d58c7"), systemImage: "slider.horizontal.3").labelStyle(.iconOnly).frame(width: 16, height: 16)
        }.help(Text(L10n.text("ui.settings.df3d58c7")))
    }
    private var lockButton: some View {
        Button(L10n.text("ui.lock_all.32e12e99"), systemImage: "lock.fill") { model.access.lockAllData() }
            .labelStyle(.iconOnly).frame(minWidth: 24)
            .help(Text(L10n.text("ui.lock_all.32e12e99")))
    }
    private var privacyButton: some View {
        Button(LocalizedStringKey(model.privacy.isPrivacyModeEnabled ? L10n.text("ui.show_sensitive.43068b4c") : L10n.text("ui.hide_sensitive.f436386c")),
               systemImage: model.privacy.isPrivacyModeEnabled ? "eye" : "eye.slash") {
            model.access.setSensitiveInformationHidden(!model.privacy.isPrivacyModeEnabled, privacy: model.privacy)
        }.labelStyle(.iconOnly).frame(minWidth: 24)
            .help(Text(LocalizedStringKey(model.privacy.isPrivacyModeEnabled ? L10n.text("ui.show_sensitive.43068b4c") : L10n.text("ui.hide_sensitive.f436386c"))))
    }
    private var clockOutButton: some View {
        Button(LocalizedStringKey(model.isTodaySettled ? L10n.text("ui.back_to_work.671b04a8") : L10n.text(model.hasReachedShiftEnd ? "clockout.action" : "ui.clock_out_early.6b901f17"))) {
            if model.isTodaySettled { model.endClockOutCelebration(); model.tracking.setWorking(true) }
            else { model.finishToday() }
        }.buttonStyle(BrewButtonStyle(prominent: true))
            .fixedSize(horizontal: true, vertical: false)
            .disabled(!model.canClockOut)
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { value, anchor in value["clock-out"] = anchor }
    }
    private var quitButton: some View {
        Button(role: .destructive) { NSApplication.shared.terminate(nil) } label: {
            Label(L10n.text("ui.quit.498e1d59"), systemImage: "power").labelStyle(.iconOnly).frame(width: 16, height: 16).foregroundStyle(panelPalette.danger)
        }.help(Text(L10n.text("ui.quit.498e1d59")))
    }

    private func switchRow(_ title: String, value: Binding<Bool>, help: String) -> some View {
        HStack {
            HStack(spacing: 8) {
                Text(LocalizedStringKey(title)).font(.headline)
                InfoHelp(text: help).frame(width: 18, height: 18)
            }.background(BrewDashboardSurface(appearance: appearance, placement: .readout))
            Spacer(minLength: 12)
            Toggle(LocalizedStringKey(title), isOn: value).labelsHidden().toggleStyle(BrewToggleStyle(showsLabel: false))
                .accessibilityLabel(Text(LocalizedStringKey(title))).fixedSize()
        }
    }

    private func metric(_ title: String, value: String, alignment: HorizontalAlignment, help: String? = nil, options: [HelpOption] = [], hours: WorkHoursExplanation? = nil, preferredEdge: NSRectEdge? = nil, warning: Bool = false, success: Bool = false, large: Bool = false) -> some View {
        VStack(alignment: alignment, spacing: large ? 8 : 7) {
            HStack(spacing: 5) {
                Text(LocalizedStringKey(title)).font(.system(size: large ? 14 : 12, weight: large ? .medium : .regular)).foregroundStyle(dashboardLabelColor).lineLimit(2).multilineTextAlignment(.center)
                if let help {
                    InfoHelp(text: help, options: options, hours: hours, preferredEdge: preferredEdge,
                        maskValues: showcaseMode).frame(width: 18, height: 18)
                }
            }.frame(minHeight: 20)
            OverflowAmount(text: value, size: large ? 21 : 15, weight: large ? .semibold : .medium, alignment: .center).foregroundStyle(success ? panelPalette.success : warning ? panelPalette.danger : Color.primary)
        }.frame(maxWidth: .infinity)
            .background(BrewDashboardSurface(appearance: appearance, placement: .readout))
    }

    private func amount(_ value: Double, currencyCode: String? = nil, isBalance: Bool = false) -> String {
        WorkReportPresentation.money(model.currency.formatAmount(value, currencyCode: currencyCode), showcase: showcaseMode,
            unlocked: !showcaseMode || model.access.settingsUnlocked, privacyEnabled: model.privacy.isPrivacyModeEnabled,
            isBalance: isBalance, balanceIsIncome: !WorkReportPresentation.canShareBalance(
                expectedIncome: model.expectedIncome(for: model.today), timeValue: model.today.earned))
    }

}

struct ShowcaseModeButton: View {
    @ObservedObject var model: DayPerkModel
    var helpKey = "report.showcase_help"
    var showsFeedback = true

    var body: some View {
        Button {
            HoverHelpButton.closeActive()
            model.privacy.isStatisticsShowcaseEnabled.toggle()

            if model.privacy.isStatisticsShowcaseEnabled && !model.access.settingsUnlocked { model.access.unlockSettings() }
            if showsFeedback {
                ActionToastCenter.shared.show(L10n.text(model.privacy.isStatisticsShowcaseEnabled ? "report.showcase_on" : "report.showcase_off"))
            } else { ActionToastCenter.shared.dismiss() }
        } label: {
            Image(systemName: "camera").frame(width: 16, height: 16)
        }.buttonStyle(BrewButtonStyle(prominent: model.privacy.isStatisticsShowcaseEnabled))
            .accessibilityLabel(L10n.text("report.showcase"))
            .accessibilityIdentifier("showcase-mode")
            .accessibilityValue(L10n.text(model.privacy.isStatisticsShowcaseEnabled ? "report.showcase_on" : "report.showcase_off"))
            .help(L10n.text(helpKey)).disabled(model.access.isAuthenticating)
    }
}

enum StatusBarPresentation {
    static func isOverdue(seconds: Double, referenceMinutes: Int) -> Bool {
        seconds.isFinite && referenceMinutes > 0 && seconds > Double(referenceMinutes) * 60
    }
    static func amount(_ value: Double, privateMode: Bool, showcase: Bool = false, decimalPlaces: Int = 0, isWorking: Bool = true, hideWhenPaused: Bool = true, retainForCelebration: Bool = false) -> String {
        guard !privateMode, !showcase, isWorking || !hideWhenPaused || retainForCelebration else { return "" }
        return String(format: "%.*f", min(2, max(0, decimalPlaces)), value.isFinite ? max(0, value) : 0)
    }
}

enum CoffeeStatusIcon {
    static func make(active: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 24, height: 20), flipped: false) { _ in
            NSColor.black.set()
            NSGraphicsContext.saveGraphicsState()

            let tilt = AffineTransform(translationByX: 12, byY: 8)
            var transform = tilt
            transform.rotate(byDegrees: 3)
            transform.translate(x: -12, y: -8)
            let saucer = NSBezierPath(ovalIn: NSRect(x: 1.2, y: 1.7, width: 20.8, height: 5.2))
            saucer.appendOval(in: NSRect(x: 3.2, y: 3.1, width: 16.8, height: 2.5))
            saucer.windingRule = .evenOdd
            saucer.transform(using: transform); saucer.fill()

            let cup = NSBezierPath()
            cup.move(to: NSPoint(x: 3.7, y: 12))
            cup.curve(to: NSPoint(x: 17.5, y: 13.05), controlPoint1: NSPoint(x: 3.7, y: 15.2), controlPoint2: NSPoint(x: 15.6, y: 15.2))
            cup.curve(to: NSPoint(x: 18.3, y: 12.4), controlPoint1: NSPoint(x: 17.85, y: 12.65), controlPoint2: NSPoint(x: 17.95, y: 12.4))
            cup.curve(to: NSPoint(x: 20.15, y: 13.05), controlPoint1: NSPoint(x: 18.65, y: 12.4), controlPoint2: NSPoint(x: 19.2, y: 13.05))
            cup.curve(to: NSPoint(x: 22.6, y: 10.8), controlPoint1: NSPoint(x: 21.65, y: 13.05), controlPoint2: NSPoint(x: 22.6, y: 12.1))
            cup.curve(to: NSPoint(x: 16.3, y: 6), controlPoint1: NSPoint(x: 22.6, y: 8.6), controlPoint2: NSPoint(x: 18.6, y: 8.3))
            cup.curve(to: NSPoint(x: 6, y: 5.7), controlPoint1: NSPoint(x: 14, y: 3.7), controlPoint2: NSPoint(x: 7.2, y: 4.3))
            cup.curve(to: NSPoint(x: 3.7, y: 12), controlPoint1: NSPoint(x: 4.6, y: 7.333), controlPoint2: NSPoint(x: 3.7, y: 9.2))
            cup.close()
            cup.appendOval(in: NSRect(x: 5.2, y: 11.4, width: 11.3, height: 2))
            cup.move(to: NSPoint(x: 18.25, y: 10.9))
            cup.curve(to: NSPoint(x: 19.8, y: 11.95), controlPoint1: NSPoint(x: 18.6, y: 11.65), controlPoint2: NSPoint(x: 19.1, y: 11.95))
            cup.curve(to: NSPoint(x: 21.2, y: 10.8), controlPoint1: NSPoint(x: 20.65, y: 11.95), controlPoint2: NSPoint(x: 21.2, y: 11.5))
            cup.curve(to: NSPoint(x: 17.9, y: 8.05), controlPoint1: NSPoint(x: 21.2, y: 9.65), controlPoint2: NSPoint(x: 19.6, y: 8.75))
            cup.curve(to: NSPoint(x: 17.55, y: 8.4), controlPoint1: NSPoint(x: 17.6, y: 7.9265), controlPoint2: NSPoint(x: 17.45, y: 8.05))
            cup.curve(to: NSPoint(x: 18.25, y: 10.9), controlPoint1: NSPoint(x: 17.85, y: 9.45), controlPoint2: NSPoint(x: 17.9, y: 10.15))
            cup.close()
            cup.windingRule = .evenOdd
            cup.transform(using: transform); cup.fill()

            NSGraphicsContext.saveGraphicsState()
            cup.addClip()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            let rim = NSBezierPath()
            rim.move(to: NSPoint(x: 4.4, y: 10.9))
            rim.curve(to: NSPoint(x: 17.4, y: 10.9), controlPoint1: NSPoint(x: 6.5, y: 8.7), controlPoint2: NSPoint(x: 15, y: 8.7))
            rim.lineWidth = 0.85; rim.transform(using: transform); rim.stroke()
            let foot = NSBezierPath()
            foot.move(to: NSPoint(x: 6, y: 6.4))
            foot.curve(to: NSPoint(x: 16.3, y: 6.6), controlPoint1: NSPoint(x: 8.3, y: 4.9), controlPoint2: NSPoint(x: 14.6, y: 5.1))
            foot.lineWidth = 0.7; foot.transform(using: transform); foot.stroke()
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.restoreGraphicsState()
            if active {
                for (x, height) in [(6.0, 3.5), (10.0, 3.7), (14.0, 3.5)] {
                    let steam = NSBezierPath()
                    steam.move(to: NSPoint(x: x, y: 15.3))
                    steam.curve(to: NSPoint(x: x + 0.6, y: 15.3 + height),
                                controlPoint1: NSPoint(x: x - 1.8, y: 16.7), controlPoint2: NSPoint(x: x + 2.2, y: 17.7))
                    steam.lineWidth = 0.95; steam.lineCapStyle = .round; steam.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

enum DashboardWorkStatus: Equatable {
    case working, paused, overtime, unpaidOvertime, clockedOut
    init(isWorking: Bool, isSettled: Bool, isRegisteredOvertime: Bool, exceededReference: Bool) {
        if isSettled { self = .clockedOut }
        else if !isWorking { self = .paused }
        else if exceededReference { self = .unpaidOvertime }
        else { self = isRegisteredOvertime ? .overtime : .working }
    }
    var titleKey: String {
        switch self {
        case .working: return "ui.working.f4208226"
        case .paused: return "ui.paused.eb0c326b"
        case .overtime: return "ui.overtime.00b738a1"
        case .unpaidOvertime: return "dashboard.unpaid_overtime_active"
        case .clockedOut: return "ui.clocked_out.c437314b"
        }
    }
}
