import SwiftUI

struct PaydayCelebrationState: Equatable, Identifiable {
    static let duration = 10.0
    let id = UUID()
    var started: Date?
}

extension PaydayRule {
    func includes(_ date: Date, plan: WorkPlan, calendar: Calendar) -> Bool {
        guard let payday = displayDate(on: date, plan: plan, calendar: calendar) else { return false }
        return calendar.isDate(date, inSameDayAs: payday)
    }
}

struct PaydayBackdrop: ViewModifier {
    let started: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var blur = 0.0

    func body(content: Content) -> some View {
        content.blur(radius: blur)
            .overlay {
                LinearGradient(colors: [.black.opacity(0.02), .black.opacity(0.12), .black.opacity(0.04)],
                               startPoint: .top, endPoint: .bottom).opacity(blur / 4).allowsHitTesting(false)
            }
            .task(id: started) {
                blur = 0
                guard started != nil, !reduceMotion else { return }
                do {
                    try await Task.sleep(for: .milliseconds(650))
                    withAnimation(.easeInOut(duration: 0.95)) { blur = 4 }
                    try await Task.sleep(for: .milliseconds(7400))
                    withAnimation(.easeInOut(duration: 0.85)) { blur = 0 }
                } catch { blur = 0 }
            }
    }
}

struct PaydayCelebrationView: NSViewRepresentable {
    let language: String
    let theme: BrewTheme
    var accent: NSColor? = nil
    var animationStyleID = PaydayAnimationRenderer.bean.rawValue
    var didStart: () -> Void
    var didFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static var resourceURL: URL? { PaydayArtwork.resourceURL }

    func makeNSView(context: Context) -> PassiveNativeView {
        let view = PassiveNativeView(frame: .zero)
        view.configure(language: language, accent: accent ?? theme.nsColor, reduceMotion: reduceMotion,
                       renderer: .resolve(animationStyleID),
                       didStart: didStart, didFinish: didFinish)
        return view
    }

    func updateNSView(_ view: PassiveNativeView, context: Context) {
        view.configure(language: language, accent: accent ?? theme.nsColor, reduceMotion: reduceMotion,
                       renderer: .resolve(animationStyleID),
                       didStart: didStart, didFinish: didFinish)
    }

    static func dismantleNSView(_ view: PassiveNativeView, coordinator: ()) { view.cancel() }

    final class PassiveNativeView: NSView {
        private enum Playback { case pending, running, finished, cancelled }
        private var playback = Playback.pending
        private var language = "en"
        private var accent = NSColor.white
        private var reduceMotion = false
        private var renderer = PaydayAnimationRenderer.bean
        private var didStart: () -> Void = {}
        private var didFinish: () -> Void = {}
        private var timer: Timer?
        private var hosting: NSHostingView<PaydayPlayback>?

        override var isOpaque: Bool { false }
        override var acceptsFirstResponder: Bool { false }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func configure(language: String, accent: NSColor, reduceMotion: Bool, renderer: PaydayAnimationRenderer = .bean,
                       didStart: @escaping () -> Void, didFinish: @escaping () -> Void) {
            if playback == .pending {
                self.language = language
                self.accent = accent
                self.reduceMotion = reduceMotion
                self.renderer = renderer
            }
            self.didStart = didStart
            self.didFinish = didFinish
            scheduleStart()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                if playback == .running { cancel() }
            } else { scheduleStart() }
        }

        private func scheduleStart() {
            guard window != nil, playback == .pending else { return }
            DispatchQueue.main.async { [weak self] in self?.startIfAttached() }
        }

        private func startIfAttached() {
            guard window != nil, playback == .pending else { return }
            guard renderer.isAvailable else {
                playback = .finished
                didFinish()
                return
            }
            playback = .running
            let content = PaydayPlayback(language: language, accent: accent,
                started: ProcessInfo.processInfo.systemUptime, reduceMotion: reduceMotion, renderer: renderer)
            let hosting = NSHostingView(rootView: content)
            hosting.frame = bounds
            hosting.autoresizingMask = [.width, .height]
            addSubview(hosting)
            self.hosting = hosting
            let timer = Timer(timeInterval: reduceMotion ? 2.5 : PaydayCelebrationState.duration, repeats: false) { [weak self] _ in
                self?.finish()
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
            didStart()
        }

        private func finish() {
            guard playback == .running else { return }
            playback = .finished
            timer?.invalidate()
            timer = nil
            hosting?.removeFromSuperview()
            hosting = nil
            didFinish()
        }

        func cancel() {
            guard playback != .cancelled, playback != .finished else { return }
            playback = .cancelled
            timer?.invalidate()
            timer = nil
            hosting?.removeFromSuperview()
            hosting = nil
        }
    }
}

private struct PaydayPlayback: View {
    let language: String
    let accent: NSColor
    let started: TimeInterval
    let reduceMotion: Bool
    let renderer: PaydayAnimationRenderer

    var body: some View {
        Group {
            if reduceMotion {
                PaydayCelebrationScene(language: language, accent: accent, elapsed: 2.5, reduceMotion: true, renderer: renderer)
            } else {
                TimelineView(.animation(minimumInterval: 1 / 60)) { _ in
                    PaydayCelebrationScene(language: language, accent: accent,
                        elapsed: ProcessInfo.processInfo.systemUptime - started, renderer: renderer)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
