import AppKit
import SwiftUI
@testable import DayPerk
import Testing

@Suite(.serialized)
struct HelpPopoverTests {
    @MainActor @Test(arguments: BrewVisualStyle.allCases)
    func windowMouseMovementOpensThemedHelpWithoutClickOrAction(_ style: BrewVisualStyle) async throws {
        let appearance = AppearanceSettings.shared, previousStyle = AppearanceSettings.shared.style
        appearance.selectStyle(style)
        defer { appearance.selectStyle(previousStyle) }
        let screen = try #require(NSScreen.main).visibleFrame
        let window = NSWindow(contentRect: NSRect(x: screen.midX - 215, y: screen.midY - 200, width: 430, height: 400),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
        window.identifier = NSUserInterfaceItemIdentifier("DayPerk-preferences")
        let host = NSHostingView(rootView: InfoHelp(text: "悬浮移动事件回归。无需点击。").frame(width: 18, height: 18)
            .frame(width: 430, height: 400).background(BrewSecondarySurface()))
        host.sizingOptions = []; window.contentView = host
        window.orderFront(nil); host.layoutSubtreeIfNeeded()
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.close() }

        try await Task.sleep(for: .milliseconds(150))
        host.layoutSubtreeIfNeeded()
        let button = try #require(Self.questions(in: host).first)
        #expect(window.acceptsMouseMovedEvents)
        #expect(!button.visibleRect.isEmpty)
        var routedMoves = 0
        var routedPoint: NSPoint?
        let monitor = try #require(NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { event in
            if event.window === window {
                routedMoves += 1
                routedPoint = button.convert(event.locationInWindow, from: nil)
            }
            return event
        })
        defer { NSEvent.removeMonitor(monitor) }
        let point = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
        let move = try #require(NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 0, pressure: 0))

        NSApp.sendEvent(move)
        #expect(routedMoves == 1)
        let hit = try #require(routedPoint)
        #expect(button.bounds.contains(hit))
        for _ in 0 ..< 20 {
            if NSApp.windows.contains(where: { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible }) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let help = try #require(NSApp.windows.first { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible } as? HelpBubblePanel)
        #expect(help.pointer != nil)
        #expect(help.appearance?.name == AppearanceSettings.shared.palette.appKitAppearance?.name)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true),
        arguments: [BrewVisualStyle.custom, .gothic, .anime, .western])
    func slowPointerTransitKeepsBothHelpLevelsOpenAndClosesOffTheRoute(_ style: BrewVisualStyle) async throws {
        try #require(Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true,
            "跨窗事件只在隔离测试宿主执行")
        let appearance = AppearanceSettings.shared, previousStyle = AppearanceSettings.shared.style
        appearance.selectStyle(style)
        defer { appearance.selectStyle(previousStyle) }
        let screen = try #require(NSScreen.main).visibleFrame
        let window = NSWindow(contentRect: NSRect(x: screen.midX - 215, y: screen.midY - 200, width: 430, height: 400),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
        window.identifier = NSUserInterfaceItemIdentifier("DayPerk-dashboard")
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 430, height: 400))
        let question = HoverHelpButton()
        question.frame.origin = NSPoint(x: 120, y: 190)
        question.explanation = "虚构悬浮路径示例。"
        question.hours = WorkHoursExplanation(title: "虚构参考工时", detail: "虚构工时说明",
            rows: [HelpFormulaRow(amount: "8 小时", label: "虚构工时")])
        let otherButton = NSButton(title: "示例", target: nil, action: nil)
        otherButton.frame = NSRect(x: 370, y: 10, width: 50, height: 24)
        host.addSubview(question); host.addSubview(otherButton)
        window.contentView = host; window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.close() }
        try await Task.sleep(for: .milliseconds(150))

        func rect(of button: HoverHelpButton) throws -> NSRect {
            let source = try #require(button.window)
            return source.convertToScreen(button.convert(button.bounds, to: nil))
        }
        func move(to point: NSPoint, through source: NSWindow) throws {
            let event = try #require(NSEvent.mouseEvent(with: .mouseMoved,
                location: source.convertPoint(fromScreen: point), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: source.windowNumber,
                context: nil, eventNumber: 0, clickCount: 0, pressure: 0))
            NSApp.sendEvent(event)
        }
        func open(from button: HoverHelpButton) async throws -> HelpBubblePanel {
            let existing = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
            let question = try rect(of: button)
            try move(to: NSPoint(x: question.midX, y: question.midY), through: try #require(button.window))
            for _ in 0 ..< 20 {
                if let panel = NSApp.windows.first(where: {
                    $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible && !existing.contains(ObjectIdentifier($0))
                }) as? HelpBubblePanel { panel.alphaValue = 0; panel.ignoresMouseEvents = true; return panel }
                try await Task.sleep(for: .milliseconds(25))
            }
            throw NSError(domain: "HelpTransit", code: 1, userInfo: [NSLocalizedDescriptionKey: "鼠标移动后帮助未打开"])
        }
        func cross(from button: HoverHelpButton, to panel: HelpBubblePanel, returning: Bool = false) async throws {
            let source = try #require(button.window), question = try rect(of: button)
            let pointer = try #require(panel.pointer)
            let tip = pointer.tip(in: panel.frame.size)
            var destination = NSPoint(x: panel.frame.minX + tip.x, y: panel.frame.maxY - tip.y)
            switch pointer.edge {
            case .left: destination.x += HelpBubblePointer.inset + 4
            case .right: destination.x -= HelpBubblePointer.inset + 4
            case .top: destination.y -= HelpBubblePointer.inset + 4
            case .bottom: destination.y += HelpBubblePointer.inset + 4
            }
            let start = NSPoint(x: question.midX, y: question.midY)
            let fractions: [CGFloat] = returning ? [1, 0.66, 0.33, 0] : [0, 0.33, 0.66, 1]
            for fraction in fractions {
                let point = NSPoint(x: start.x + (destination.x - start.x) * fraction,
                                    y: start.y + (destination.y - start.y) * fraction)
                try move(to: point, through: panel.frame.contains(point) ? panel : source)

                try await Task.sleep(for: .milliseconds(300))
                try #require(panel.isVisible, Comment(rawValue: "\(style.rawValue)跨越\(pointer.edge)连接区时说明提前关闭，进度\(fraction)"))
            }
        }
        let secondary = try await open(from: question)
        try await cross(from: question, to: secondary)
        let secondaryContent = try #require(secondary.contentView)
        let nested = try #require(Self.questions(in: secondaryContent).first)
        let tertiary = try await open(from: nested)
        try await cross(from: nested, to: tertiary)
        #expect(secondary.isVisible)
        try await cross(from: nested, to: tertiary, returning: true)
        try await cross(from: question, to: secondary, returning: true)
        #expect(secondary.isVisible)

        #expect(host.hitTest(NSPoint(x: 400, y: 20)) === otherButton, "连接热区不能创建覆盖其它按钮的视图")
        try move(to: window.convertPoint(toScreen: NSPoint(x: 400, y: 20)), through: window)
        try await Task.sleep(for: .milliseconds(350))
        #expect(!secondary.isVisible && !tertiary.isVisible)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true),
        arguments: [BrewVisualStyle.ukiyoe, .porcelain, .gothic, .anime])
    func rootBubblesStayOutsideMetricsAtEitherScreenEdge(_ style: BrewVisualStyle) throws {
        let appearance = AppearanceSettings.shared, previous = AppearanceSettings.shared.style
        appearance.selectStyle(style)
        defer { appearance.selectStyle(previous) }
        let screen = try #require(NSScreen.main).visibleFrame
        let width: CGFloat = 430, height: CGFloat = 400
        try #require(screen.width >= width + 362)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkHelpPositionCleanup")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let cases = [("right-room", screen.minX, CGFloat(350)),
                     ("right-edge", screen.maxX - width, CGFloat(350)),
                     ("left-room", screen.maxX - width, CGFloat(70)),
                     ("left-edge", screen.minX, CGFloat(70))]
        for (name, x, questionX) in cases {
            let window = NSWindow(contentRect: NSRect(x: x, y: screen.midY - height / 2, width: width, height: height),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
            window.identifier = NSUserInterfaceItemIdentifier("DayPerk-dashboard")
            let host = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
            let backdrop = NSHostingView(rootView: BrewStyleBackdrop(style: style, palette: appearance.palette)
                .frame(width: width, height: height))
            backdrop.sizingOptions = []; backdrop.frame = host.bounds
            host.addSubview(backdrop)
            let label = NSTextField(labelWithString: "虚构数据 · ¥X.XX")
            label.frame = NSRect(x: 32, y: 170, width: 330, height: 40)
            label.font = .systemFont(ofSize: 24, weight: .semibold)
            host.addSubview(label)
            let button = HoverHelpButton()
            button.frame.origin = NSPoint(x: questionX, y: 220)
            button.explanation = "差额为正：摸鱼赚了\n差额为负：无偿加班"
            host.addSubview(button)
            window.contentView = host; window.orderFront(nil); host.layoutSubtreeIfNeeded()
            defer { HoverHelpButton.closeActive(); window.contentView = nil; window.orderOut(nil); window.close() }
            try Self.checkPosition(of: button, context: style.rawValue + "/" + name, capture: { panel in
                #expect(!panel.frame.intersects(window.frame), "屏边气泡不能盖住主浮窗金额")
                let opensRight = name == "right-room" || name == "left-edge"
                #expect(opensRight ? panel.frame.minX == window.frame.maxX : panel.frame.maxX == window.frame.minX)
                #expect((panel as? HelpBubblePanel)?.pointer?.edge == (opensRight ? .left : .right))
                if style == .ukiyoe {
                    try Self.writeReviewPNG(source: window, popover: panel,
                        to: output.appendingPathComponent(name + ".png"))
                }
            })
        }
        print("气泡位置隔离截图：" + output.path)
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func realPreferencesHeaderOpensRightAndFallsBelowWithoutCoveringNavigation() async throws {
        let screen = try #require(NSScreen.main).visibleFrame
        let model = DayPerkModel(authenticate: { _, completion in completion(false) })
        defer { model.tracking.shutdown() }
        let size = PreferencesWindowLayout.defaultSize
        let window = NSWindow(contentRect: NSRect(x: screen.midX - size.width / 2,
            y: screen.midY - min(size.height, screen.height - 40) / 2,
            width: size.width, height: min(size.height, screen.height - 40)),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
        window.identifier = NSUserInterfaceItemIdentifier("DayPerk-preferences")
        let host = NSHostingView(rootView: DayPerkPreferencesView(model: model, initialPage: .today))
        host.sizingOptions = []; PreferencesWindowLayout.install(host, in: window)
        window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.contentView = nil; window.orderOut(nil); window.close() }
        try await Task.sleep(for: .milliseconds(200))
        host.layoutSubtreeIfNeeded()
        let header = try #require(Self.questions(in: host).first { $0.preferredEdge == .maxX && $0.explanation == L10n.text("correction.records_help") })
        let localQuestion = header.convert(header.bounds, to: nil)
        for constrained in [false, true] {
            if constrained {
                window.setFrameOrigin(NSPoint(x: screen.maxX - 220 - localQuestion.maxX, y: window.frame.minY))
            }
            let question = window.convertToScreen(localQuestion)
            try Self.checkPosition(of: header, context: constrained ? "真实设置标题/右侧不足" : "真实设置标题/右出", capture: { panel in
                let obstacles = HelpBubbleLayout.preferencesHeaderObstacles(source: window.frame, question: question,
                    sidebarWidth: PreferencesWindowLayout.sidebarWidth)
                #expect(obstacles.allSatisfy { !panel.frame.intersects($0) }, "标题说明不能覆盖导航或标题文字")
                if constrained {
                    #expect(panel.frame.maxY <= question.minY || panel.frame.minY >= question.maxY,
                        "右侧不足时应使用上下空间，不能跨到导航上")
                } else { #expect(abs(panel.frame.minX - question.maxX) <= 1, "实际标题问号应向右展开") }
            })
        }
    }
    @MainActor @Test func showcaseHelpKeepsItsButtonAndProtectsEveryNumericField() throws {
        let help = InfoHelp(text: "月基数 $58,655.31 ÷ 19 天 = $3.01/min",
            formula: [HelpFormulaRow(amount: "$29,327.66", label: "第 2 项")],
            options: [HelpOption(title: "计入 1 项收入", isOn: true) { _ in }],
            hours: WorkHoursExplanation(title: "每日参考计费 8 小时", detail: "8 × 60 分钟",
                rows: [HelpFormulaRow(amount: "480 分钟", label: "每日工时")]), maskValues: true)
        let host = NSHostingView(rootView: help.frame(width: 18, height: 18))
        host.frame = NSRect(x: 0, y: 0, width: 18, height: 18)
        host.layoutSubtreeIfNeeded()
        let button = try #require(Self.questions(in: host).first)
        let displayed = [button.explanation, button.accessibilityLabel() ?? ""]
            + (button.formula ?? []).flatMap { [$0.label, $0.amount] }
            + button.options.map(\.title)
            + [button.hours?.title ?? "", button.hours?.detail ?? ""]
            + (button.hours?.rows ?? []).flatMap { [$0.label, $0.amount] }
        #expect(!button.isHidden && button.isEnabled)
        #expect(displayed.allSatisfy { !$0.contains(where: \.isNumber) })
        #expect(button.explanation.contains("$XX,XXX.XX"))
        #expect(button.options.first?.isOn == true)
        #expect(button.makeContent().frame.width >= 280)
    }

    @MainActor @Test func cancelledHoverCannotAppearAfterSwitchingModes() async throws {
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 430, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.alphaValue = 0
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 430, height: 400))
        window.contentView = host; window.orderFront(nil)
        defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.close() }
        let button = HoverHelpButton(); button.explanation = "test"; host.addSubview(button)
        let event = try #require(NSEvent.enterExitEvent(with: .mouseEntered, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
        button.mouseEntered(with: event)
        HoverHelpButton.closeActive()
        try await Task.sleep(for: .milliseconds(300))
        #expect(!NSApp.windows.contains { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible })
    }

    @MainActor @Test func explanationsUseEitherSideWithoutShrinkingInteractiveContent() throws {
        let screen = try #require(NSScreen.main)
        let frame = NSRect(x: screen.visibleFrame.maxX - 430, y: screen.visibleFrame.midY - 200, width: 430, height: 400)
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSView(frame: NSRect(origin: .zero, size: frame.size))
        window.contentView = host
        let button = HoverHelpButton()
        button.frame = NSRect(x: 290, y: 180, width: 18, height: 18)
        button.explanation = WorkTimeZoneOptions.explanation
        host.addSubview(button)
        #expect(button.makeContent().frame.width == 342)
        button.preferredEdge = .maxX
        let narrow = button.makeContent()
        #expect(narrow.frame.width >= 280)
        button.frame.origin.x = 30
        let wide = button.makeContent()
        #expect(wide.frame.width == narrow.frame.width)
        #expect(narrow.frame.height >= wide.frame.height)
        #expect(narrow.frame.height < 400)
        button.options = [HelpOption(title: "计入年终奖", isOn: true) { _ in }]
        #expect(button.makeContent().frame.width == 342)
        button.formula = [HelpFormulaRow(amount: "8 小时", label: "每日参考工时")]
        #expect(button.makeContent().frame.width == 378)
        window.contentView = nil
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.documentation.") == true))
    func popoversAvoidAllAncestorsAtEveryScreenEdge() throws {
        let screen = try #require(NSScreen.main).visibleFrame
        for width in [CGFloat(430), CGFloat(980)] {
            let height: CGFloat = min(600, screen.height - 40)
            for x in [screen.minX + 8, screen.midX - width / 2, screen.maxX - width - 8] {
                for y in [screen.minY + 8, screen.midY - height / 2, screen.maxY - height - 8] {
                    let window = NSWindow(contentRect: NSRect(x: x, y: y, width: width, height: height), styleMask: [.borderless], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    window.identifier = NSUserInterfaceItemIdentifier(width == 430 ? "DayPerk-dashboard" : "DayPerk-preferences")
                    let host = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height)); window.contentView = host
                    window.alphaValue = 0; window.ignoresMouseEvents = true; window.orderFront(nil)
                    defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.close() }
                    for point in [NSPoint(x: 20, y: height - 40), NSPoint(x: width / 2, y: height / 2), NSPoint(x: width - 40, y: 20)] {
                        let button = HoverHelpButton(); button.frame.origin = point
                        button.explanation = WorkTimeZoneOptions.explanation; host.addSubview(button)
                        if width == 430 {
                            button.hours = WorkHoursExplanation(title: "每日参考计费 8 小时", detail: "每日参考工时", rows: [HelpFormulaRow(amount: "8 小时", label: "每日参考工时")])
                        }
                        try autoreleasepool { try Self.checkPosition(of: button, context: "\(width), \(point)") }
                        button.removeFromSuperview()
                    }
                }
            }
        }
    }

    @MainActor @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.documentation.") == true))
    func exportSideAwareHelpReview() throws {
        let identifier = try #require(Bundle.main.bundleIdentifier)
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkSideAwareHelpReview-" + identifier)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let screen = try #require(NSScreen.main).visibleFrame
        let width: CGFloat = 430, height = min(CGFloat(400), screen.height - 40)
        try #require(screen.width >= width + 480 && height >= 300, "位置截图需要容纳浮窗及两侧可读宽度")
        let palette = AppearanceSettings.shared.palette
        let centerX = screen.midX - width / 2, y = screen.midY - height / 2
        let cases = [("center-left", centerX, false), ("center-right", centerX, true),
                     ("screen-left-flipped", screen.minX, false)]
        for (name, x, right) in cases {
            HoverHelpButton.closeActive()
            let window = NSWindow(contentRect: NSRect(x: x, y: y, width: width, height: height),
                styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.alphaValue = 0; window.ignoresMouseEvents = true
            window.identifier = NSUserInterfaceItemIdentifier("DayPerk-dashboard")
            window.appearance = palette.appKitAppearance
            let host = NSBox(frame: NSRect(x: 0, y: 0, width: width, height: height))
            host.boxType = .custom; host.borderType = .lineBorder; host.cornerRadius = 18
            host.fillColor = palette.canvasNSColor; host.borderColor = palette.nsColor.withAlphaComponent(0.35)
            host.contentViewMargins = .zero
            window.contentView = host
            defer { HoverHelpButton.closeActive(); window.orderOut(nil); window.close() }
            func label(_ text: String, frame: NSRect, size: CGFloat, secondary: Bool = false) {
                let label = NSTextField(labelWithString: text)
                label.font = .systemFont(ofSize: size, weight: size >= 20 ? .semibold : .regular)
                label.textColor = secondary ? .secondaryLabelColor : palette.nsColor
                label.frame = frame; host.addSubview(label)
            }
            label("帮助气泡位置验收", frame: NSRect(x: 28, y: height - 64, width: 360, height: 30), size: 22)
            label("虚构示例 · 不含薪资或个人记录", frame: NSRect(x: 28, y: height - 92, width: 360, height: 22), size: 13, secondary: true)
            let rowY = height * 0.5
            label("左侧示例", frame: NSRect(x: 40, y: rowY, width: 110, height: 22), size: 16)
            label("右侧示例", frame: NSRect(x: 242, y: rowY, width: 110, height: 22), size: 16)
            label("问号在哪一侧，说明就优先在哪一侧。", frame: NSRect(x: 28, y: 44, width: 380, height: 22), size: 13, secondary: true)
            var buttons: [HoverHelpButton] = []
            for (index, buttonX) in [CGFloat(160), width - 45].enumerated() {
                let button = HoverHelpButton()
                button.frame.origin = NSPoint(x: buttonX, y: rowY + 2)
                button.explanation = (index == 0 ? "左侧说明。" : "右侧说明。") + "这是虚构的帮助内容。说明优先放在问号所在侧，侧边不足时先尝试另一侧，再尝试窗外上下位置。"
                host.addSubview(button); buttons.append(button)
            }
            window.orderFront(nil); host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
            try Self.checkPosition(of: buttons[right ? 1 : 0], context: name, capture: { popover in
                #expect(window.alphaValue == 0 && popover.alphaValue == 0)
                if name == "screen-left-flipped" {
                    #expect(!popover.frame.intersects(window.frame), "外侧有可用空间时不能覆盖主浮窗")
                    #expect(abs(popover.frame.minX - window.frame.maxX) <= 1)
                } else if right {
                    #expect(abs(popover.frame.minX - window.frame.maxX) <= 1)
                } else {
                    #expect(abs(popover.frame.maxX - window.frame.minX) <= 1)
                }
                try Self.writeReviewPNG(source: window, popover: popover, to: output.appendingPathComponent(name + ".png"))
            })
        }
    }

    @MainActor static func questions(in view: NSView) -> [HoverHelpButton] {
        (view as? HoverHelpButton).map { [$0] } ?? view.subviews.flatMap { questions(in: $0) }
    }

    @MainActor static func checkPosition(of button: HoverHelpButton, context: String, ancestors: [NSRect] = [],
                                       capture: ((NSWindow) throws -> Void)? = nil) throws {
        let source = try #require(button.window)
        let question = source.convertToScreen(button.convert(button.bounds, to: nil))
        let existing = Set(NSApp.windows.filter(\.isVisible).map(ObjectIdentifier.init))
        let action = try #require(button.action)
        NSApp.sendAction(action, to: button.target, from: button)
        let popover = try #require(NSApp.windows.first { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible && !existing.contains(ObjectIdentifier($0)) }, Comment(rawValue: context + ": 宿主 \(source.identifier?.rawValue ?? "无标识")，问号 \(question)，可见范围 \(button.visibleRect)，边界 \(button.bounds)，隐藏 \(button.isHiddenOrHasHiddenAncestor)，现有说明 \(NSApp.windows.filter { $0.identifier?.rawValue == "DayPerk-help" && $0.isVisible }.map { (ObjectIdentifier($0), $0.frame, existing.contains(ObjectIdentifier($0))) })"))
        popover.alphaValue = 0
        let frame = popover.frame
        let screen = try #require(source.screen).visibleFrame
        let local = ancestors.isEmpty && source.identifier?.rawValue == "DayPerk-preferences"
        let anchor = local ? question : source.frame
        let dx = max(0, anchor.minX - frame.maxX, frame.minX - anchor.maxX)
        let dy = max(0, anchor.minY - frame.maxY, frame.minY - anchor.maxY)
        #expect(hypot(dx, dy) <= 1, Comment(rawValue: context + ": \(anchor) -> \(frame)"))
        let preferred = button.preferredEdge ?? (question.midX < source.frame.midX ? NSRectEdge.minX : .maxX)
        let horizontal = preferred == .minX || preferred == .maxX
        let minimum: CGFloat = 2 * HelpBubblePointer.inset + (button.access?.canViewIncomeDetails == false ? 342 :
            button.formula != nil ? 340 : button.options.isEmpty && button.hours == nil ? 240 : 320)
        #expect(frame.width >= minimum, Comment(rawValue: context + ": 说明不能窄于可读宽度 \(minimum)"))
        #expect(!frame.intersects(question), Comment(rawValue: context + ": 说明不能遮住触发问号"))
        for obstacle in ancestors {
            #expect(!frame.intersects(obstacle), Comment(rawValue: context + ": 子气泡不能遮挡帮助祖先 \(obstacle)，当前 \(frame)"))
        }
        if !ancestors.isEmpty {
            #expect(!frame.intersects(source.frame), Comment(rawValue: context + ": 子气泡不能遮挡父气泡"))
        }
        if !local {
            let available = preferred == .minX ? source.frame.minX - screen.minX : screen.maxX - source.frame.maxX
            if ancestors.isEmpty, horizontal, available >= minimum {
                let edgeDistance = preferred == .minX ? abs(frame.maxX - source.frame.minX) : abs(frame.minX - source.frame.maxX)
                #expect(edgeDistance <= 1 && !frame.intersects(source.frame),
                    Comment(rawValue: context + ": 问号所在侧可容纳时，应紧贴该侧外边"))
            } else if frame.intersects(source.frame) {
                #expect(ancestors.isEmpty && horizontal && available < minimum,
                    Comment(rawValue: context + ": 只有首选外侧不足宽度的根气泡可临时遮挡本窗"))
                let oppositeSpace = preferred == .minX ? screen.maxX - source.frame.maxX : source.frame.minX - screen.minX
                #expect(oppositeSpace < minimum, "另一侧能放下时不能遮挡主浮窗")
                let alignedX = preferred == .minX ? source.frame.minX : source.frame.maxX - frame.width
                let clampedX = min(max(screen.minX, alignedX), screen.maxX - frame.width)
                #expect(abs(frame.minX - clampedX) <= 1,
                    Comment(rawValue: context + ": 本地气泡应按问号所在侧对齐本窗"))
                #expect(abs(frame.minY - question.maxY) <= 1 || abs(frame.maxY - question.minY) <= 1,
                    Comment(rawValue: context + ": 本地气泡应紧贴问号上方或下方"))
            } else {
                #expect(!frame.intersects(source.frame), Comment(rawValue: context + ": 子气泡不能遮挡宿主"))
            }
        } else if button.preferredEdge == .maxX {
            let reserved = HelpBubbleLayout.preferencesHeaderObstacles(source: source.frame, question: question,
                sidebarWidth: PreferencesWindowLayout.sidebarWidth)
            #expect(reserved.allSatisfy { !$0.intersects(frame) }, Comment(rawValue: context + ": 设置标题应避开导航和标题"))
            if screen.maxX - question.maxX >= minimum {
                #expect(abs(frame.minX - question.maxX) <= 1, Comment(rawValue: context + ": 设置标题右侧足够时优先右出"))
            }
        }
        #expect(screen.contains(frame), Comment(rawValue: context + ": \(frame) outside \(screen)"))
        #expect((popover as? HelpBubblePanel)?.pointer != nil)
        try capture?(popover)
        if let content = popover.contentView {
            for child in questions(in: content) {
                try checkPosition(of: child, context: context + " / nested", ancestors: ancestors + [popover.frame])
            }
        }
        HoverHelpButton.closeActive()
    }

    @MainActor private static func writeReviewPNG(source: NSWindow, popover: NSWindow, to url: URL) throws {
        func snapshot(_ view: NSView) throws -> NSImage {
            view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            let image = NSImage(size: view.bounds.size); image.addRepresentation(rep); return image
        }
        let sourceView = try #require(source.contentView), popoverView = try #require(popover.contentView)
        let sourceImage = try snapshot(sourceView), popoverImage = try snapshot(popoverView)

        let bounds = source.frame.union(popover.frame).insetBy(dx: -16, dy: -16)
        let image = NSImage(size: bounds.size)
        image.lockFocus()
        NSColor.windowBackgroundColor.setFill(); NSBezierPath(rect: NSRect(origin: .zero, size: bounds.size)).fill()
        for (part, frame) in [(sourceImage, source.frame), (popoverImage, popover.frame)] {
            part.draw(in: NSRect(x: frame.minX - bounds.minX, y: frame.minY - bounds.minY, width: frame.width, height: frame.height))
        }
        image.unlockFocus()
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
    }

    @Test func timeZoneHelpHasChineseTranslation() throws {
        let path = try #require(Bundle.main.path(forResource: "zh-Hans", ofType: "lproj"))
        let bundle = try #require(Bundle(path: path))
        let text = bundle.localizedString(forKey: WorkTimeZoneOptions.explanationKey, value: nil, table: "Localizable")
        #expect(text.contains("夏令时") && text.contains("UTC"))
        #expect(!text.contains("Regional presets"))
        #expect(RuleHelpText.bulleted(text).components(separatedBy: "• ").count == 4)
    }
}
