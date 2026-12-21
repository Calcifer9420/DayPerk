import AppKit
import SwiftUI
import Testing
@testable import DayPerk

@MainActor @Suite(.serialized)
struct BrewRewardGoalSheetInteractionTests {
    @Test(.enabled(if: Bundle.main.bundleIdentifier == "app.dayperk.tests.reward-goals-redesign" && ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] == "1"))
    func clickingInsideEveryThemedGoalSheetKeepsItOpenAndClickingItsParentCancelsWithoutSaving() async throws {
        for kind in GoalSheetFixtureKind.allCases {
            let session = BrewRewardGoalPreviewSession(), model = GoalSheetFixtureModel()
            let before = session.controller.data
            let host = NSHostingView(rootView: GoalSheetFixture(model: model, session: session, kind: kind))
            let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: 760, height: 650),
                styleMask: .titled, backing: .buffered, defer: false)
            window.title = "目标表单交互检查（临时窗口）"
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.frame = CGRect(x: 0, y: 0, width: 760, height: 650)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            defer {
                if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) }
                window.orderOut(nil); window.contentView = nil; window.close()
            }
            await settle(host)
            model.presented = true
            await wait(window, presented: true)
            let sheet = try #require(window.attachedSheet, Comment(rawValue: kind.rawValue))
            let sheetHost = try #require(sheet.contentView)
            await settle(sheetHost)
            try await click(CGPoint(x: 35, y: 24), view: sheetHost, window: sheet)
            #expect(model.presented && window.attachedSheet === sheet, Comment(rawValue: kind.rawValue))
            #expect(session.controller.data == before, Comment(rawValue: kind.rawValue))
            try await click(CGPoint(x: 12, y: 638), view: host, window: window)
            await wait(window, presented: false)
            #expect(!model.presented && window.attachedSheet == nil, Comment(rawValue: kind.rawValue))
            #expect(session.controller.data == before, Comment(rawValue: kind.rawValue))
            #expect(session.notifications.simulatedAuthorizationRequests == 0 && session.notifications.simulatedDeliveries.isEmpty)
        }
    }

    private func settle(_ view: NSView) async {
        for _ in 0 ..< 12 {
            await Task.yield()
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
    }

    private func wait(_ window: NSWindow, presented: Bool) async {
        for _ in 0 ..< 40 {
            if (window.attachedSheet != nil) == presented { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func click(_ point: CGPoint, view: NSView, window: NSWindow) async throws {
        let local = CGPoint(x: point.x, y: view.isFlipped ? point.y : view.bounds.height - point.y)
        let location = view.convert(local, to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.postEvent(try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)), atStart: false)
            if type == .leftMouseDown { try await Task.sleep(for: .milliseconds(60)) }
        }
        try await Task.sleep(for: .milliseconds(350))
        await settle(view)
    }
}

private enum GoalSheetFixtureKind: String, CaseIterable {
    case editor, allocation, importing, deleting, cancelling, deadline, transfer
}

@MainActor private final class GoalSheetFixtureModel: ObservableObject {
    @Published var presented = false
}

private struct GoalSheetFixture: View {
    @ObservedObject var model: GoalSheetFixtureModel
    let session: BrewRewardGoalPreviewSession
    let kind: GoalSheetFixtureKind

    var body: some View {
        Color.white.frame(width: 760, height: 650)
            .sheet(isPresented: $model.presented) {
                content.modifier(BrewRewardGoalsTheme()).buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle())
                    .toggleStyle(BrewToggleStyle(checkbox: true)).fontDesign(BrewVisualStyle.ink.skin.fontDesign)
                    .environment(\.brewVisualStyleOverride, BrewVisualStyle.ink)
                    .environment(\.brewPaletteOverride, BrewVisualStyle.ink.palette())
                    .presentationBackground(.clear)
            }
    }

    @ViewBuilder private var content: some View {
        let controller = session.controller
        switch kind {
        case .editor:
            RewardGoalEditor(goal: controller.goals[0], controller: controller) { model.presented = false }
        case .allocation:
            RewardGoalAllocationEditor(controller: controller, calendar: BrewStylePreviewSession.calendar,
                businessDay: BrewRewardGoalPreviewSession.businessDay, isTodaySettled: true)
        case .importing:
            RewardGoalImportSelector(goal: controller.goals[0], controller: controller,
                selected: Set(controller.goals[1 ... 2].map(\.id)), confirm: { _ in }, close: { model.presented = false })
        case .deleting:
            RewardGoalDeleteConfirmation(goal: controller.goals[0], controller: controller) { model.presented = false }
        case .cancelling:
            RewardGoalDeleteConfirmation(goal: controller.goals[0], controller: controller, operationMode: .cancel) { model.presented = false }
        case .deadline:
            RewardGoalDeadlineDecision(goal: controller.goals[4], controller: controller, calendar: BrewStylePreviewSession.calendar,
                businessDay: BrewRewardGoalPreviewSession.businessDay) { model.presented = false }
        case .transfer:
            RewardGoalTransferOut(goal: controller.goals[4], controller: controller) { model.presented = false }
        }
    }
}
