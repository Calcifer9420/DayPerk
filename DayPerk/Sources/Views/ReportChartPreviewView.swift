import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ReportChartPreviewImage: Identifiable {
    let id = UUID()
    let data: Data
    let image: NSImage
    let filename: String

    init(data: Data, filename: String) throws {
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data; self.image = image; self.filename = filename
    }

    func fittedSize(in viewport: CGSize, zoom: CGFloat = 1) -> CGSize {
        let fit = min(max(1, viewport.width - 32) / image.size.width, max(1, viewport.height - 32) / image.size.height)
        return CGSize(width: image.size.width * fit * zoom, height: image.size.height * fit * zoom)
    }
}

struct ReportChartPreviewView: View {
    @ObservedObject var model: DayPerkModel
    @ObservedObject private var access: SalaryAccessController
    @ObservedObject private var privacy: PrivacySettings
    @ObservedObject private var language = LocalizationManager.shared
    let preview: ReportChartPreviewImage
    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    @GestureState private var magnification: CGFloat = 1
    @State private var error = ""
    @State private var active = true
    init(model: DayPerkModel, preview: ReportChartPreviewImage) {
        self.model = model; self.preview = preview; access = model.access; privacy = model.privacy
    }
    private var allowed: Bool { access.settingsUnlocked && !access.isDataLocked && !privacy.isPrivacyModeEnabled && !privacy.isStatisticsShowcaseEnabled }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(L10n.text("export.image_preview")).font(.title2.bold())
                Spacer()
                Button { zoom = max(0.25, zoom - 0.25) } label: { Image(systemName: "minus.magnifyingglass") }
                    .help(L10n.text("export.zoom_out")).accessibilityLabel(L10n.text("export.zoom_out"))
                Button { zoom = 1 } label: {
                    Text(zoom == 1 ? L10n.text("export.zoom_fit") : String(Int((zoom * 100).rounded())) + "%").monospacedDigit()
                }.help(L10n.text("export.zoom_fit"))
                Button { zoom = min(6, zoom + 0.25) } label: { Image(systemName: "plus.magnifyingglass") }
                    .help(L10n.text("export.zoom_in")).accessibilityLabel(L10n.text("export.zoom_in"))
            }.padding(20)
            Divider()
            GeometryReader { geometry in
                let size = preview.fittedSize(in: geometry.size, zoom: min(6, max(0.25, zoom * magnification)))
                ScrollView([.horizontal, .vertical]) {
                    if allowed {
                        Image(nsImage: preview.image).resizable().interpolation(.high)
                            .frame(width: size.width, height: size.height)
                            .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                    }
                }
                .simultaneousGesture(MagnifyGesture().updating($magnification) { value, state, _ in state = value.magnification }
                    .onEnded { value in zoom = min(6, max(0.25, zoom * value.magnification)) })
                .accessibilityIdentifier("report-image-preview")
            }
            Divider()
            HStack {
                Button(L10n.text("ui.cancel.2cd0f3be")) { dismiss() }.keyboardShortcut(.cancelAction)
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red).lineLimit(2) }
                Spacer()
                Button(L10n.text("export.save_image"), systemImage: "square.and.arrow.down", action: save)
                    .buttonStyle(BrewButtonStyle(prominent: true)).disabled(!allowed)
            }.padding(20)
        }.frame(width: 1000, height: 760)
            .background(BrewBackground(appearance: model.appearance)).preferredColorScheme(model.appearance.palette.scheme)
            .foregroundStyle(.primary).buttonStyle(BrewButtonStyle())
            .background(GoalSheetOutsideDismissal(onCancel: { dismiss() }, closesOnOtherWindows: true))
            .onChange(of: allowed, initial: true) { _, value in if !value { dismiss() } }
            .onDisappear { active = false }
    }

    private func save() {
        guard allowed else { return }
        model.access.authorizeDataTransfer {
            guard allowed, active, let window = NSApp.keyWindow else { return }
            let panel = NSSavePanel(); panel.allowedContentTypes = [.png]; panel.nameFieldStringValue = preview.filename
            panel.beginSheetModal(for: window) { response in
                guard response == .OK, let url = panel.url, allowed, active else { return }
                do { try preview.data.write(to: url, options: .atomic); ActionToastCenter.shared.show(L10n.text("action.exported")) }
                catch { self.error = error.localizedDescription }
            }
        }
    }
}
