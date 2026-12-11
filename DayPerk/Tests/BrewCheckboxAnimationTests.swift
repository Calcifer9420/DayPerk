import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewCheckboxAnimationTests {
    @Test func selectingUsesTheFullDrawingIntervalAndReversalsKeepThePresentedShape() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let entrance = BrewCheckboxMotion(checked: false).toggling(to: true, at: start)
        let early = entrance.frame(at: start.addingTimeInterval(0.06))
        let middle = entrance.frame(at: start.addingTimeInterval(0.19))
        let late = entrance.frame(at: start.addingTimeInterval(0.30))
        #expect(early.progress > 0 && early.progress < 0.1 && early.opacity > 0.5)
        #expect(abs(middle.progress - 0.5) < 0.0001 && middle.opacity == 1)
        #expect(late.progress > middle.progress && late.progress < 1 && !late.finished)
        #expect(entrance.frame(at: start.addingTimeInterval(0.39)).finished)
        let cancellationTime = start.addingTimeInterval(0.19)
        let exit = entrance.toggling(to: false, at: cancellationTime)
        let fading = exit.frame(at: cancellationTime.addingTimeInterval(0.05))
        #expect(fading.progress == middle.progress && fading.opacity < middle.opacity && fading.opacity > 0)
        let reversalTime = cancellationTime.addingTimeInterval(0.05)
        let reversed = exit.toggling(to: true, at: reversalTime)
        let first = reversed.frame(at: reversalTime)
        #expect(first.progress == fading.progress && first.opacity == fading.opacity)
        #expect(reversed.frame(at: reversalTime.addingTimeInterval(0.1)).progress > first.progress)
        let settled = BrewCheckboxMotion(checked: true).toggling(to: false, at: start)
        for interval in [0.0, 0.04, 0.08, 0.12] {
            #expect(settled.frame(at: start.addingTimeInterval(interval)).progress == 1)
        }
    }

    @Test func everyThemeHasDistinctNativeIntermediateFramesAndAStableFinalMark() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for style in BrewVisualStyle.allCases {
            let frames = try [0.0, 0.2, 0.5, 0.8, 1.0].map { try render(indicator(style, phase: $0)) }
            #expect(Set(try frames.map(png)).count == frames.count, Comment(rawValue: style.rawValue))
            let final = frames[4]
            #expect(frames.allSatisfy { $0.size == final.size })
            let markColor = (style == .ink ? style.palette().nsColor : style.palette().isDark ? style.palette().canvasNSColor : .white)
                .usingColorSpace(.deviceRGB)!
            let markPixels = colors(final).filter { distance($0, markColor) < 0.1 }.count
            #expect(markPixels >= 10, Comment(rawValue: style.rawValue + " final mark"))
            try png(frames[2]).write(to: directory.appendingPathComponent(style.rawValue + "-middle.png"))
            try png(final).write(to: directory.appendingPathComponent(style.rawValue + "-final.png"))
        }
        let gallery = VStack(spacing: 0) {
            HStack {
                Text("Theme").frame(width: 150, alignment: .leading)
                ForEach(["Off", "20%", "50%", "80%", "On"], id: \.self) { Text($0).frame(width: 64) }
            }.font(.system(size: 12, weight: .semibold)).padding(12).background(Color.white)
            ForEach(BrewVisualStyle.allCases) { style in
                HStack(spacing: 0) {
                    Text(style.title).font(.system(size: 13, weight: .semibold)).frame(width: 150, alignment: .leading)
                    ForEach([0.0, 0.2, 0.5, 0.8, 1.0], id: \.self) { phase in
                        BrewCheckboxArtwork(style: style, palette: style.palette(), progress: phase)
                            .frame(width: 64, height: 48)
                    }
                }.padding(.horizontal, 12).foregroundStyle(style.palette().color).background(style.palette().canvas)
            }
        }.transaction { $0.disablesAnimations = true }
        try png(render(gallery)).write(to: directory.appendingPathComponent("all-themes-native-frames.png"))
        print("复选框原生中间帧与终帧：" + directory.path)
    }

    @Test func transientMaterialsReachTheCheckboxCornersAndDisappearAtBothEndpoints() throws {
        var signatures = Set<Data>()
        for style in BrewVisualStyle.allCases where style != .ink {
            let off = try render(transition(style, phase: 0))
            let early = try render(transition(style, phase: 0.25))
            let middle = try render(transition(style, phase: 0.5))
            let late = try render(transition(style, phase: 0.75))
            let final = try render(transition(style, phase: 1))
            #expect(colors(off).allSatisfy { $0.alphaComponent == 0 })
            #expect(colors(final).allSatisfy { $0.alphaComponent == 0 })
            #expect(colors(middle).filter { $0.alphaComponent > 0.1 }.count > 10, Comment(rawValue: style.rawValue))
            #expect(try png(early) != png(middle) && png(middle) != png(late), Comment(rawValue: style.rawValue))
            signatures.insert(try png(middle))
            var cornerPixels = 0
            for y in 0 ..< middle.pixelsHigh {
                for x in 0 ..< middle.pixelsWide where x < 17 || y < 17 || x >= 49 || y >= 49 {
                    if middle.colorAt(x: x, y: y)!.alphaComponent > 0.1 { cornerPixels += 1 }
                }
                for x in 0 ..< middle.pixelsWide where x < 9 || y < 9 || x >= 57 || y >= 57 {
                    #expect(middle.colorAt(x: x, y: y)!.alphaComponent == 0, Comment(rawValue: style.rawValue + " overflow"))
                }
            }
            #expect(cornerPixels >= 4, Comment(rawValue: style.rawValue + " visible corner feedback"))
        }
        #expect(signatures.count == BrewVisualStyle.allCases.count - 1)
    }

    @Test func reducedMotionSnapsToStableStatesWithoutTransientEffects() throws {
        for style in BrewVisualStyle.allCases {
            let off = try render(indicator(style, phase: 0).environment(\._accessibilityReduceMotion, true))
            let early = try render(indicator(style, phase: 0.25).environment(\._accessibilityReduceMotion, true))
            let late = try render(indicator(style, phase: 0.75).environment(\._accessibilityReduceMotion, true))
            let on = try render(indicator(style, phase: 1).environment(\._accessibilityReduceMotion, true))
            #expect(try png(off) == png(early), Comment(rawValue: style.rawValue))
            #expect(try png(on) == png(late), Comment(rawValue: style.rawValue))
            #expect(try png(off) != png(on))
        }
    }

    @Test func invalidProgressHasFiniteStableRendering() throws {
        for style in BrewVisualStyle.allCases {
            let off = try png(render(indicator(style, phase: 0)))
            #expect(try png(render(indicator(style, phase: .nan))) == off)
            #expect(try png(render(indicator(style, phase: -.infinity))) == off)
            #expect(try png(render(indicator(style, phase: -1))) == off)
            #expect(try png(render(indicator(style, phase: 2))) == png(render(indicator(style, phase: 1))))
        }
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func nativeEntranceDrawsContinuouslyAndUncheckingOnlyFadesTheSameMark() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var evidence: [[String: Any]] = []
        for style in BrewVisualStyle.allCases {
            let model = CheckboxAnimationModel()
            let host = NSHostingView(rootView: CheckboxAnimationHarness(model: model, style: style, goalRenderer: true))
            host.frame = CGRect(x: 0, y: 0, width: 260, height: 72)
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 260, height: 72),
                styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            #expect(!window.isVisible && !window.isKeyWindow)
            defer { window.orderOut(nil); window.contentView = nil; window.close() }
            try await Task.sleep(for: .milliseconds(80))
            let off = try capture(host)
            let point = host.convert(CGPoint(x: 27, y: 36), to: nil)
            let began = Date()
            try await click(point, in: window)
            #expect(model.checked, Comment(rawValue: style.rawValue))
            var entrance = [try capture(host)], elapsed = [Date().timeIntervalSince(began)]
            for delay in [20, 35, 55] {
                try await Task.sleep(for: .milliseconds(delay))
                entrance.append(try capture(host)); elapsed.append(Date().timeIntervalSince(began))
            }
            try await Task.sleep(for: .milliseconds(320))
            let final = try capture(host)
            #expect(off != final && entrance.allSatisfy { $0 != final }, Comment(rawValue: style.rawValue + " no early final frame"))
            #expect(Set(entrance).count >= 3, Comment(rawValue: style.rawValue + " continuous entrance"))
            #expect(final == (try capture(host)))
            try await click(point, in: window)
            #expect(!model.checked)
            try await Task.sleep(for: .milliseconds(15))
            let fadeEarly = try capture(host)
            try await Task.sleep(for: .milliseconds(35))
            let fadeLater = try capture(host)
            try await Task.sleep(for: .milliseconds(220))
            #expect(try capture(host) == off, Comment(rawValue: style.rawValue + " stable off"))
            #expect(fadeEarly != final && fadeEarly != off && fadeEarly != fadeLater, Comment(rawValue: style.rawValue + " fades"))
            var strokeCounts: [Int] = []
            if style == .ink {
                let mask = try markMask(off: off, on: final)
                #expect(mask.count > 25)
                strokeCounts = try entrance.map { try visibleMarkPixels($0, off: off, mask: mask) }
                #expect(zip(strokeCounts, strokeCounts.dropFirst()).allSatisfy { $0.0 <= $0.1 + 2 }, "毛笔入场笔触不得先完整再退回")
                #expect(strokeCounts.first! < strokeCounts.last!)
                for fade in [fadeEarly, fadeLater] {
                    let ratios = try fadeRatios(fade, off: off, on: final, mask: mask).sorted()
                    #expect(ratios[ratios.count * 9 / 10] - ratios[ratios.count / 10] < 0.16, "取消时同一笔形整体淡出，不得倒放擦除")
                }
            }
            for (index, frame) in entrance.enumerated() {
                try frame.write(to: directory.appendingPathComponent(style.rawValue + "-entrance-" + String(index) + ".png"))
            }
            try final.write(to: directory.appendingPathComponent(style.rawValue + "-actual-final.png"))
            try fadeEarly.write(to: directory.appendingPathComponent(style.rawValue + "-fade-early.png"))
            try fadeLater.write(to: directory.appendingPathComponent(style.rawValue + "-fade-later.png"))
            evidence.append(["style": style.rawValue, "entranceSeconds": elapsed, "inkStrokePixelCounts": strokeCounts,
                "entranceHasNoEarlyFinalFrame": off != final && entrance.allSatisfy { $0 != final },
                "uncheckRestoresOriginal": try capture(host) == off])
        }
        try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
            .write(to: directory.appendingPathComponent("native-checkbox-frames.json"))
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func rapidNativeReversalsStayInterruptibleAndReducedMotionSnaps() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        for reduceMotion in [false, true] {
            for style in BrewVisualStyle.allCases {
                let model = CheckboxAnimationModel()
                let host = NSHostingView(rootView: CheckboxAnimationHarness(model: model, style: style)
                    .environment(\._accessibilityReduceMotion, reduceMotion))
                host.frame = CGRect(x: 0, y: 0, width: 260, height: 72)
                let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 260, height: 72),
                    styleMask: .borderless, backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = host
                #expect(!window.isVisible && !window.isKeyWindow)
                defer { window.orderOut(nil); window.contentView = nil; window.close() }
                try await Task.sleep(for: .milliseconds(70))
                let off = try capture(host), point = host.convert(CGPoint(x: 27, y: 36), to: nil)
                try await click(point, in: window)
                let first = try capture(host)
                try await Task.sleep(for: .milliseconds(55))
                try await click(point, in: window)
                try await Task.sleep(for: .milliseconds(25))
                try await click(point, in: window)
                #expect(model.checked)
                try await Task.sleep(for: .milliseconds(450))
                let final = try capture(host)
                let stable = try capture(host)
                #expect(final != off && final == stable)
                if reduceMotion { #expect(first == final, "减少动态效果应即时显示终态") }
                try await click(point, in: window)
                let firstOff = try capture(host)
                try await Task.sleep(for: .milliseconds(220))
                #expect(try capture(host) == off)
                if reduceMotion { #expect(firstOff == off) }
            }
        }
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
    }

    @Test(.enabled(if: Bundle.main.bundleIdentifier?.hasPrefix("app.dayperk.tests.") == true))
    func hiddenAccessibilityOrBindingUpdatesAndMotionDrivenFramesKeepEveryThemeIsolated() async throws {
        let before = UserDataStore.shared.dictionaryRepresentation()
        let output = directory.appendingPathComponent("background-motion")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var evidence: [[String: Any]] = []
        for style in BrewVisualStyle.allCases {
            let model = CheckboxAnimationModel()
            let host = NSHostingView(rootView: CheckboxAnimationHarness(model: model, style: style, goalRenderer: true)
                .environment(\._accessibilityReduceMotion, true))
            host.frame = CGRect(x: 0, y: 0, width: 260, height: 72)
            let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 260, height: 72),
                styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host
            defer { window.contentView = nil; window.close() }
            #expect(!window.isVisible && !window.isKeyWindow)
            try await Task.sleep(for: .milliseconds(30))
            let off = try capture(host)
            let requestedPress = accessibilityButton(in: host)?.accessibilityPerformPress() == true
            try await Task.sleep(for: .milliseconds(30))
            let accessibilityChangedBinding = requestedPress && model.checked
            if !accessibilityChangedBinding { model.checked = true }
            try await Task.sleep(for: .milliseconds(30))
            let on = try capture(host)
            #expect(model.checked && off != on, Comment(rawValue: style.rawValue + " hidden selection"))
            model.checked = false
            try await Task.sleep(for: .milliseconds(30))
            #expect(try capture(host) == off, Comment(rawValue: style.rawValue + " hidden deselection"))
            #expect(!window.isVisible && !window.isKeyWindow)
            let entrance = BrewCheckboxMotion(checked: false).toggling(to: true, at: start)
            let frames = try [0.0, 0.06, 0.14, 0.25, 0.39].map { interval in
                let frame = entrance.frame(at: start.addingTimeInterval(interval))
                return try png(render(BrewCheckboxArtwork(style: style, palette: style.palette(), progress: frame.progress,
                    selectionOpacity: frame.opacity).padding(8).transaction { $0.disablesAnimations = true }))
            }
            #expect(Set(frames).count == frames.count, Comment(rawValue: style.rawValue + " motion-driven entrance"))
            let exit = BrewCheckboxMotion(checked: true).toggling(to: false, at: start)
            let fades = try [0.0, 0.04, 0.09, 0.17].map { interval in
                let frame = exit.frame(at: start.addingTimeInterval(interval))
                #expect(frame.progress == 1)
                return try png(render(BrewCheckboxArtwork(style: style, palette: style.palette(), progress: frame.progress,
                    selectionOpacity: frame.opacity).padding(8).transaction { $0.disablesAnimations = true }))
            }
            #expect(Set(fades).count == fades.count && fades.last == frames.first)
            for (index, frame) in frames.enumerated() { try frame.write(to: output.appendingPathComponent(style.rawValue + "-motion-" + String(index) + ".png")) }
            for (index, frame) in fades.enumerated() { try frame.write(to: output.appendingPathComponent(style.rawValue + "-fade-" + String(index) + ".png")) }
            evidence.append(["style": style.rawValue, "selectionInput": accessibilityChangedBinding ? "accessibilityPerformPress" : "published-binding",
                "framesInput": "BrewCheckboxMotion", "windowVisible": window.isVisible, "keyWindow": window.isKeyWindow])
        }
        try JSONSerialization.data(withJSONObject: evidence, options: [.prettyPrinted, .sortedKeys])
            .write(to: output.appendingPathComponent("background-checkbox-evidence.json"))
        #expect(NSDictionary(dictionary: UserDataStore.shared.dictionaryRepresentation()).isEqual(to: before))
    }

    private func accessibilityButton(in value: Any) -> (any NSAccessibilityProtocol)? {
        guard let element = value as? NSAccessibilityProtocol else { return nil }
        if element.accessibilityIdentifier() == "checkbox-animation", element.accessibilityRole() == .button { return element }
        for child in element.accessibilityChildren() ?? [] {
            if let button = accessibilityButton(in: child) { return button }
        }
        return nil
    }

    private func markMask(off: Data, on: Data) throws -> [(Int, Int)] {
        let first = try #require(NSBitmapImageRep(data: off)), last = try #require(NSBitmapImageRep(data: on))
        return (0 ..< first.pixelsHigh).flatMap { y in
            (0 ..< first.pixelsWide).compactMap { x in
                let a = first.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!, b = last.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
                return max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent), abs(a.blueComponent - b.blueComponent)) > 0.42 ? (x, y) : nil
            }
        }
    }
    private func visibleMarkPixels(_ data: Data, off: Data, mask: [(Int, Int)]) throws -> Int {
        let frame = try #require(NSBitmapImageRep(data: data)), first = try #require(NSBitmapImageRep(data: off))
        return mask.filter { x, y in distance(frame.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!, first.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!) > 0.35 }.count
    }
    private func fadeRatios(_ data: Data, off: Data, on: Data, mask: [(Int, Int)]) throws -> [Double] {
        let frame = try #require(NSBitmapImageRep(data: data)), first = try #require(NSBitmapImageRep(data: off)), last = try #require(NSBitmapImageRep(data: on))
        return mask.map { x, y in
            let a = first.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!, b = last.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!, current = frame.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)!
            let full = [b.redComponent - a.redComponent, b.greenComponent - a.greenComponent, b.blueComponent - a.blueComponent]
            let delta = [current.redComponent - a.redComponent, current.greenComponent - a.greenComponent, current.blueComponent - a.blueComponent]
            return Double(zip(full, delta).reduce(0) { $0 + $1.0 * $1.1 } / full.reduce(0) { $0 + $1 * $1 })
        }
    }

    private var directory: URL { FileManager.default.temporaryDirectory.appendingPathComponent("DayPerkCheckboxAnimationReview") }

    private func indicator(_ style: BrewVisualStyle, phase: Double) -> some View {
        BrewCheckboxArtwork(style: style, palette: style.palette(), progress: phase)
            .padding(8).transaction { $0.disablesAnimations = true }
    }

    private func transition(_ style: BrewVisualStyle, phase: Double) -> some View {
        Canvas { context, _ in
            context.translateBy(x: 8, y: 8)
            BrewCheckboxArtwork.drawTransition(in: &context, style: style, palette: style.palette(), phase: phase)
        }.frame(width: 33, height: 33)
    }

    private func render<V: View>(_ view: V) throws -> NSBitmapImageRep {
        let host = NSHostingView(rootView: view)
        host.sizingOptions = [.intrinsicContentSize]; host.safeAreaRegions = []
        let window = NSWindow(contentRect: CGRect(x: -10000, y: -10000, width: 600, height: 800),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
            #expect(!window.isVisible && !window.isKeyWindow)
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        window.setContentSize(size); host.frame = CGRect(origin: .zero, size: size); host.layoutSubtreeIfNeeded()
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * 2)), pixelsHigh: Int(ceil(size.height * 2)),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = size; host.cacheDisplay(in: host.bounds, to: bitmap)
        return bitmap
    }

    private func capture<V: View>(_ host: NSHostingView<V>) throws -> Data {
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try png(bitmap)
    }

    private func png(_ bitmap: NSBitmapImageRep) throws -> Data { try #require(bitmap.representation(using: .png, properties: [:])) }
    private func colors(_ bitmap: NSBitmapImageRep) -> [NSColor] {
        (0 ..< bitmap.pixelsHigh).flatMap { y in (0 ..< bitmap.pixelsWide).map { x in bitmap.colorAt(x: x, y: y)!.usingColorSpace(.deviceRGB)! } }
    }
    private func distance(_ a: NSColor, _ b: NSColor) -> CGFloat {
        abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent) + abs(a.alphaComponent - b.alphaComponent)
    }
    private func click(_ point: CGPoint, in window: NSWindow) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
            #expect(!window.isVisible && !window.isKeyWindow)
            window.sendEvent(event)
            #expect(!window.isVisible && !window.isKeyWindow)
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}

@MainActor private final class CheckboxAnimationModel: ObservableObject {
    @Published var checked = false
}

private struct CheckboxAnimationHarness: View {
    @ObservedObject var model: CheckboxAnimationModel
    let style: BrewVisualStyle
    var goalRenderer = false
    var body: some View {
        Group {
            if goalRenderer {
                Toggle("Animated option", isOn: $model.checked).toggleStyle(RewardGoalCheckboxStyle()).modifier(BrewRewardGoalsTheme())
            } else {
                Toggle("Animated option", isOn: $model.checked).toggleStyle(BrewToggleStyle(checkbox: true))
            }
        }
            .accessibilityIdentifier("checkbox-animation")
            .frame(maxWidth: .infinity, alignment: .leading).padding(18)
            .frame(width: 260, height: 72).background(style.palette().canvas)
            .environment(\.brewVisualStyleOverride, style).environment(\.brewPaletteOverride, style.palette())
            .environment(\.colorScheme, style.palette().scheme)
    }
}
