import AppKit
import SwiftUI

struct AppUpdateRow: View {
    let channel: AppUpdateChannel
    @ObservedObject private var language = LocalizationManager.shared
    @ObservedObject private var appearance = AppearanceSettings.shared
    @State private var opening = false
    @State private var failed = false

    static func version(in bundle: Bundle, channel: AppUpdateChannel) -> String {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
        guard channel.showsBuild, let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String, !build.isEmpty else { return version }
        return "\(version) (\(build))"
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                currentVersion.fixedSize()
                Spacer(minLength: 4)
                checkButton
            }
            VStack(alignment: .leading, spacing: 8) {
                currentVersion
                checkButton
            }
        }
        if failed {
            Text(L10n.format("update.failed", channel.rawValue))
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var currentVersion: some View {
        HStack(spacing: 9) {
            Label(L10n.text("update.current"), systemImage: "info.circle").font(.headline)
            Text(Self.version(in: .main, channel: channel)).monospacedDigit()
            if channel.showsBuild {
                Text(verbatim: channel.rawValue)
                    .font(.callout.weight(.medium)).foregroundStyle(.tint)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(.tint.opacity(0.12), in: BrewContour(style: appearance.style, radius: 9))
            }
        }.accessibilityElement(children: .combine)
    }

    private var checkButton: some View {
        Button {
            guard !opening else { return }
            failed = false
            opening = true
            Task { @MainActor in
                failed = !(await channel.open())
                opening = false
            }
        } label: {
            HStack(spacing: 5) {
                Text(L10n.text("update.check"))
                Image(systemName: "arrow.up.right").font(.caption.weight(.semibold)).accessibilityHidden(true)
            }
        }
        .fixedSize()
        .disabled(opening)
        .help(L10n.format("update.destination", channel.rawValue))
        .accessibilityHint(L10n.format("update.destination", channel.rawValue))
        .accessibilityIdentifier("settings-check-updates")
    }
}
