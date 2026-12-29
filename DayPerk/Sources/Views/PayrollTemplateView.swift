import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct PayrollLocationTree: View {
    let index: PayrollLocationIndex
    let accent: Color
    @Binding var selection: String?
    @Binding var query: String
    let activate: (PayrollLocation) -> Void
    @State private var expanded: Set<String>

    init(index: PayrollLocationIndex, accent: Color, selection: Binding<String?>, query: Binding<String>, activate: @escaping (PayrollLocation) -> Void) {
        self.activate = activate
        self.index = index
        self.accent = accent
        _selection = selection
        _query = query
        let id = selection.wrappedValue
        _expanded = State(initialValue: Set(id.map { (index.ancestors[$0] ?? []) + [$0] } ?? []))
    }

    var body: some View {
        let rows = index.rows(expanded: expanded)
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(rows) { node in
                        let id = node.id
                        let selected = selection == id
                        HStack(spacing: 0) {
                            if index.children[id] != nil {
                                Button { expanded.formSymmetricDifference([id]) } label: {
                                    Image(systemName: expanded.contains(id) ? "chevron.down" : "chevron.right")
                                        .font(.caption.bold()).frame(width: 24, height: 28).contentShape(Rectangle())
                                }.accessibilityLabel(node.displayName)
                                .accessibilityValue(L10n.text(expanded.contains(id) ? "templates.expanded" : "templates.collapsed"))
                            } else { Color.clear.frame(width: 24, height: 28) }
                            Button {
                                query = ""
                                selection = id
                                activate(node)
                            } label: {
                                Text(verbatim: node.displayName).lineLimit(1).truncationMode(.tail)
                                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(Rectangle())
                            }.accessibilityAddTraits(selected ? .isSelected : [])
                        }
                        .buttonStyle(.plain).padding(.trailing, 4)
                        .overlay { if selected { RoundedRectangle(cornerRadius: 5).strokeBorder(accent, lineWidth: 1.5).allowsHitTesting(false) } }
                        .padding(.leading, CGFloat(min(index.ancestors[id]?.count ?? 0, 5)) * 12)
                        .help(index.paths[id] ?? node.displayName)
                    }
                }.padding(.horizontal, 10)
            }
            .onChange(of: selection, initial: true) { _, id in
                guard let id else { return }
                expanded.formUnion(index.ancestors[id] ?? [])
                DispatchQueue.main.async { reader.scrollTo(id) }
            }
            .onMoveCommand { direction in
                guard let selection, let position = rows.firstIndex(where: { $0.id == selection }) else { return }
                switch direction {
                case .up, .down:
                    let next = position + (direction == .up ? -1 : 1)
                    guard rows.indices.contains(next) else { return }
                    query = ""
                    self.selection = rows[next].id
                case .left:
                    if expanded.remove(selection) == nil, let parent = rows[position].parentID { self.selection = parent }
                case .right: expanded.insert(selection)
                default: break
                }
            }
        }
    }
}

struct PayrollTemplateView: View {
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance: AppearanceSettings
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var store: PayrollTemplateStore
    @ObservedObject private var access: SalaryAccessController
    @ObservedObject private var privacy: PrivacySettings
    @Environment(\.dismiss) private var dismiss
    @State private var location: String?
    @State private var templateID: String?
    @State private var editing: PayrollTemplate?
    @State private var query = ""
    @State private var message = ""
    @State private var isError = false
    @State private var creatingLocation = false
    @State private var locationName = ""
    @State private var locationKind = "city"
    @State private var importing: PayrollTemplatePackage?
    @State private var confirmImport = false
    @State private var confirmApply = false
    @State private var showingPolicyDetails = false
    @State private var tab = 0
    @State private var ledgerDraft: [PayrollLedgerEntry]

    private let onApply: () -> Void

    init(model: DayPerkModel, onApply: @escaping () -> Void = {}) {
        self.onApply = onApply
        self.model = model; store = model.payrollTemplates; access = model.access; privacy = model.privacy; appearance = model.appearance
        _ledgerDraft = State(initialValue: model.payrollTemplates.library.ledger)
        let current = model.activePayrollTemplate?.locationID ?? "country." + model.regional.region.rawValue
        _location = State(initialValue: model.payrollTemplates.locationIndex.paths[current] == nil ? nil : current)
        _templateID = State(initialValue: model.activePayrollTemplate?.id)
    }
    private var selected: PayrollTemplate? { store.library.selectableTemplates.first { $0.id == templateID } }
    private func visibleTemplates(in index: PayrollLocationIndex) -> [PayrollTemplate] {
        store.library.selectableTemplates.filter { template in
            query.isEmpty ? index.includes(template.locationID, under: location)
                : (template.displayName + " " + (index.paths[template.locationID] ?? "")).localizedCaseInsensitiveContains(query)
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.text("templates.title")).font(.title2.weight(.semibold))
                Spacer()
            }.padding([.horizontal, .top], 24).padding(.bottom, 16)
            BrewSegmentedControl(title: L10n.text("templates.title"), selection: $tab,
                options: [.init(value: 0, title: L10n.text("templates.library")), .init(value: 1, title: L10n.text("rules.ledger"))],
                showsLabel: false).padding(.horizontal, 24).padding(.bottom, 16)
            if tab == 0 {
                browser.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                HStack {
                    Spacer()
                    Button(L10n.text("privacy.policy.done")) { dismiss() }.keyboardShortcut(.cancelAction)
                }.padding(24)
            } else { PayrollLedgerView(model: model, store: store, entries: $ledgerDraft) }
        }
        .frame(minWidth: 780, idealWidth: 1000, maxWidth: .infinity, minHeight: 620, idealHeight: 760, maxHeight: .infinity, alignment: .top)
        .modifier(PayrollSheetChrome(appearance: appearance))
        .actionFeedback($message, isError: isError)
        .onChange(of: store.error, initial: true) { _, error in
            if let error { isError = true; message = error }
        }
        .onChange(of: access.isDataLocked) { _, locked in if locked { dismiss() } }
        .onChange(of: access.settingsUnlocked) { _, unlocked in if !unlocked { dismiss() } }
        .onChange(of: privacy.isPrivacyModeEnabled) { _, hidden in if hidden { dismiss() } }
        .onChange(of: location) { _, _ in
            if let selected, !store.locationIndex.includes(selected.locationID, under: location) { self.templateID = nil }
        }
        .onChange(of: templateID) { _, _ in showingPolicyDetails = false }
        .sheet(item: $editing) { template in
            PayrollTemplateEditor(model: model, store: store, original: template) { value in
                var next = store.library
                if let index = next.templates.firstIndex(where: { $0.id == value.id }) { next.templates[index] = value }
                else { next.templates.append(value) }
                try store.save(next)
                if next.activeTemplateID == value.id { model.refreshPayroll() }
                query = ""; location = value.locationID; templateID = value.id
            }
        }
        .sheet(isPresented: $creatingLocation) {
            PayrollLocationSheet(appearance: appearance, name: $locationName, save: addLocation)
        }
        .alert(L10n.text("templates.import_preview"), isPresented: $confirmImport) {
            Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) { importing = nil }
            Button(L10n.text("templates.import_copy")) { finishImport(replace: false) }
            if let incoming = importing, store.library.templates.contains(where: { $0.id == incoming.template.id }) {
                Button(L10n.text("templates.replace"), role: .destructive) { finishImport(replace: true) }
            }
        } message: {
            if let package = importing {
                Text(package.template.name + "\n" + package.template.policy.currency + " · v" + package.schemaVersion + "\n" + L10n.format("templates.rule_count", String(package.template.program.rules.count)))
            }
        }
        .alert(L10n.text("templates.apply"), isPresented: $confirmApply) {
            Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) {}
            Button(L10n.text("templates.apply"), action: apply)
        } message: { Text(L10n.text("templates.apply_detail")) }
    }
    private var browser: some View {
        let index = store.locationIndex
        let visibleTemplates = visibleTemplates(in: index)
        let activeID = model.activePayrollTemplate?.id
        let node = location.flatMap { id in store.library.allLocations.first { $0.id == id } }
        let custom = node.map { $0.country != .china && PayrollCatalog.bundledPolicies(for: $0.country).isEmpty } ?? false
        return HSplitView {
            VStack(spacing: 12) {
                TextField(L10n.text("templates.search"), text: $query).padding(.horizontal, 12)
                    .accessibilityLabel(L10n.text("templates.search"))
                PayrollLocationTree(index: index, accent: appearance.palette.color, selection: $location, query: $query) { item in
                    if item.country == .custom && !store.library.templates.contains(where: { index.includes($0.locationID, under: item.id) }) {
                        createTemplate(at: item)
                    }
                }
                BrewMenuPicker(L10n.text("templates.add_location"), selection: Binding(get: { "" }, set: { kind in
                    guard !kind.isEmpty else { return }
                    locationKind = kind; locationName = ""; creatingLocation = true
                })) {
                    Text(L10n.text("templates.add_location")).tag("").selectionDisabled()
                    Text(L10n.text("templates.add_country")).tag("country")
                    ForEach(["subdivision", "city", "district"], id: \.self) { kind in
                        Text(L10n.text("templates.location." + kind)).tag(kind).selectionDisabled(location == nil)
                    }
                }.labelsHidden().padding(12)
            }.frame(minWidth: 190, idealWidth: 240, maxWidth: 300, maxHeight: .infinity, alignment: .top)
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text((query.isEmpty ? location.flatMap { index.paths[$0] } : nil) ?? L10n.text("templates.all")).font(.headline)
                    Spacer()
                    Button(L10n.text("templates.import"), systemImage: "square.and.arrow.down", action: selectImport)
                    if custom, query.isEmpty, let node, !visibleTemplates.isEmpty {
                        if node.country == model.regional.region {
                            Menu(L10n.text("templates.create")) {
                                Button(L10n.text("templates.create")) { createTemplate(at: node) }
                                Button(L10n.text("templates.save_current"), action: saveCurrent)
                            }.fixedSize()
                        } else {
                            Button(L10n.text("templates.create"), systemImage: "plus") { createTemplate(at: node) }
                        }
                    } else if !custom || node?.country == model.regional.region || !query.isEmpty {
                        Button(L10n.text("templates.save_current"), systemImage: "plus", action: saveCurrent)
                    }
                }
                if visibleTemplates.isEmpty {
                    VStack(spacing: 14) {
                        if query.isEmpty, let node, custom {
                            Button(L10n.text("templates.create"), systemImage: "plus") { createTemplate(at: node) }
                                .buttonStyle(BrewButtonStyle(prominent: true))
                        } else {
                            Text(L10n.text("templates.empty")).foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity, minHeight: 140, maxHeight: .infinity)
                } else {
                    List(selection: $templateID) {
                        ForEach(visibleTemplates) { template in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(verbatim: template.displayName).font(.headline)
                                    if activeID == template.id {
                                        Label(L10n.text("templates.active"), systemImage: "checkmark.circle.fill")
                                            .font(.caption).foregroundStyle(appearance.palette.success)
                                    }
                                }
                                Text(verbatim: index.paths[template.locationID] ?? "").font(.caption).foregroundStyle(.secondary)
                            }.padding(.vertical, 5).tag(template.id)
                        }
                    }.scrollContentBackground(.hidden).frame(minHeight: 66)
                }
                if let template = visibleTemplates.first(where: { $0.id == templateID }) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text(verbatim: template.displayName).font(.title3.bold())
                            InfoHelp(text: L10n.text("templates.structure_detail")).frame(width: 18, height: 18)
                            Spacer()
                        }
                        Text([template.policy.currency, WorkTimeZoneOptions.title(template.policy.timeZone), String(template.policy.taxYear),
                              L10n.format("templates.rule_count", String(template.program.rules.count))].joined(separator: " · "))
                            .foregroundStyle(.secondary)
                        if template.chinaPolicy != nil || !template.policy.taxes.isEmpty || !template.policy.contributions.isEmpty || !template.policy.sources.isEmpty {
                            DisclosureGroup(L10n.text("templates.policy_details"), isExpanded: $showingPolicyDetails) {
                                ScrollView {
                                    if showingPolicyDetails { templateDetails(template) }
                                }.frame(height: 128)
                            }.disclosureGroupStyle(BrewDisclosureGroupStyle())
                        }
                        HStack {
                            Button(L10n.text("templates.edit")) { edit(template) }
                            Button(L10n.text("templates.export"), systemImage: "square.and.arrow.up") { export(template) }
                            if !template.id.hasPrefix("builtin.") {
                                ConfirmDeleteButton(L10n.text("templates.delete"), message: template.name) {
                                    perform {
                                        var next = store.library
                                        next.templates.removeAll { $0.id == template.id }
                                        if next.activeTemplateID == template.id { next.activeTemplateID = nil }
                                        try store.save(next); model.refreshPayroll(); templateID = nil
                                    }
                                }
                                    .help(L10n.text("templates.delete")).accessibilityLabel(L10n.text("templates.delete"))
                            }
                            Spacer()
                            Button(L10n.text("templates.apply")) { requestApply(template) }.buttonStyle(BrewButtonStyle(prominent: true))
                        }
                    }.padding(16).background(appearance.palette.surface)
                }
            }.padding(24).frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }
    private func templateDetails(_ template: PayrollTemplate) -> some View {
        let policy = template.policy
        let rate = FloatingPointFormatStyle<Double>.Percent(locale: language.currentLocale).precision(.fractionLength(0...4))
        return LazyVStack(alignment: .leading, spacing: 6) {
            if let china = template.chinaPolicy {
                LabeledContent(L10n.text("ui.employee_housing_fund.a018d750"), value: (template.employeeHousingFundRate ?? china.employerHousingFundRate).formatted(rate))
            }
            ForEach(policy.taxes) { layer in
                let status = policy.selectedStatus(for: layer, input: model.regional.input)
                let entries = layer[bandsFor: status]
                if layer.usesBands && !entries.isEmpty {
                    Text(L10n.text(layer.name)).fontWeight(.semibold)
                    ForEach(entries) { band in
                        HStack {
                            Text(model.currency.formatAmount(band.lower, currencyCode: policy.currency))
                            Spacer()
                            Text(band.rate.formatted(rate))
                        }
                    }
                } else {
                    LabeledContent(L10n.text(layer.name), value: L10n.text("payroll.rate_varies"))
                }
            }
            if !policy.contributions.isEmpty {
                Grid(horizontalSpacing: 14, verticalSpacing: 6) {
                    GridRow {
                        Text(L10n.text("ui.contributions.7219a025"))
                        Text(L10n.text("ui.employee.14014e6a"))
                        Text(L10n.text("ui.employer.54a3b64c"))
                    }.foregroundStyle(.secondary)
                    ForEach(policy.contributions) { rule in
                        GridRow {
                            Text(L10n.text(rule.name)).frame(maxWidth: .infinity, alignment: .leading)
                            Text(rule.displayRate(employee: true, currency: policy.currency))
                            Text(rule.displayRate(employee: false, currency: policy.currency))
                        }
                    }
                }
            }
            ForEach(policy.sources) { source in
                if let url = URL(string: source.url), url.scheme == "https" { Link(L10n.text(source.title), destination: url) }
            }
        }.font(.caption).monospacedDigit().padding(.trailing, 10)
    }
    private func perform(reportSuccess: Bool = true, _ action: () throws -> Void) {
        do {
            try action()
            if reportSuccess { isError = false; message = L10n.text("templates.saved") }
        }
        catch { message = L10n.message(error); isError = true }
    }
    private func createTemplate(at node: PayrollLocation) {
        editing = .customDraft(at: node, currency: model.activeCurrencyCode, timeZone: model.regional.timeZoneID)
    }

    private func saveCurrent() {
        let root = "country." + model.regional.region.rawValue
        let node = store.library.allLocations.first { $0.id == location && $0.country == model.regional.region }?.id ?? root
        editing = model.currentPayrollTemplate(name: L10n.text("templates.new"), locationID: node)
    }
    private func edit(_ value: PayrollTemplate) {
        var copy = value
        if copy.id.hasPrefix("builtin.") { copy.name = copy.displayName; copy.basedOn = copy.id; copy.id = UUID().uuidString }
        editing = copy
    }
    private func addLocation() {
        perform {
            let parent = locationKind == "country" ? nil : store.library.allLocations.first { $0.id == location }
            guard locationKind == "country" || parent != nil else { throw PayrollRuleProgram.failure("parent") }
            let node = PayrollLocation(id: UUID().uuidString, parentID: parent?.id, name: locationName.trimmingCharacters(in: .whitespacesAndNewlines), country: parent?.country ?? .custom, kind: locationKind)
            var next = store.library; next.locations.append(node); try store.save(next); location = node.id
        }
    }
    private func requestApply(_ template: PayrollTemplate) {
        let values = store.library.personalInputValues[template.id] ?? [:]
        if template.program.parameters.contains(where: { $0.requiresInput && values[$0.id] == nil })
            || template.requiresOvertimeInput && values[PayrollTemplate.overtimeInputID] == nil {
            edit(template)
        } else { confirmApply = true }
    }
    private func apply() {
        guard let template = selected else { return }
        perform(reportSuccess: false) {
            var next = store.library; next.activeTemplateID = template.id
            try model.applyPayrollTemplate(template, library: next)
            onApply()
            dismiss()
        }
    }
    private func export(_ template: PayrollTemplate) {
        model.access.authorizeDataTransfer {
            let panel = NSSavePanel(); panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "DayPerk-template-v1.0.json"
            guard let window = NSApp.keyWindow else { return }
            panel.beginSheetModal(for: window) { response in
                guard response == .OK, let url = panel.url, access.settingsUnlocked && !access.isDataLocked && !privacy.isPrivacyModeEnabled else { return }
                perform { try store.export(template).write(to: url, options: .atomic) }
            }
        }
    }
    private func selectImport() {
        model.access.authorizeDataTransfer {
            let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.canChooseDirectories = false; panel.allowsMultipleSelection = false
            guard let window = NSApp.keyWindow else { return }
            panel.beginSheetModal(for: window) { response in
                guard response == .OK, let url = panel.url, access.settingsUnlocked && !access.isDataLocked && !privacy.isPrivacyModeEnabled else { return }
                let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
                perform(reportSuccess: false) {
                    guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= 5 * 1024 * 1024 else { throw PayrollRuleProgram.failure("file size") }
                    importing = try store.read(Data(contentsOf: url)); confirmImport = true
                }
            }
        }
    }
    private func finishImport(replace: Bool) {
        guard var package = importing else { return }
        perform {
            if !replace && store.library.allTemplates.contains(where: { $0.id == package.template.id }) { package.template.id = UUID().uuidString }
            try store.importing(package, replace: replace)
            templateID = package.template.id; location = package.template.locationID
        }
        importing = nil
    }
}

struct PayrollTemplateEditor: View {
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance: AppearanceSettings
    @ObservedObject var model: DayPerkModel
    @ObservedObject var store: PayrollTemplateStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PayrollTemplate
    @State private var result: [(PayrollAtomicRule, Decimal)] = []
    @State private var message = ""
    var save: (PayrollTemplate) throws -> Void
    init(model: DayPerkModel, store: PayrollTemplateStore, original: PayrollTemplate, save: @escaping (PayrollTemplate) throws -> Void) {
        self.model = model; self.store = store; appearance = model.appearance; self.save = save
        var draft = original
        let values = store.library.personalInputValues[original.id] ?? original.basedOn.flatMap { store.library.personalInputValues[$0] } ?? [:]
        for index in draft.program.parameters.indices where !draft.program.parameters[index].isRuleConstant {
            if let value = values[draft.program.parameters[index].id] {
                draft.program.parameters[index].value = value; draft.program.parameters[index].requiresInput = false
            }
        }
        if let amount = values[PayrollTemplate.overtimeInputID] {
            draft.overtime.dailyAmount = NSDecimalNumber(decimal: amount).doubleValue; draft.requiresOvertimeInput = false
        }
        _draft = State(initialValue: draft)
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(L10n.text(store.library.templates.contains { $0.id == draft.id } ? "templates.edit" : "templates.create")).font(.title2.weight(.semibold))
                InfoHelp(text: L10n.text("rules.help")).frame(width: 18, height: 18)
                Spacer()
            }.padding(24)
            Form {
                BrewSection {
                    BrewMenuPicker(L10n.text("templates.location"), selection: $draft.locationID) {
                        ForEach(store.library.allLocations.filter { $0.country == draft.region && (store.locationIndex.paths[$0.id] != nil || $0.id == draft.locationID) }) { node in Text(verbatim: store.locationIndex.paths[node.id] ?? node.displayName).tag(node.id) }
                    }
                    if draft.region == .custom {
                        BrewMenuPicker(L10n.text("rules.currency"), selection: $draft.policy.currency) {
                            ForEach(SupportedCurrency.allCases, id: \.rawValue) { currency in Text(currency.rawValue).tag(currency.rawValue) }
                        }
                    }
                    if draft.region == .custom || draft.policy.id == PayrollTemplate.blankPolicyID {
                        LabeledContent(L10n.text("ui.work_time_zone.150fd218")) {
                            WorkTimeZonePicker(identifier: $draft.policy.timeZone, preferredCity: model.regional.timeZoneID)
                        }
                    }
                    TextField(L10n.text("templates.name"), text: $draft.name)
                    if draft.region != .custom { Text(draft.policy.currency + " · " + draft.region.name).foregroundStyle(.secondary) }
                }
                BrewSection {
                    HStack {
                        Text(L10n.text("rules.mode"))
                        InfoHelp(text: L10n.text("rules.mode_help")).frame(width: 18, height: 18)
                        Spacer()
                        BrewMenuPicker("", selection: $draft.calculationMode) {
                            Text(L10n.text(draft.policy.id == PayrollTemplate.blankPolicyID ? "rules.mode.blank" : "rules.mode.regional")).tag("regional")
                            Text(L10n.text("rules.mode.rules")).tag("rules")
                        }.labelsHidden().accessibilityLabel(L10n.text("rules.mode"))
                    }
                }
                if draft.region == .china {
                    BrewSection(L10n.text("templates.policy_details")) {
                        BrewMenuPicker(L10n.text("templates.social_basis"), selection: Binding(get: { draft.socialBaseFollowsSalary ?? true }, set: { draft.socialBaseFollowsSalary = $0 })) {
                            Text(L10n.text("templates.basis.salary")).tag(true)
                            Text(L10n.text("templates.basis.declared")).tag(false)
                        }
                        BrewMenuPicker(L10n.text("templates.housing_basis"), selection: Binding(get: { draft.housingBaseFollowsSalary ?? true }, set: { draft.housingBaseFollowsSalary = $0 })) {
                            Text(L10n.text("templates.basis.salary")).tag(true)
                            Text(L10n.text("templates.basis.declared")).tag(false)
                        }
                        TextField(L10n.text("templates.housing_rate"), value: Binding(get: { draft.employeeHousingFundRate ?? draft.chinaPolicy?.employerHousingFundRate ?? 0.12 }, set: { draft.employeeHousingFundRate = $0 }), format: .percent)
                    }
                }
                BrewSection(L10n.text("rules.parameters"), help: L10n.text("templates.input_help")) {
                    ForEach($draft.program.parameters, id: \.editorID) { $parameter in
                        HStack {
                            BrewMenuPicker("", selection: $parameter.isRuleConstant) {
                                Text(L10n.text("templates.input")).tag(false)
                                Text(L10n.text("templates.constant")).tag(true)
                            }.labelsHidden().onChange(of: parameter.isRuleConstant) { _, constant in if constant { parameter.requiresInput = false } }
                            TextField(L10n.text("templates.name"), text: $parameter.name).labelsHidden()
                            TextField(L10n.text("rules.id"), text: $parameter.id).labelsHidden().fontDesign(.monospaced)
                            TextField(L10n.text("rules.value"), value: Binding<Decimal?>(get: { parameter.requiresInput ? nil : parameter.value }, set: {
                                parameter.value = $0 ?? 0; parameter.requiresInput = $0 == nil
                            }), format: .number).labelsHidden().frame(width: 110)
                            ConfirmDeleteButton(L10n.text("rules.remove_parameter"), message: parameter.name) { draft.program.parameters.removeAll { $0.id == parameter.id } }
                                .help(L10n.text("rules.remove_parameter")).accessibilityLabel(L10n.text("rules.remove_parameter"))
                        }
                    }
                    Button(L10n.text("rules.add_parameter"), systemImage: "plus") {
                        draft.program.parameters.append(PayrollRuleParameter(id: draft.program.nextID("p"), name: L10n.text("rules.new_parameter")))
                    }
                }
                BrewSection(L10n.text("rules.title"), help: L10n.text("templates.tax_help")) {
                    ForEach($draft.program.rules, id: \.editorID) { $rule in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                BrewMenuPicker("", selection: $rule.role) { ForEach(PayrollRuleRole.allCases) { Text($0.title).tag($0) } }.labelsHidden()
                                TextField(L10n.text("templates.name"), text: $rule.name).labelsHidden()
                                ConfirmDeleteButton(L10n.text("rules.remove_rule"), message: rule.name) { draft.program.rules.removeAll { $0.id == rule.id } }
                                    .help(L10n.text("rules.remove_rule")).accessibilityLabel(L10n.text("rules.remove_rule"))
                            }
                            TextField(L10n.text("rules.id"), text: $rule.id).fontDesign(.monospaced)
                            TextField(L10n.text("rules.expression"), text: $rule.expression, axis: .vertical).fontDesign(.monospaced).lineLimit(1...5)
                            if let value = result.first(where: { $0.0.id == rule.id }) { Text("= " + NSDecimalNumber(decimal: value.1).stringValue).monospacedDigit().foregroundStyle(.secondary) }
                        }.padding(.vertical, 8)
                    }
                    HStack {
                        Button(L10n.text("rules.add_rule"), systemImage: "plus") { draft.program.rules.append(PayrollAtomicRule(id: draft.program.nextID("r"), name: L10n.text("rules.new_rule"))) }
                        Spacer()
                        Menu(L10n.text("rules.examples")) {
                            Button(L10n.text("rules.example.supplement")) { draft.program.rules += [PayrollAtomicRule(id: draft.program.nextID("supplement"), name: L10n.text("rules.example.supplement"), expression: "basicSalary * 0.05", role: .income)] }
                            Button(L10n.text("rules.example.tax")) { draft.program.rules += [PayrollAtomicRule(id: draft.program.nextID("localTax"), name: L10n.text("rules.example.tax"), expression: "tax(max(0, baseGross - 1000), 0, 0.05, 10000, 0.1)", role: .tax)] }
                            Button(L10n.text("rules.example.leave")) { draft.program.rules += [PayrollAtomicRule(id: draft.program.nextID("leaveBalance"), name: L10n.text("rules.example.leave"), expression: "min(15, month * 1.25) + ledger_leaveCredit_year - ledger_leaveUsed_year", role: .value)] }
                        }
                    }
                }
                BrewSection(L10n.text("rules.overtime")) {
                    BrewMenuPicker(L10n.text("rules.overtime_basis"), selection: $draft.overtime.basis) {
                        Text(L10n.text("rules.overtime.fixed")).tag(OvertimePayBasis.fixedDays)
                        Text(L10n.text("rules.overtime.workdays")).tag(OvertimePayBasis.monthlyWorkdays)
                        Text(L10n.text("rules.overtime.daily")).tag(OvertimePayBasis.daily)
                    }
                    if draft.overtime.basis == .fixedDays { TextField(L10n.text("rules.overtime.days"), value: $draft.overtime.fixedDays, format: .number) }
                    if draft.overtime.basis == .daily {
                        TextField(L10n.text("rules.overtime.amount"), value: Binding<Double?>(get: { draft.requiresOvertimeInput ? nil : draft.overtime.dailyAmount }, set: {
                            draft.overtime.dailyAmount = $0 ?? 0; draft.requiresOvertimeInput = $0 == nil
                        }), format: .number)
                    }
                    TextField(L10n.text("rules.overtime.hours"), value: $draft.overtime.standardDailyHours, format: .number)
                    TextField(L10n.text("rules.overtime.multiplier"), value: $draft.overtimeMultiplier, format: .number)
                }
            }.formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
            if !message.isEmpty {
                Text(message).font(.callout).foregroundStyle(appearance.palette.danger).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 12)
            }
            HStack {
                Button(L10n.text("rules.preview")) { validate(saveChanges: false) }
                Spacer()
                Button(L10n.text("ui.cancel.2cd0f3be")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("templates.save")) { validate(saveChanges: true) }.buttonStyle(BrewButtonStyle(prominent: true))
            }.padding(24)
        }.frame(width: 800, height: 760)
            .modifier(PayrollSheetChrome(appearance: appearance))
            .onChange(of: draft.program) { _, _ in result = []; message = "" }
    }
    private func validate(saveChanges: Bool) {
        do {
            guard model.access.settingsUnlocked && !model.access.isDataLocked && !model.privacy.isPrivacyModeEnabled else { throw PayrollRuleProgram.failure("locked") }
            draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            try draft.validate()
            if !saveChanges || !draft.program.parameters.contains(where: \.requiresInput) {
                result = try model.previewPayrollTemplate(draft).rows
            }
            if saveChanges {
                draft.revision += 1
                if store.library.activeTemplateID == draft.id {
                    var next = store.library
                    if let index = next.templates.firstIndex(where: { $0.id == draft.id }) { next.templates[index] = draft }
                    try model.applyPayrollTemplate(draft, library: next)
                } else { try save(draft) }
                dismiss()
            }
            message = ""
        } catch { message = L10n.message(error) }
    }
}

private struct PayrollLedgerView: View {
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject var model: DayPerkModel
    @ObservedObject var store: PayrollTemplateStore
    @Binding var entries: [PayrollLedgerEntry]
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    var body: some View {
        VStack {
            Form {
                ForEach($entries) { $entry in
                    BrewSection {
                        HStack {
                            DatePicker(L10n.text("rules.date"), selection: Binding(get: { ChinaHolidayCalendar.date(entry.date) ?? Date() }, set: { entry.date = WorkPlan.dayKey($0, calendar: model.workCalendar) }), displayedComponents: .date)
                            Spacer()
                            ConfirmDeleteButton(L10n.text("rules.remove_event"), message: entry.tag) { entries.removeAll { $0.id == entry.id } }
                                .help(L10n.text("rules.remove_event")).accessibilityLabel(L10n.text("rules.remove_event"))
                        }
                        HStack {
                            Text(entry.currency).foregroundStyle(.secondary)
                            Spacer()
                            BrewMenuPicker(L10n.text("rules.unit"), selection: $entry.unit) {
                                ForEach(["money", "days", "hours", "quantity"], id: \.self) { unit in Text(L10n.text("rules.unit." + unit)).tag(unit) }
                            }
                        }
                        TextField(L10n.text("rules.tag"), text: $entry.tag)
                        TextField(L10n.text("rules.value"), value: $entry.amount, format: .number)
                    }
                }
            }.formStyle(.grouped).modifier(BrewFormSurface()).scrollContentBackground(.hidden)
            if !message.isEmpty {
                Text(message).font(.callout).foregroundStyle(model.appearance.palette.danger)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            }
            HStack {
                Button(L10n.text("rules.add_event"), systemImage: "plus") { entries.append(PayrollLedgerEntry(date: model.businessTodayKey, tag: "event", amount: 0, currency: model.activeCurrencyCode)) }
                Spacer()
                Button(L10n.text("ui.cancel.2cd0f3be")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("templates.save")) {
                    do {
                        guard model.access.settingsUnlocked && !model.access.isDataLocked && !model.privacy.isPrivacyModeEnabled else { throw PayrollRuleProgram.failure("locked") }
                        var next = store.library; next.ledger = entries
                        try next.validate()
                        try UserDataStore.shared.performAtomicUpdate({
                            try store.save(next); model.refreshPayroll()
                            if let error = model.actionError { throw PayrollRuleProgram.failure(error) }
                        }, rollback: { store.reload(); model.refreshPayroll() })
                        entries = store.library.ledger; message = ""
                    } catch { message = L10n.message(error) }
                }.buttonStyle(BrewButtonStyle(prominent: true))
            }.padding(24)
        }
    }
}

private struct PayrollLocationSheet: View {
    @ObservedObject var appearance: AppearanceSettings
    @Binding var name: String
    var save: () -> Void
    @Environment(\.dismiss) private var dismiss
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.text("templates.add_location")).font(.title2.weight(.semibold))
            TextField(L10n.text("templates.name"), text: $name).accessibilityLabel(L10n.text("templates.name"))
            HStack {
                Spacer()
                Button(L10n.text("ui.cancel.2cd0f3be")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("templates.save")) { save(); dismiss() }
                    .buttonStyle(BrewButtonStyle(prominent: true)).keyboardShortcut(.defaultAction).disabled(trimmed.isEmpty)
            }
        }.padding(24).frame(width: 420)
            .modifier(PayrollSheetChrome(appearance: appearance))
    }
}

private struct PayrollSheetChrome: ViewModifier {
    @ObservedObject var appearance: AppearanceSettings

    func body(content: Content) -> some View {
        content
            .background { BrewBackground(appearance: appearance) }
            .environment(\.colorScheme, appearance.palette.scheme)
            .environment(\.brewVisualStyleOverride, appearance.style)
            .environment(\.brewPaletteOverride, appearance.palette)
            .foregroundStyle(.primary)
            .buttonStyle(BrewButtonStyle()).textFieldStyle(BrewTextFieldStyle()).toggleStyle(BrewToggleStyle())
            .background(InputFocusDismissal()).background(GoalSheetOutsideDismissal())
            .withoutInitialFocus()
    }
}
