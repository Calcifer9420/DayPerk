import SwiftUI

struct DashboardToolbar: View {
    var privacyHidden: Bool
    var showcaseEnabled: Bool
    var clockOutTitle: String
    var canClockOut = true
    var isAuthenticating = false
    var status: AnyView? = nil
    var openSettings: () -> Void
    var lock: () -> Void
    var togglePrivacy: () -> Void
    var clockOut: () -> Void
    var toggleShowcase: () -> Void
    var quit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            icon("slider.horizontal.3", title: L10n.text("ui.settings.df3d58c7"), action: openSettings)
                .accessibilityIdentifier("dashboard-settings")
            icon("lock.fill", title: L10n.text("ui.lock_all.32e12e99"), action: lock)
            icon(privacyHidden ? "eye" : "eye.slash",
                title: L10n.text(privacyHidden ? "ui.show_sensitive.43068b4c" : "ui.hide_sensitive.f436386c"), action: togglePrivacy)
            if let status { status }
            Spacer(minLength: 0)
            Button(clockOutTitle, action: clockOut).buttonStyle(BrewButtonStyle(prominent: true))
                .fixedSize(horizontal: true, vertical: false).disabled(!canClockOut)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["clock-out"] = $1 }
            icon("camera", title: L10n.text("report.showcase"), prominent: showcaseEnabled, action: toggleShowcase)
                .disabled(isAuthenticating).help(L10n.text("dashboard.showcase_help"))
                .accessibilityIdentifier("showcase-mode")
                .accessibilityValue(L10n.text(showcaseEnabled ? "report.showcase_on" : "report.showcase_off"))
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["showcase"] = $1 }
            icon("power", title: L10n.text("ui.quit.498e1d59"), role: .destructive, action: quit)
                .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["quit"] = $1 }
        }.controlSize(.small).lineLimit(1)
            .transformAnchorPreference(key: PanelAreaAnchors.self, value: .bounds) { $0["footer"] = $1 }
    }

    private func icon(_ symbol: String, title: String, prominent: Bool = false, role: ButtonRole? = nil,
                      action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            Label(title, systemImage: symbol).labelStyle(.iconOnly).frame(width: 16, height: 16)
        }.buttonStyle(BrewButtonStyle(prominent: prominent)).help(title).accessibilityLabel(title)
    }
}
