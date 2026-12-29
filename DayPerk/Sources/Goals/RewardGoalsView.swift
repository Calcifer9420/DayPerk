import AppKit
import SwiftUI

struct RewardGoalsView: View {
    @ObservedObject var controller: RewardGoalsController
    @ObservedObject private var language = LocalizationManager.shared
    var currencyCode: String
    var calendar: Calendar = .current
    var businessDay: String?
    var masked = false
    var compact = false
    var isTodaySettled = false

    private struct Deletion: Identifiable {
        let goal: RewardGoal
        let index: Int
        let progress: RewardGoalProgress?
        let share: Double
        var id: UUID { goal.id }
    }

    @State private var editing: RewardGoal?
    @State private var deciding: RewardGoal?
    @State private var deleting: Deletion?
    @State private var departing: Deletion?
    @State private var cancelling: RewardGoal?
    @State private var transferring: RewardGoal?
    @State private var retrying: RewardGoal?
    @State private var selectedState: RewardGoalState = .active
    @State private var errorText = ""
    @State private var allocationEditor = false
    @State private var pendingAllocation = false
    @State private var dragCoordinator = RewardGoalDragCoordinator()
    @Environment(\.rewardGoalDangerColor) private var danger
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.rewardGoalDeletionEffect) private var deletionEffect
    private var reorderAnimation: Animation? { reduceMotion ? nil : .interactiveSpring(response: 0.25, dampingFraction: 0.85) }
    private var cardSpacing: CGFloat { compact ? 10 : 14 }
    private var activeGoals: [RewardGoal] { controller.goals.filter { $0.state == .active } }
    private var visibleGoals: [RewardGoal] {
        var goals = controller.goals.filter { selectedState.isFailed ? $0.state.isFailed : $0.state == selectedState }
        if let departing, !goals.contains(where: { $0.id == departing.id }) {
            goals.insert(departing.goal, at: min(departing.index, goals.count))
        }
        return goals
    }

    var body: some View {
        VStack(spacing: 0) {
            BrewSegmentedControl(title: L10n.text("goals.title"), selection: $selectedState,
                options: [.init(value: .active, title: L10n.text("goals.state.active")),
                    .init(value: .completed, title: L10n.text("goals.state.completed")),
                    .init(value: .cancelled, title: L10n.text("goals.state.cancelled")),
                    .init(value: .failed, title: L10n.text("goals.state.failed"))], showsLabel: false)
                .controlSize(compact ? .small : .regular).padding(.horizontal, 24).padding(.top, compact ? 4 : 8)
                .accessibilityIdentifier("goals.history.tabs")
            toolbar.padding(.horizontal, 24).padding(.vertical, compact ? 4 : 8)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !errorText.isEmpty {
                        Text(errorText).foregroundStyle(danger).font(.callout).padding(.bottom, cardSpacing).accessibilityIdentifier("goals.error")
                    }
                    if let error = controller.lastError { Text(error).foregroundStyle(danger).font(.callout).padding(.bottom, cardSpacing) }
                    if visibleGoals.isEmpty {
                        ContentUnavailableView(L10n.text(selectedState == .active ? "goals.empty.title" :
                            selectedState.isFailed ? "goals.history.empty.failed" :
                            selectedState == .cancelled ? "goals.history.empty.cancelled" : "goals.history.empty.completed"), systemImage: "target")
                            .frame(maxWidth: .infinity).padding(.vertical, 52).transition(.opacity)
                    }
                    ForEach(Array(visibleGoals.enumerated()), id: \.element.id) { index, goal in
                        goalCard(goal, at: index)
                            .padding(.bottom, departing?.id == goal.id ? 0 : cardSpacing)
                            .zIndex(departing?.id == goal.id ? 1 : 0)
                    }
                }.padding(.horizontal, 24).padding(.bottom, (compact ? 12 : 24) - (visibleGoals.isEmpty ? 0 : cardSpacing))
            }
        }.background(InputFocusDismissal())
            .sheet(item: $editing, onDismiss: {
                if pendingAllocation {
                    pendingAllocation = false
                    allocationEditor = true
                }
            }) { goal in
                let wasNew = !controller.goals.contains { $0.id == goal.id }
                RewardGoalEditor(goal: goal, controller: controller, calendar: calendar, businessDay: businessDay, masked: masked,
                    onSave: { saved in
                        if wasNew || saved.id != goal.id { selectedState = .active }
                        pendingAllocation = wasNew && controller.goals.contains { $0.id == saved.id && $0.state == .active }
                            && controller.goals.filter { $0.state == .active && $0.currencyCode == saved.currencyCode }.count > 1
                    }) { editing = nil }
                    .presentationBackground(.clear)
            }
            .sheet(item: $deciding) { goal in
                RewardGoalDeadlineDecision(goal: goal, controller: controller, calendar: calendar, businessDay: businessDay,
                    onSave: { selectedState = .active }) { deciding = nil }
                    .presentationBackground(.clear)
            }
            .sheet(isPresented: $allocationEditor) {
                RewardGoalAllocationEditor(controller: controller, calendar: calendar, businessDay: businessDay,
                    isTodaySettled: isTodaySettled).presentationBackground(.clear)
            }
            .sheet(item: $deleting) { item in
                RewardGoalDeleteConfirmation(goal: item.goal, controller: controller, masked: masked, onConfirm: {
                    if deletionEffect != nil { departing = item }
                }) { deleting = nil }
                .presentationBackground(.clear)
            }
            .sheet(item: $cancelling) { goal in
                RewardGoalDeleteConfirmation(goal: goal, controller: controller, operationMode: .cancel, masked: masked,
                    onConfirm: { selectedState = .cancelled }) { cancelling = nil }
                    .presentationBackground(.clear)
            }
            .sheet(item: $transferring) { goal in
                RewardGoalTransferOut(goal: goal, controller: controller, masked: masked) { transferring = nil }
                    .presentationBackground(.clear)
            }
            .alert(L10n.text(retrying?.state == .completed ? "goals.challenge_again.confirm_title" : "goals.restart.confirm_title"), isPresented: Binding(get: { retrying != nil }, set: { if !$0 { retrying = nil } })) {
                Button(L10n.text("goals.cancel"), role: .cancel) { retrying = nil }
                Button(L10n.text(retrying?.state == .completed ? "goals.challenge_again" : "goals.restart")) {
                    guard let goal = retrying else { return }
                    do {
                        _ = try controller.restart(goal.id, startDay: businessDay ?? WorkPlan.dayKey(Date(), calendar: calendar))
                        selectedState = .active
                        errorText = ""
                    } catch { errorText = L10n.message(error) }
                    retrying = nil
                }
            } message: { Text(L10n.text("goals.restart.confirm_help")) }
            .onAppear { dragCoordinator.configure(ids: activeGoals.map(\.id), spacing: cardSpacing) }
            .onChange(of: activeGoals.map(\.id)) { _, ids in
                dragCoordinator.configure(ids: ids, spacing: cardSpacing)
            }
            .onChange(of: selectedState) { _, _ in departing = nil; cancelDrag() }
            .onChange(of: deletionEffect) { _, _ in departing = nil }
            .task(id: deletionEffect) { if deletionEffect == .wash { await RewardGoalPaper.prepare() } }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in cancelDrag() }
            .onDisappear { cancelDrag() }
    }

    @ViewBuilder private func goalCard(_ goal: RewardGoal, at index: Int) -> some View {
        let active = goal.state == .active
        let removal = departing?.id == goal.id ? departing : nil
        let card = RewardGoalCard(goal: goal, progress: removal?.progress ?? controller.progress[goal.id], masked: masked, compact: compact,
            priority: active && controller.allocationMode == .priority ? index + 1 : nil,
            share: active && controller.allocationMode == .weighted ? removal?.share ?? share(of: goal) : nil,
            edit: { editing = goal }, delete: {
                deleting = Deletion(goal: goal, index: index, progress: controller.progress[goal.id], share: share(of: goal))
            },
            decide: { deciding = goal },
            dragHandle: active ? AnyView(RewardGoalReorderHandle(id: goal.id, name: goal.name,
                coordinator: dragCoordinator, move: { move(goal.id, by: $0) })) : nil,
            retry: { retrying = goal }, transfer: { transferring = goal },
            cancelGoal: active ? { cancelling = goal } : nil)
        if removal != nil, let deletionEffect {
            card.modifier(RewardGoalDeparture(effect: deletionEffect, spacing: cardSpacing) { finishDeparture(goal.id) })
        } else if active {
            RewardGoalReorderRow(id: goal.id, index: index, coordinator: dragCoordinator, content: card)
        } else { card }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Button {
                    perform { try controller.setShowsInPanel(!controller.showsInPanel) }
                } label: {
                    Label(L10n.text("goals.panel.show") + " · " + L10n.text(controller.showsInPanel ? "ui.on.8da97ddd" : "ui.off.3fd47edc"),
                        systemImage: controller.showsInPanel ? "checkmark.square.fill" : "square")
                }.controlSize(.small).fixedSize()
                    .accessibilityLabel(L10n.text("goals.panel.show"))
                    .accessibilityValue(L10n.text(controller.showsInPanel ? "ui.on.8da97ddd" : "ui.off.3fd47edc"))
                    .accessibilityAddTraits(controller.showsInPanel ? .isSelected : [])
                    .accessibilityIdentifier("goals.toolbar.panel-display")
                InfoHelp(text: L10n.text("goals.panel.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
            }
            Spacer(minLength: 12)
            Button(L10n.text("goals.allocation.title"), systemImage: "slider.horizontal.3") { allocationEditor = true }
                .disabled(!controller.goals.contains { $0.state == .active })
                .accessibilityIdentifier("goals.toolbar.allocation")
            Button(L10n.text("goals.add"), systemImage: "plus") { editing = newGoal() }
                .fontWeight(.semibold).accessibilityIdentifier("goals.add")
        }.controlSize(compact ? .small : .regular).padding(compact ? 5 : 8)
            .rewardGoalSurface(.toolbar).accessibilityIdentifier("goals.toolbar")
    }

    private func share(of goal: RewardGoal) -> Double {
        (controller.effectiveAllocationWeights[goal.id] ?? 0) / 100
    }

    private func newGoal() -> RewardGoal {
        RewardGoal(name: "", reward: "", targetAmount: 100, currencyCode: currencyCode,
            startDay: businessDay ?? WorkPlan.dayKey(Date(), calendar: calendar))
    }

    private func perform(_ action: () throws -> Void) {
        do { try action(); errorText = "" } catch { errorText = L10n.message(error) }
    }

    private func finishDeparture(_ id: UUID) {
        guard departing?.id == id else { return }
        let emptied = visibleGoals.count == 1
        withAnimation(emptied && !reduceMotion ? .easeOut(duration: 0.24) : nil) { departing = nil }
    }

    private func cancelDrag() {
        withAnimation(reorderAnimation) { dragCoordinator.cancel() }
        NSCursor.arrow.set()
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let index = activeGoals.firstIndex(where: { $0.id == id }), activeGoals.indices.contains(index + offset) else { return }
        withAnimation(reorderAnimation) { perform { try controller.moveActive(id, offset: offset) } }
    }
}

struct RewardGoalCard: View {
    var goal: RewardGoal
    var progress: RewardGoalProgress?
    var masked = false
    var compact = false
    var priority: Int?
    var share: Double?
    var edit: (() -> Void)?
    var delete: (() -> Void)?
    var moveUp: (() -> Void)?
    var moveDown: (() -> Void)?
    var decide: (() -> Void)?
    var dragHandle: AnyView?
    var retry: (() -> Void)?
    var transfer: (() -> Void)?
    var cancelGoal: (() -> Void)?
    @Environment(\.isRewardGoalPreview) private var isPreview
    private var deleteLabel: String { L10n.text(isPreview ? "ui.remove.c3812fc4" : "goals.delete") }
    @Environment(\.rewardGoalDangerColor) private var danger

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 13) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: compact ? 3 : 5) {
                    Text(goal.name).font(compact ? .subheadline.weight(.semibold) : .headline).lineLimit(compact ? 1 : 2)
                    if !goal.reward.isEmpty { Text(goal.reward).font(compact ? .caption : .callout).foregroundStyle(.secondary).lineLimit(compact ? 1 : 2) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .center, spacing: 12) {
                    if let edit {
                        BrewManagementButton(action: .edit, perform: edit)
                            .help(L10n.text("goals.edit")).accessibilityLabel(L10n.text("goals.edit"))
                            .accessibilityIdentifier("goals.edit." + goal.id.uuidString)
                    }
                    if let cancelGoal {
                        BrewManagementButton(action: .cancel, perform: cancelGoal)
                            .help(L10n.text("goals.cancel_goal.action")).accessibilityLabel(L10n.text("goals.cancel_goal.action"))
                            .accessibilityIdentifier("goals.cancel_goal." + goal.id.uuidString)
                    }
                    if let delete {
                        BrewManagementButton(action: .trash, perform: delete)
                            .help(deleteLabel).accessibilityLabel(deleteLabel)
                            .accessibilityIdentifier("goals.delete." + goal.id.uuidString)
                    }
                    if let dragHandle { dragHandle }
                    else if moveUp != nil || moveDown != nil {
                        BrewManagementButton(action: .reorder) {}
                            .help(L10n.text("workstatus.drag_reorder")).accessibilityLabel(L10n.text("workstatus.drag_reorder"))
                            .accessibilityAction(named: Text(L10n.text("goals.move.up"))) { moveUp?() }
                            .accessibilityAction(named: Text(L10n.text("goals.move.down"))) { moveDown?() }
                    }
                    RewardGoalStatusBadge(state: goal.state)
                }.controlSize(.small)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: compact ? 5 : 8) {
                    if goal.state == .active { frequency; allocation }
                    if goal.state.isFailed || goal.isCancelled { reason }
                    if goal.isCancelled { cancellationBalance }
                    period
                }
                VStack(alignment: .leading, spacing: 8) {
                    if goal.state == .active { HStack(spacing: 8) { frequency; allocation } }
                    if goal.state.isFailed || goal.isCancelled { reason }
                    if goal.isCancelled { cancellationBalance }
                    period
                }
            }
            if goal.state.isFailed || goal.isCancelled {
                HStack(spacing: 16) {
                    historyAmount(goal.isCancelled ? "goals.history.ended_amount" : "goals.history.failed_amount", amount: goal.failedAmount ?? progress?.rawAmount ?? 0)
                    Spacer()
                    historyAmount("goals.history.transferable", amount: progress?.rawAmount ?? 0)
                }
                RewardGoalProgressView(fraction: endedFraction,
                    label: L10n.format("goals.history.target_amount", masked ? "••••" : goal.targetAmount.formatted(.currency(code: goal.currencyCode).locale(LocalizationManager.shared.currentLocale))))
            } else {
                RewardGoalProgressSummary(goal: goal, progress: progress, masked: masked)
            }
            if goal.state.isClosed {
                HStack(spacing: 10) {
                    if let retry {
                        Button(L10n.text(goal.state == .completed ? "goals.challenge_again" : "goals.restart"), action: retry).accessibilityIdentifier("goals.retry." + goal.id.uuidString)
                    }
                    if goal.state.isFailed {
                        if goal.continuedByGoalID != nil {
                            Text(L10n.text("goals.history.extended")).font(.caption).foregroundStyle(.secondary)
                        } else if let decide {
                            Button(L10n.text("goals.extend"), action: decide).accessibilityIdentifier("goals.extend." + goal.id.uuidString)
                        }
                    }
                    if goal.state.isFailed || goal.isCancelled {
                        Spacer(minLength: 8)
                        if let transfer {
                            Button(L10n.text("goals.transfer.action"), systemImage: "arrow.up.to.line", action: transfer)
                                .disabled((progress?.rawAmount ?? 0) == 0).accessibilityIdentifier("goals.transfer." + goal.id.uuidString)
                        }
                    }
                }.controlSize(.small)
            }
        }.padding(compact ? 10 : 16).frame(maxWidth: .infinity, alignment: .leading).rewardGoalSurface(.card)
            .accessibilityIdentifier("goals.card." + goal.id.uuidString)
    }

    private var endedFraction: Double {
        guard !masked else { return 0 }
        let amount = goal.failedAmount ?? progress?.rawAmount ?? 0
        return goal.targetAmount > 0 ? min(1, (goal.allowsNegative ? amount : max(0, amount)) / goal.targetAmount) : 0
    }

    private func historyAmount(_ key: String, amount: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.text(key)).font(.caption).foregroundStyle(.secondary)
            Text(RewardGoalSignedAmount.text(amount, currency: goal.currencyCode, masked: masked))
                .font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(amount < 0 ? danger : .primary)
        }
    }

    private var frequency: some View {
        RewardGoalMetadata(label: L10n.text("goals.check.title"), value: goal.checkMode.title, icon: "clock", compact: compact)
    }

    private var reason: some View {
        RewardGoalMetadata(label: L10n.text("goals.history.reason"),
            value: L10n.text(goal.isCancelled ? "goals.state.cancelled" : "goals.history.reason.deadline"),
            icon: goal.isCancelled ? "xmark.circle" : "calendar", compact: compact)
    }

    private var cancellationBalance: some View {
        let value: String
        if goal.cancellationDisposition == .transfer {
            value = L10n.text("goals.cancel_balance.transfer")
        } else if let expiry = goal.cancellationExpiresAt, (progress?.rawAmount ?? 0) != 0 {
            value = L10n.format("goals.cancel_balance.retained_until", expiry.formatted(.dateTime.year().month().day()
                .locale(LocalizationManager.shared.currentLocale)))
        } else {
            value = L10n.text("goals.cancel_balance.forfeited")
        }
        return RewardGoalMetadata(label: L10n.text("goals.cancel_balance.title"), value: value,
            icon: "hourglass", compact: compact)
    }

    @ViewBuilder private var allocation: some View {
        if let priority {
            RewardGoalMetadata(label: L10n.text("goals.allocation.share"), value: L10n.format("goals.priority", String(priority)), icon: "arrow.triangle.branch", help: L10n.text("goals.allocation.priority.help"), compact: compact)
        } else if let share, share > 0 {
            RewardGoalMetadata(label: L10n.text("goals.allocation.share"), value: share.formatted(.percent.precision(.fractionLength(0))), icon: "arrow.triangle.branch", help: L10n.text("goals.allocation.weighted.help"), compact: compact)
        }
    }

    private var period: some View {
        RewardGoalMetadata(label: L10n.text("goals.period.title"),
            value: goal.deadlineDay.map { L10n.format("goals.period.range", goal.startDay, $0) } ?? L10n.format("goals.period.from", goal.startDay),
            icon: "calendar", compact: compact)
    }
}

private struct RewardGoalMetadata: View {
    var label: String
    var value: String
    var icon: String
    var help: String? = nil
    var compact = false
    @Environment(\.rewardGoalProgressAccent) private var accent
    @Environment(\.isRewardGoalDeparting) private var departing

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).foregroundStyle(accent)
            Text(label).foregroundStyle(.secondary)
            Text(value).fontWeight(.medium)
            if help != nil && departing {
                Image(systemName: "questionmark.circle").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 14, height: 14)
            } else if let help {
                InfoHelp(text: help, preferredEdge: .maxY, anchorsToControl: true).frame(width: 14, height: 14)
            }
        }.font(compact ? .caption2 : .caption).padding(.horizontal, compact ? 6 : 8).padding(.vertical, compact ? 3 : 6).rewardGoalSurface(.metadata)
            .fixedSize(horizontal: true, vertical: false).accessibilityElement(children: help == nil ? .ignore : .contain)
            .accessibilityLabel(label).accessibilityValue(value)
    }
}

struct RewardGoalEditor: View {
    @State var goal: RewardGoal
    @ObservedObject var controller: RewardGoalsController
    var calendar: Calendar = .current
    var businessDay: String?
    var masked = false
    var onSave: (RewardGoal) -> Void = { _ in }
    var close: () -> Void
    @State private var target = ""
    @State private var start = Date()
    @State private var deadline = Date()
    @State private var hasDeadline = false
    @State private var errorText = ""
    @State private var requestingPermission = false
    @State private var restarting = false
    @State private var importSelector = false
    @State private var importSourceIDs: Set<UUID> = []
    @Environment(\.rewardGoalDangerColor) private var danger
    private var isHistorical: Bool { (controller.goals.first { $0.id == goal.id }?.state ?? goal.state).isClosed }
    private var protectedTarget: Double? { masked ? controller.goals.first { $0.id == goal.id }?.targetAmount : nil }
    private var targetAmount: Double? { protectedTarget ?? LocalizedNumberInput.value(target, locale: LocalizationManager.shared.currentLocale) }
    private var canImport: Bool { !isHistorical }
    private var importedAmount: Double { importSourceIDs.reduce(0) { $0 + (controller.progress[$1]?.rawAmount ?? 0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Text(L10n.text(controller.goals.contains { $0.id == goal.id } ? "goals.edit" : "goals.add")).font(.title2.weight(.semibold))
                InfoHelp(text: L10n.text("goals.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                Spacer()
            }
            details
            statistics
            options
            if canImport { importControl }
            if !errorText.isEmpty { Text(errorText).font(.callout).foregroundStyle(danger).accessibilityIdentifier("goals.editor.error") }
            HStack {
                if isHistorical { Button(L10n.text(goal.state == .completed ? "goals.challenge_again" : "goals.restart")) { restarting = true } }
                Spacer()
                Button(L10n.text("goals.cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(L10n.text(importSourceIDs.isEmpty ? "goals.save" : "goals.import.save"), action: save).fontWeight(.semibold).keyboardShortcut(.defaultAction)
                    .disabled(requestingPermission).accessibilityIdentifier("goals.editor.save")
            }
        }.padding(24).frame(width: 630).rewardGoalSurface(.editor).background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: close)).rewardGoalControls().withoutInitialFocus()
            .environment(\.calendar, calendar).environment(\.timeZone, calendar.timeZone)
            .sheet(isPresented: $importSelector) {
                RewardGoalImportSelector(goal: importPreviewGoal, controller: controller, selected: importSourceIDs, masked: masked,
                    confirm: { importSourceIDs = $0; importSelector = false }, close: { importSelector = false })
                    .presentationBackground(.clear)
            }
            .onAppear { loadFields(goal) }
            .onChange(of: isHistorical) { _, historical in
                if historical, let saved = controller.goals.first(where: { $0.id == goal.id }) {
                    let name = goal.name, reward = goal.reward
                    goal = saved; goal.name = name; goal.reward = reward
                    loadFields(saved)
                    importSourceIDs = []
                }
            }
            .onChange(of: canImport) { _, allowed in
                if !allowed, !importSourceIDs.isEmpty {
                    importSourceIDs = []
                    importSelector = false
                    errorText = L10n.text("goals.import.target_changed")
                }
            }
            .onChange(of: start) { _, value in if deadline < value { deadline = value } }
            .alert(L10n.text(goal.state == .completed ? "goals.challenge_again.confirm_title" : "goals.restart.confirm_title"), isPresented: $restarting) {
                Button(L10n.text("goals.cancel"), role: .cancel) {}
                Button(L10n.text(goal.state == .completed ? "goals.challenge_again" : "goals.restart"), action: restart)
            } message: { Text(L10n.text("goals.restart.confirm_help")) }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    fieldLabel("goals.name")
                    TextField("", text: $goal.name).accessibilityLabel(L10n.text("goals.name"))
                        .accessibilityIdentifier("goals.editor.name")
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 8) {
                    fieldLabel("goals.target")
                    HStack(spacing: 8) {
                        if protectedTarget != nil {
                            Text("••••").frame(width: 108, alignment: .trailing)
                        } else {
                            TextField("", text: $target).multilineTextAlignment(.trailing).frame(width: 108)
                                .disabled(isHistorical)
                                .accessibilityLabel(L10n.text("goals.target")).accessibilityIdentifier("goals.editor.target")
                        }
                        Text(currencySymbol).font(.callout).foregroundStyle(.secondary)
                    }
                }.frame(width: 176, alignment: .leading)
            }
            fieldLabel("goals.reward")
            TextField("", text: $goal.reward, axis: .vertical).lineLimit(1...2).accessibilityLabel(L10n.text("goals.reward"))
                .accessibilityIdentifier("goals.editor.reward")
        }
    }

    private var statistics: some View {
        HStack(spacing: 12) {
            BrewSegmentedControl(title: L10n.text("goals.period.title"), selection: $hasDeadline,
                options: [.init(value: false, title: L10n.text("goals.period.ongoing")), .init(value: true, title: L10n.text("goals.period.fixed"))],
                showsLabel: false).controlSize(.small).frame(width: 170).disabled(isHistorical).accessibilityIdentifier("goals.editor.date-mode")
            fieldLabel(hasDeadline ? "goals.period.range_label" : "goals.period.start_label").fixedSize()
            BrewDateRangePicker(title: L10n.text(hasDeadline ? "goals.period.range_label" : "goals.period.start_label"),
                start: $start, end: rangeEnd, calendar: calendar,
                startEditable: !isHistorical && (controller.progress[goal.id]?.rawAmount == nil || controller.progress[goal.id]?.rawAmount == 0))
                .controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
                .disabled(isHistorical)
                .accessibilityIdentifier("goals.editor.dates")
        }.padding(12).rewardGoalSurface(.metadata)
    }

    private var rangeEnd: Binding<Date?> {
        Binding(get: { hasDeadline ? deadline : nil }, set: { value in
            if let value { deadline = max(start, value); hasDeadline = true }
            else { hasDeadline = false }
        })
    }

    private var options: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Toggle(L10n.text("goals.negative"), isOn: $goal.allowsNegative).toggleStyle(RewardGoalCheckboxStyle())
                    .disabled(isHistorical)
                    .accessibilityIdentifier("goals.editor.negative")
                InfoHelp(text: L10n.text("goals.negative.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
            }.fixedSize()
            HStack(spacing: 4) {
                Toggle(L10n.text("goals.notifications"), isOn: Binding(get: { goal.systemNotification }, set: notificationChanged))
                    .toggleStyle(RewardGoalCheckboxStyle()).disabled(isHistorical || requestingPermission).accessibilityIdentifier("goals.editor.notifications")
                InfoHelp(text: L10n.text("goals.notifications.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
            }.fixedSize()
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                fieldLabel("goals.check.title").fixedSize()
                InfoHelp(text: L10n.text("goals.check.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                BrewMenuPicker(L10n.text("goals.check.title"), selection: $goal.checkMode) {
                    ForEach(RewardGoalCheckMode.allCases) { mode in Text(mode.title).tag(mode) }
                }.labelsHidden().fixedSize().disabled(isHistorical).accessibilityIdentifier("goals.editor.frequency")
            }
        }.font(.caption).controlSize(.small).accessibilityIdentifier("goals.editor.options")
    }

    private var importControl: some View {
        HStack(spacing: 8) {
            Button(L10n.text("goals.import.title"), systemImage: "arrow.down.to.line") { importSelector = true }
                .accessibilityIdentifier("goals.editor.import")
            InfoHelp(text: L10n.text("goals.import.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
            Spacer(minLength: 8)
            if !importSourceIDs.isEmpty {
                Text(L10n.format("goals.import.selected", String(importSourceIDs.count)))
                    .font(.caption).foregroundStyle(.secondary)
                Text(RewardGoalSignedAmount.text(importedAmount, currency: goal.currencyCode, masked: masked))
                    .font(.callout.weight(.semibold)).monospacedDigit()
            }
        }.controlSize(.small).padding(12).rewardGoalSurface(.metadata)
    }

    private var importPreviewGoal: RewardGoal {
        var value = goal
        if let amount = targetAmount, amount > 0 {
            value.targetAmount = amount
        }
        return value
    }

    private func fieldLabel(_ key: String) -> some View {
        Text(L10n.text(key)).font(.caption.weight(.medium)).foregroundStyle(.secondary)
    }
    private var currencySymbol: String { SupportedCurrency(rawValue: goal.currencyCode)?.symbol ?? goal.currencyCode }
    private func loadFields(_ value: RewardGoal) {
        target = value.targetAmount.formatted(.number.locale(LocalizationManager.shared.currentLocale).grouping(.never).precision(.fractionLength(0...2)))
        start = date(value.startDay) ?? Date()
        deadline = date(value.deadlineDay ?? "") ?? max(start, Date())
        hasDeadline = value.deadlineDay != nil
        if !RewardGoalCheckMode.allCases.contains(goal.checkMode) { goal.checkMode = .daily }
    }
    private func date(_ day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
    private func notificationChanged(_ value: Bool) {
        if !value { goal.systemNotification = false; return }
        requestingPermission = true
        controller.requestNotificationAuthorization { allowed in
            requestingPermission = false
            goal.systemNotification = allowed
            errorText = allowed ? "" : L10n.text("goals.error.notification_denied")
        }
    }
    private func save() {
        if isHistorical, var saved = controller.goals.first(where: { $0.id == goal.id }) {
            saved.name = goal.name.trimmingCharacters(in: .whitespacesAndNewlines)
            saved.reward = goal.reward.trimmingCharacters(in: .whitespacesAndNewlines)
            do { try controller.save(saved); onSave(saved); close() } catch { errorText = L10n.message(error) }
            return
        }
        guard let amount = targetAmount else {
            errorText = L10n.text("goals.error.invalid"); return
        }
        goal.name = goal.name.trimmingCharacters(in: .whitespacesAndNewlines)
        goal.reward = goal.reward.trimmingCharacters(in: .whitespacesAndNewlines)
        goal.targetAmount = amount
        goal.startDay = WorkPlan.dayKey(start, calendar: calendar)
        goal.deadlineDay = hasDeadline ? WorkPlan.dayKey(deadline, calendar: calendar) : nil
        do { try controller.save(goal, importingFrom: Array(importSourceIDs)); onSave(goal); close() }
        catch { errorText = L10n.message(error) }
    }

    private func restart() {
        do {
            let next = try controller.restart(goal.id, startDay: businessDay ?? WorkPlan.dayKey(Date(), calendar: calendar))
            onSave(next)
            close()
        } catch { errorText = L10n.message(error) }
    }
}

struct RewardGoalImportSelector: View {
    let goal: RewardGoal
    @ObservedObject var controller: RewardGoalsController
    @State var selected: Set<UUID>
    var masked = false
    var confirm: (Set<UUID>) -> Void
    var close: () -> Void
    @Environment(\.rewardGoalDangerColor) private var danger
    @Environment(\.rewardGoalProgressAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var sources: [RewardGoal] { controller.importSources(for: goal) }
    private var total: Double { selected.reduce(0) { $0 + (controller.progress[$1]?.rawAmount ?? 0) } }
    private var balanceAfterSaving: Double { (controller.progress[goal.id]?.rawAmount ?? 0) + total }
    private var validSelection: Bool { selected.isSubset(of: Set(sources.map(\.id))) && controller.canImport(Array(selected), into: goal) }
    private var projectedProgress: RewardGoalProgress {
        RewardGoalProgress(rawAmount: balanceAfterSaving, amount: goal.allowsNegative ? balanceAfterSaving : max(0, balanceAfterSaving),
            targetAmount: goal.targetAmount, currencyCode: goal.currencyCode, isComplete: balanceAfterSaving >= goal.targetAmount)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text(L10n.text("goals.import.title")).font(.title2.weight(.semibold))
                InfoHelp(text: L10n.text("goals.import.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                Spacer()
            }
            Text(goal.name).font(.headline).lineLimit(2)
            if sources.isEmpty {
                ContentUnavailableView(L10n.text("goals.import.empty"), systemImage: "tray")
                    .frame(height: 130)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                            HStack(spacing: 12) {
                                Toggle(source.name, isOn: Binding(get: { selected.contains(source.id) }, set: { value in
                                    if value {
                                        let proposed = selected.union([source.id])
                                        if (controller.progress[source.id]?.rawAmount ?? 0) < 0 || controller.canImport(Array(proposed), into: goal) { selected = proposed }
                                    } else { selected.remove(source.id) }
                                })).toggleStyle(RewardGoalCheckboxStyle())
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .disabled(!selected.contains(source.id) && (controller.progress[source.id]?.rawAmount ?? 0) >= 0
                                        && !controller.canImport(Array(selected.union([source.id])), into: goal))
                                    .help(L10n.text("goals.import.capacity_help"))
                                    .accessibilityIdentifier("goals.import.source." + source.id.uuidString)
                                let amount = controller.progress[source.id]?.rawAmount ?? 0
                                Text(RewardGoalSignedAmount.text(amount, currency: goal.currencyCode, masked: masked))
                                    .monospacedDigit().foregroundStyle(amount < 0 ? danger : accent)
                            }.padding(.vertical, 12)
                            if index + 1 < sources.count { Divider() }
                        }
                    }
                }.frame(minHeight: 52, maxHeight: min(260, CGFloat(sources.count) * 52))
                    .padding(.horizontal, 14).rewardGoalSurface(.card)
            }
            VStack(spacing: 12) {
                summary("goals.import.total", amount: total)
                if validSelection {
                    summary("goals.import.after", amount: balanceAfterSaving)
                    RewardGoalProgressSummary(goal: goal, progress: projectedProgress, masked: masked)
                        .accessibilityIdentifier("goals.import.progress")
                }
            }.padding(14).rewardGoalSurface(.metadata)
            if !validSelection {
                Text(L10n.text("goals.error.capacity")).font(.callout).foregroundStyle(danger)
                    .accessibilityIdentifier("goals.import.capacity-error")
            }
            HStack {
                Spacer()
                Button(L10n.text("goals.cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(L10n.text("goals.import.confirm")) { confirm(selected) }
                    .fontWeight(.semibold).keyboardShortcut(.defaultAction).disabled(!validSelection)
                    .accessibilityIdentifier("goals.import.confirm")
            }
        }.padding(24).frame(width: 560).rewardGoalSurface(.editor).background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: close)).rewardGoalControls()
            .onAppear { selected.formIntersection(sources.map(\.id)) }
            .onChange(of: sources.map(\.id)) { _, ids in selected.formIntersection(ids) }
    }

    private func summary(_ key: String, amount: Double) -> some View {
        HStack {
            Text(L10n.text(key)).foregroundStyle(.secondary)
            Spacer()
            Text(RewardGoalSignedAmount.text(amount, currency: goal.currencyCode, masked: masked))
                .fontWeight(.semibold).monospacedDigit().foregroundStyle(amount < 0 ? danger : accent)
                .contentTransition(.numericText(value: masked ? 0 : amount))
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: masked ? 0 : amount)
        }.accessibilityIdentifier(key)
    }
}

private enum RewardGoalSignedAmount {
    static func text(_ amount: Double, currency: String, masked: Bool) -> String {
        guard !masked else { return "••••" }
        let value = abs(amount).formatted(.currency(code: currency).locale(LocalizationManager.shared.currentLocale).precision(.fractionLength(2)))
        return (amount < 0 ? "−" : amount > 0 ? "+" : "") + value
    }
}

struct RewardGoalAllocationEditor: View {
    @ObservedObject var controller: RewardGoalsController
    var calendar: Calendar = .current
    var businessDay: String?
    var isTodaySettled = false
    @Environment(\.dismiss) private var dismiss
    @State private var mode: RewardGoalAllocationMode = .weighted
    @State private var values: [UUID: String] = [:]
    @State private var errorText = ""
    @State private var reallocateToday: Bool?
    @Environment(\.rewardGoalDangerColor) private var danger
    private var active: [RewardGoal] { controller.goals.filter { $0.state == .active } }
    private var currencies: [String] { Array(Set(active.map(\.currencyCode))).sorted() }
    private var effectiveDay: String { businessDay ?? WorkPlan.dayKey(Date(), calendar: calendar) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text(L10n.text("goals.allocation.title")).font(.title2.weight(.semibold))
                InfoHelp(text: L10n.text(mode == .weighted ? "goals.allocation.weighted.help" : "goals.allocation.priority.help"),
                    preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                Spacer()
                Text(L10n.format("goals.allocation.active_count", String(active.count))).font(.caption).foregroundStyle(.secondary)
            }
            BrewSegmentedControl(title: L10n.text("goals.allocation.title"), selection: $mode,
                options: RewardGoalAllocationMode.allCases.map { .init(value: $0, title: $0.title) }, showsLabel: false)
            if active.isEmpty {
                ContentUnavailableView(L10n.text("goals.allocation.unavailable"), systemImage: "target").frame(height: 120)
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text(L10n.text("goals.name"))
                        Spacer()
                        Text(L10n.text(mode == .weighted ? "goals.allocation.share" : "goals.allocation.priority.rank"))
                    }.font(.caption).foregroundStyle(.secondary).padding(.bottom, 8)
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(active.enumerated()), id: \.element.id) { index, goal in
                                HStack(spacing: 10) {
                                    Text(goal.name).fontWeight(.medium).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(goal.currencyCode).font(.caption).foregroundStyle(.secondary)
                                    if mode == .weighted {
                                        TextField("", text: Binding(get: { values[goal.id] ?? "" }, set: { values[goal.id] = $0 }))
                                            .frame(width: 68).multilineTextAlignment(.trailing).accessibilityLabel(goal.name)
                                        Text("%").foregroundStyle(.secondary)
                                    } else { Text(String(index + 1)).monospacedDigit().frame(width: 38, alignment: .trailing) }
                                }.padding(.vertical, 10)
                                if index + 1 < active.count { Divider() }
                            }
                        }
                    }.frame(minHeight: 48, maxHeight: min(280, CGFloat(active.count) * 52))
                }.padding(14).rewardGoalSurface(.card)
                if mode == .weighted {
                    VStack(spacing: 8) {
                        ForEach(currencies, id: \.self) { currency in
                            HStack(spacing: 8) {
                                Text(currency).fontWeight(.medium)
                                Text(L10n.text("goals.allocation.total")).foregroundStyle(.secondary)
                                Spacer()
                                Text(total(for: currency).map { $0.formatted(.number.precision(.fractionLength(0...2))) + "%" } ?? "—")
                                    .monospacedDigit().fontWeight(.semibold)
                            }.font(.callout)
                        }
                    }.padding(12).rewardGoalSurface(.metadata)
                }
            }
            timing
            if !errorText.isEmpty { Text(errorText).foregroundStyle(danger).font(.callout) }
            HStack {
                Spacer()
                Button(L10n.text("goals.cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("goals.save"), action: save).fontWeight(.semibold).keyboardShortcut(.defaultAction)
                    .disabled(active.isEmpty || isTodaySettled && reallocateToday == nil)
                    .accessibilityIdentifier("goals.allocation.save")
            }
        }.padding(24).frame(width: 560).rewardGoalSurface(.editor).background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: { dismiss() })).rewardGoalControls().withoutInitialFocus()
            .onAppear {
                mode = controller.allocationMode
                for group in Dictionary(grouping: active, by: \.currencyCode).values {
                    let percentages = RewardGoalAllocationPercentages.weights(for: group)
                    for goal in group {
                        values[goal.id] = percentages[goal.id].map {
                            $0.formatted(.number.locale(LocalizationManager.shared.currentLocale).grouping(.never).precision(.fractionLength(0)))
                        } ?? ""
                    }
                }
            }
            .onChange(of: effectiveDay) { _, _ in reallocateToday = nil }
            .onChange(of: isTodaySettled) { _, _ in reallocateToday = nil }
    }

    private var timing: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(L10n.text("goals.allocation.effective.title")).font(.callout.weight(.medium))
                InfoHelp(text: timingHelp, preferredEdge: .maxY, anchorsToControl: true)
                    .frame(width: 18, height: 18)
                Spacer()
                Text(L10n.format(isTodaySettled ? "goals.allocation.effective.settled" : "goals.allocation.effective.today", effectiveDay))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if isTodaySettled {
                BrewSegmentedControl(title: L10n.text("goals.allocation.effective.title"), selection: $reallocateToday,
                    options: [.init(value: true, title: L10n.text("goals.allocation.effective.reallocate")),
                        .init(value: false, title: L10n.text("goals.allocation.effective.tomorrow"))], showsLabel: false)
                    .controlSize(.small).accessibilityIdentifier("goals.allocation.effective")
            }
        }.padding(12).rewardGoalSurface(.metadata)
    }

    private var timingHelp: String {
        let text = L10n.text("goals.allocation.effective.help")
        return isTodaySettled && controller.hasFrozenAllocationBaseline(on: effectiveDay)
            ? text + "\n\n" + L10n.text("goals.allocation.effective.frozen") : text
    }

    private func total(for currency: String) -> Double? {
        let amounts = active.filter { $0.currencyCode == currency }.map { LocalizedNumberInput.value(values[$0.id] ?? "", locale: LocalizationManager.shared.currentLocale) }
        guard amounts.allSatisfy({ $0 != nil }) else { return nil }
        return amounts.compactMap { $0 }.reduce(0, +)
    }

    private func save() {
        guard !isTodaySettled || reallocateToday != nil else {
            errorText = L10n.text("goals.allocation.effective.required"); return
        }
        var weights: [UUID: Double] = [:]
        for group in Dictionary(grouping: active, by: \.currencyCode).values {
            if mode == .weighted {
                guard let parsed = RewardGoalAllocationInput.weights(values, activeIDs: group.map(\.id), locale: LocalizationManager.shared.currentLocale) else {
                    errorText = L10n.text("goals.error.percent"); return
                }
                weights.merge(parsed) { _, new in new }
            } else {
                weights.merge(RewardGoalAllocationPercentages.weights(for: group)) { _, new in new }
            }
        }
        let timing: RewardGoalAllocationTiming = isTodaySettled && reallocateToday == false ? .tomorrow : .today
        do { try controller.setAllocation(mode, weights: weights, businessDay: effectiveDay, timing: timing); dismiss() }
        catch { errorText = L10n.message(error) }
    }
}

struct RewardGoalTransferOut: View {
    let goal: RewardGoal
    @ObservedObject var controller: RewardGoalsController
    var masked = false
    var close: () -> Void
    @State private var targetID: UUID?
    @State private var errorText = ""
    @Environment(\.rewardGoalDangerColor) private var danger
    @Environment(\.rewardGoalProgressAccent) private var accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var targets: [RewardGoal] { controller.transferTargets(for: goal.id) }
    private var target: RewardGoal? { targets.first { $0.id == targetID } }
    private var amount: Double { controller.progress[goal.id]?.rawAmount ?? 0 }
    private var projectedAmount: Double { (target.flatMap { controller.progress[$0.id]?.rawAmount } ?? 0) + amount }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text(L10n.text("goals.transfer.title")).font(.title2.weight(.semibold))
                InfoHelp(text: L10n.text("goals.transfer.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                Spacer()
            }
            Text(goal.name).font(.headline).lineLimit(2)
            HStack {
                Text(L10n.text("goals.history.transferable")).foregroundStyle(.secondary)
                Spacer()
                Text(RewardGoalSignedAmount.text(amount, currency: goal.currencyCode, masked: masked))
                    .font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(amount < 0 ? danger : accent)
            }.padding(14).rewardGoalSurface(.metadata)
            if targets.isEmpty {
                ContentUnavailableView(L10n.text("goals.transfer.empty"), systemImage: "tray")
                    .frame(height: 120)
            } else {
                BrewMenuPicker(L10n.text("goals.delete.target"), selection: $targetID) {
                    Text(L10n.text("goals.delete.choose_target")).tag(UUID?.none)
                    ForEach(targets) { target in Text(target.name).lineLimit(1).tag(Optional(target.id)) }
                }.accessibilityIdentifier("goals.transfer.target")
            }
            if let target {
                VStack(spacing: 12) {
                    HStack {
                        Text(L10n.text("goals.transfer.after")).foregroundStyle(.secondary)
                        Spacer()
                        Text(RewardGoalSignedAmount.text(projectedAmount, currency: goal.currencyCode, masked: masked))
                            .fontWeight(.semibold).monospacedDigit().foregroundStyle(projectedAmount < 0 ? danger : accent)
                            .contentTransition(.numericText(value: masked ? 0 : projectedAmount))
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: masked ? 0 : projectedAmount)
                    }
                    RewardGoalProgressSummary(goal: target, progress: projectedProgress(for: target), masked: masked)
                }.padding(14).rewardGoalSurface(.metadata)
            }
            if !errorText.isEmpty { Text(errorText).font(.callout).foregroundStyle(danger).accessibilityIdentifier("goals.transfer.error") }
            HStack {
                Spacer()
                Button(L10n.text("goals.cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(L10n.text("goals.transfer.confirm"), action: transfer)
                    .fontWeight(.semibold).keyboardShortcut(.defaultAction).disabled(target == nil || amount == 0)
                    .accessibilityIdentifier("goals.transfer.confirm")
            }
        }.padding(24).frame(width: 560).rewardGoalSurface(.editor).background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: close)).rewardGoalControls()
            .onChange(of: targets.map(\.id)) { _, ids in if let targetID, !ids.contains(targetID) { self.targetID = nil } }
    }

    private func projectedProgress(for target: RewardGoal) -> RewardGoalProgress {
        RewardGoalProgress(rawAmount: projectedAmount, amount: target.allowsNegative ? projectedAmount : max(0, projectedAmount),
            targetAmount: target.targetAmount, currencyCode: target.currencyCode, isComplete: projectedAmount >= target.targetAmount)
    }

    private func transfer() {
        guard let target, amount != 0 else { errorText = L10n.text("goals.delete.target_required"); return }
        do { try controller.save(target, importingFrom: [goal.id]); close() }
        catch { errorText = L10n.message(error) }
    }
}

enum RewardGoalConfirmationMode {
    case delete, cancel
}

struct RewardGoalDeleteConfirmation: View {
    let goal: RewardGoal
    @ObservedObject var controller: RewardGoalsController
    var operationMode: RewardGoalConfirmationMode = .delete
    var masked = false
    var onConfirm: () -> Void = {}
    var close: () -> Void
    @State private var transferring = false
    @State private var cancellationDisposition: RewardGoalCancellationDisposition?
    @State private var targetID: UUID?
    @State private var errorText = ""
    @Environment(\.rewardGoalDangerColor) private var danger
    @Environment(\.rewardGoalProgressAccent) private var accent
    private var targets: [RewardGoal] { isCancelling ? controller.cancellationTransferTargets(for: goal.id) : controller.transferTargets(for: goal.id) }
    private var sourceAmount: Double { controller.progress[goal.id]?.rawAmount ?? 0 }
    private var validTarget: Bool { targetID.map { id in targets.contains { $0.id == id } } ?? false }
    private var isCancelling: Bool { operationMode == .cancel }
    @Environment(\.isRewardGoalPreview) private var isPreview
    private var messagePrefix: String { isPreview && !isCancelling ? "goals.preview.delete" : keyPrefix }
    private var confirmLabel: String {
        if isCancelling { return L10n.text("goals.cancel_goal.confirm") }
        return L10n.text(isPreview ? "ui.remove.c3812fc4" : "goals.delete")
    }
    private var keyPrefix: String { isCancelling ? "goals.cancel_goal" : "goals.delete" }
    private var isActive: Bool { controller.goals.first { $0.id == goal.id }?.state == .active }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text(L10n.text(messagePrefix + ".title")).font(.title2.weight(.semibold))
                InfoHelp(text: L10n.text(messagePrefix + ".help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                Spacer()
            }
            Text(goal.name).font(.headline).lineLimit(2)
            HStack {
                Text(L10n.text("goals.delete.balance")).foregroundStyle(.secondary)
                Spacer()
                Text(masked ? "••••" : signedAmount).font(.title3.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(sourceAmount < 0 ? danger : accent)
                    .accessibilityIdentifier(keyPrefix + ".balance")
            }.padding(14).rewardGoalSurface(.metadata)
            if isCancelling {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Text(L10n.text("goals.cancel_balance.title")).font(.callout.weight(.medium))
                        InfoHelp(text: L10n.text("goals.cancel_balance.help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach([RewardGoalCancellationDisposition.forfeit, .transfer, .sevenDays, .oneMonth], id: \.rawValue) { option in
                            Button { cancellationDisposition = option } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: cancellationDisposition == option ? "largecircle.fill.circle" : "circle")
                                    Text(L10n.text("goals.cancel_balance." + option.rawValue)).lineLimit(2)
                                    Spacer(minLength: 0)
                                }.frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                            }.accessibilityAddTraits(cancellationDisposition == option ? .isSelected : [])
                                .accessibilityIdentifier("goals.cancel_balance." + option.rawValue)
                                .disabled(option == .transfer && targets.isEmpty)
                        }
                    }
                    if targets.isEmpty {
                        Text(L10n.text("goals.cancel_balance.transfer_empty")).font(.caption).foregroundStyle(.secondary)
                    }
                    if cancellationDisposition == .transfer { targetPicker }
                }
            } else if !targets.isEmpty || transferring {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 6) {
                        Toggle(L10n.text("goals.delete.transfer"), isOn: $transferring).toggleStyle(RewardGoalCheckboxStyle())
                            .accessibilityIdentifier(keyPrefix + ".transfer")
                        InfoHelp(text: L10n.text("goals.delete.transfer_help"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                    }
                    if transferring {
                        if targets.isEmpty {
                            Text(L10n.text("goals.delete.target_required")).font(.callout).foregroundStyle(danger)
                        } else {
                            targetPicker
                        }
                    }
                }
            }
            if !errorText.isEmpty { Text(errorText).font(.callout).foregroundStyle(danger).accessibilityIdentifier(keyPrefix + ".error") }
            HStack {
                Spacer()
                Button(L10n.text("goals.cancel"), action: close).keyboardShortcut(.cancelAction)
                Button(confirmLabel, role: isCancelling ? nil : .destructive, action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isCancelling ? !isActive || cancellationDisposition == nil || cancellationDisposition == .transfer && !validTarget : transferring && !validTarget)
                    .accessibilityIdentifier(keyPrefix + ".confirm")
            }
        }.padding(24).frame(width: 560).rewardGoalSurface(.editor).background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: close)).rewardGoalControls()
            .onChange(of: targets.map(\.id)) { _, ids in
                if let targetID, !ids.contains(targetID) { self.targetID = nil }
            }
    }

    private var targetPicker: some View {
        BrewMenuPicker(L10n.text("goals.delete.target"), selection: $targetID) {
            Text(L10n.text("goals.delete.choose_target")).tag(UUID?.none)
            ForEach(targets) { target in Text(target.name).lineLimit(1).tag(Optional(target.id)) }
        }.accessibilityIdentifier(keyPrefix + ".target")
    }

    private var signedAmount: String {
        let value = abs(sourceAmount).formatted(.currency(code: goal.currencyCode)
            .locale(LocalizationManager.shared.currentLocale).precision(.fractionLength(2)))
        return (sourceAmount < 0 ? "−" : sourceAmount > 0 ? "+" : "") + value
    }

    private func confirm() {
        guard !isCancelling || cancellationDisposition != nil else { errorText = L10n.text("goals.cancel_balance.required"); return }
        let needsTarget = isCancelling ? cancellationDisposition == .transfer : transferring
        guard !needsTarget || validTarget else { errorText = L10n.text("goals.delete.target_required"); return }
        do {
            if isCancelling, let disposition = cancellationDisposition {
                try controller.cancel(goal.id, disposition: disposition, transferringTo: needsTarget ? targetID : nil)
            } else {
                try controller.remove(goal.id, transferringTo: transferring ? targetID : nil)
            }
            onConfirm()
            close()
        }
        catch { errorText = L10n.message(error) }
    }
}

enum RewardGoalAllocationInput {
    static func weights(_ values: [UUID: String], activeIDs: [UUID], locale: Locale) -> [UUID: Double]? {
        var weights: [UUID: Double] = [:]
        for id in activeIDs {
            let text = (values[id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.unicodeScalars.allSatisfy({ CharacterSet.decimalDigits.contains($0) }),
                  let value = LocalizedNumberInput.value(text, locale: locale), value > 0, value <= 100,
                  value.rounded(.towardZero) == value else { return nil }
            weights[id] = value
        }
        guard activeIDs.isEmpty || abs(weights.values.reduce(0, +) - 100) <= 0.000001 else { return nil }
        return weights
    }
}

struct RewardGoalDeadlineDecision: View {
    let goal: RewardGoal
    @ObservedObject var controller: RewardGoalsController
    var calendar: Calendar = .current
    var businessDay: String?
    var onSave: () -> Void = {}
    var close: () -> Void
    @State private var date = Date().addingTimeInterval(7 * 86400)
    @State private var errorText = ""
    @Environment(\.rewardGoalDangerColor) private var danger

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(L10n.text("goals.extend")).font(.title2.weight(.semibold))
                    InfoHelp(text: L10n.text("goals.deadline.explanation"), preferredEdge: .maxY, anchorsToControl: true).frame(width: 18, height: 18)
                    Spacer()
                }
                Text(goal.name).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(spacing: 12) {
                Text(L10n.text("goals.deadline.new")).font(.callout.weight(.medium))
                Spacer()
                BrewDatePicker(title: L10n.text("goals.deadline.new"), selection: $date, calendar: calendar,
                    bounds: Date()...Date.distantFuture, showsLabel: false).controlSize(.small)
                    .accessibilityLabel(L10n.text("goals.deadline.new"))
            }.padding(14).rewardGoalSurface(.metadata)
            if !errorText.isEmpty { Text(errorText).foregroundStyle(danger).font(.callout) }
            HStack {
                Button(L10n.text("goals.cancel"), action: close).keyboardShortcut(.cancelAction)
                Spacer()
                Button(L10n.text("goals.extend")) { perform { _ = try controller.extend(goal.id, deadlineDay: WorkPlan.dayKey(date, calendar: calendar)) } }
                    .fontWeight(.semibold).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 560).rewardGoalSurface(.editor).background(InputFocusDismissal())
            .background(GoalSheetOutsideDismissal(onCancel: close)).rewardGoalControls().withoutInitialFocus()
            .environment(\.calendar, calendar).environment(\.timeZone, calendar.timeZone)
    }
    private func perform(_ action: () throws -> Void) {
        do { try action(); onSave(); close() } catch { errorText = L10n.message(error) }
    }
}

struct RewardGoalsDashboardSummary: View {
    @ObservedObject var controller: RewardGoalsController
    var masked: Bool
    var open: () -> Void
    private var focus: RewardGoal? { controller.goals.first { $0.state == .active } }

    var body: some View {
        if controller.showsInPanel, let goal = focus {
            Button(action: open) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(goal.name).font(.callout.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    RewardGoalProgressSummary(goal: goal, progress: controller.progress[goal.id], masked: masked)
                }.padding(12).rewardGoalSurface(.card).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(L10n.text("goals.title") + ": " + goal.name)
        }
    }
}
