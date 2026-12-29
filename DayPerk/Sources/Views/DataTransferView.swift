import SwiftUI
import UniformTypeIdentifiers

struct DataTransferView: View {
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var appearance = AppearanceSettings.shared
    private struct Transfer: Identifiable {
        let url: URL
        let exporting: Bool
        var id: URL { url }
    }
    @State private var transfer: Transfer?
    @State private var pendingImport: AppDataArchive?
    @State private var confirmingImport = false
    @State private var message = ""
    @State private var isError = false
    private var allowed: Bool { model.access.settingsUnlocked && !model.access.isDataLocked }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text(L10n.text("backup.overview")).foregroundStyle(.secondary)
                    Spacer()
                    Text("v" + DataSchemaVersion.current.text).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                HStack(alignment: .top, spacing: 16) {
                    transferCard("backup.export", detail: "backup.export_detail", symbol: "square.and.arrow.up") {
                        model.access.authorizeDataTransfer { exportBackup(portable: false) }
                    }
                    transferCard("backup.import", detail: "backup.import_detail", symbol: "square.and.arrow.down") {
                        model.access.authorizeDataTransfer(selectImport)
                    }
                }.fixedSize(horizontal: false, vertical: true).disabled(model.access.isAuthenticating)
                HStack(spacing: 10) {
                    Image(systemName: "lock.doc").foregroundStyle(appearance.palette.color)
                    Text(L10n.text("backup.transfer_detail")).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button(L10n.text("backup.transfer")) {
                        model.access.authorizeDataTransfer { exportBackup(portable: true) }
                    }.disabled(model.access.isAuthenticating)
                }
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "folder").foregroundStyle(appearance.palette.color)
                    Text(L10n.text("backup.local_folder")).font(.headline)
                    InfoHelp(text: L10n.text("backup.local_detail")).frame(width: 18, height: 18)
                    Spacer()
                    Button(L10n.text("backup.open_folder")) { NSWorkspace.shared.open(UserDataStore.directory) }
                }
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
                .background(BrewSurface(appearance: appearance, radius: 12)).padding(24)
        }
        .actionFeedback($message, isError: isError)
        .sheet(item: $transfer, onDismiss: {
            if pendingImport != nil { confirmingImport = true }
        }) { request in
            TransferPasswordView(exporting: request.exporting) { password in
                guard allowed else { throw DayPerkInputError(message: L10n.text("backup.unavailable")) }
                if request.exporting {
                    let archive = try snapshot()
                    let bytes = try await Task.detached(priority: .userInitiated) {
                        try AppDataBackup.portable(archive, password: password)
                    }.value
                    guard transfer?.id == request.id, allowed else { throw CancellationError() }
                    try save(bytes, to: request.url)
                } else {
                    let archive = try await Task.detached(priority: .userInitiated) {
                        try AppDataBackup.read(request.url, vault: nil, password: password)
                    }.value
                    guard transfer?.id == request.id, allowed else { throw CancellationError() }
                    pendingImport = archive
                }
            }.background(GoalSheetOutsideDismissal())
        }
        .alert(L10n.text("backup.confirm_title"), isPresented: $confirmingImport) {
            Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) { pendingImport = nil }
            Button(L10n.text("backup.restore"), role: .destructive) {
                guard allowed, let archive = pendingImport else { pendingImport = nil; return }
                do {
                    guard let restore = model.restoreBackup else { throw DayPerkInputError(message: L10n.text("backup.unavailable")) }
                    try restore(archive)
                } catch { message = L10n.message(error); isError = true }
                pendingImport = nil
            }
        } message: {
            Text(L10n.format("backup.confirm_message", pendingImport?.createdAt.formatted(.dateTime.locale(LocalizationManager.shared.currentLocale)) ?? ""))
        }
    }
    private func transferCard(_ title: String, detail: String, symbol: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(appearance.palette.color)
            Text(L10n.text(detail)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            Button(L10n.text(title), action: action)
        }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .brewCard(fill: appearance.palette.sidebar.opacity(0.6))
    }
    private func snapshot() throws -> AppDataArchive {
        model.tracking.checkpoint()
        model.workStatus.checkpoint()
        LaunchAtLoginManager.shared.checkpoint()
        return try AppDataBackup.create()
    }
    private func save(_ bytes: Data, to url: URL) throws {
        try bytes.write(to: url, options: .atomic)
        message = L10n.text("backup.exported"); isError = false
    }
    private func exportBackup(portable: Bool) {
        guard allowed else { return }
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = (portable ? "DayPerk-Transfer-" : "DayPerk-v1.0-") + WorkPlan.dayKey(Date(), calendar: model.workCalendar) + ".dayperk.json"
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.identifier?.rawValue == "DayPerk-preferences" && $0.isVisible }) else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url, allowed else { return }
            if portable {
                transfer = Transfer(url: url, exporting: true)
                return
            }
            do {
                try save(AppDataBackup.encrypted(snapshot()), to: url)
            } catch { message = L10n.message(error); isError = true }
        }
    }
    private func selectImport() {
        guard allowed else { return }
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = true; panel.allowedContentTypes = [.data]
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.identifier?.rawValue == "DayPerk-preferences" && $0.isVisible }) else { return }
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url, allowed else { return }
            do { pendingImport = try AppDataBackup.read(url); confirmingImport = true; isError = false }
            catch is AppDataBackup.PasswordRequired { transfer = Transfer(url: url, exporting: false) }
            catch { message = L10n.message(error); isError = true }
        }
    }
}

private struct TransferPasswordView: View {
    let exporting: Bool
    let submit: (String) async throws -> Void
    @ObservedObject private var appearance = AppearanceSettings.shared
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var repeated = ""
    @State private var failure = ""
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text(exporting ? "backup.transfer" : "backup.import")).font(.title3.bold())
            Text(L10n.text(exporting ? "backup.password_hint" : "backup.unlock_hint"))
                .fixedSize(horizontal: false, vertical: true)
            SecureField(L10n.text("backup.password"), text: $password)
            if exporting { SecureField(L10n.text("backup.repeat"), text: $repeated) }
            if !failure.isEmpty { Text(failure).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Button(L10n.text("ui.cancel.2cd0f3be"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if working { ProgressView().controlSize(.small) }
                Button(L10n.text(exporting ? "backup.transfer" : "backup.unlock")) {
                    working = true
                    failure = ""
                    Task {
                        defer { working = false }
                        do {
                            try await submit(password)
                            dismiss()
                        } catch is CancellationError {
                            dismiss()
                        } catch {
                            failure = exporting ? L10n.message(error) : L10n.text("backup.password_error")
                        }
                    }
                }
                .disabled(password.isEmpty || (exporting && (password.trimmingCharacters(in: .whitespacesAndNewlines).count < 12 || password != repeated)))
                .keyboardShortcut(.defaultAction)
            }
        }
        .disabled(working).interactiveDismissDisabled(working)
        .padding(24).frame(width: 420)
        .buttonStyle(BrewButtonStyle()).fontDesign(appearance.style.skin.fontDesign)
        .preferredColorScheme(appearance.palette.scheme).tint(appearance.palette.color)
        .background(BrewBackground(appearance: appearance, panel: true))
    }
}
