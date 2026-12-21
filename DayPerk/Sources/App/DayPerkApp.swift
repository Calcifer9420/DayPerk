import Combine
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusBarController: StatusBarController?
    private var storageObserver: NSObjectProtocol?
    private var storageNoticeObserver: NSObjectProtocol?
    #if DAYPERK_LOCAL_PREVIEW
    private var previewLanguageObserver: AnyCancellable?
    #endif

    func applicationDidFinishLaunching(_: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let error = UserDataStore.shared.readError {
            NSAlert(error: error).runModal(); NSApp.terminate(nil); return
        }
        if let preserved = UserDataStore.shared.recoveredUnreadableFile {
            let alert = NSAlert()
            alert.messageText = L10n.text("storage.recovered.title")
            alert.informativeText = L10n.format("storage.recovered.detail", preserved.path)
            alert.runModal()
        }
        storageObserver = NotificationCenter.default.addObserver(forName: .dayPerkStorageFailed, object: nil, queue: .main) { notification in
            if let error = notification.object as? Error { NSAlert(error: error).runModal() }
        }
        storageNoticeObserver = NotificationCenter.default.addObserver(forName: .dayPerkStorageNeedsAttention, object: nil, queue: .main) { _ in
            StorageNotice.presentIfNeeded()
        }
        LogService.info(L10n.text("ui.application_started.558781bd"))

        if let identifier = Bundle.main.bundleIdentifier,
           identifier.hasPrefix("app.dayperk.tests.") || identifier.hasPrefix("app.dayperk.documentation.") {
            if ProcessInfo.processInfo.environment["DAYPERK_FOREGROUND_UI_TESTS"] != "1" {
                NSApp.setActivationPolicy(.prohibited)
            }
            return
        }

        if LocalPreviewMode.enabled && !LocalPreviewMode.isLocalTestBundle(Bundle.main.bundleIdentifier) {
            NSApp.terminate(nil)
            return
        }

        let seedsPreview = LocalPreviewMode.enabled && LocalPreviewMode.requiresInitialSeed()
        if seedsPreview {
            do { try LocalPreviewMode.prepare(LocalPreviewMode.loadSeed()) }
            catch { NSAlert(error: error).runModal(); NSApp.terminate(nil); return }
        }
        #if DAYPERK_LOCAL_PREVIEW
        do {
            let regional = RegionalPayrollSettings()
            try LocalPreviewWorkStatusScenarios.install(calendar: regional.calendar,
                currencyCode: regional.region == .china ? "CNY" : regional.selectedPolicy.currency)
            try LocalPreviewScenarios.install(currencyCode: regional.region == .china ? "CNY" : regional.selectedPolicy.currency,
                calendar: regional.calendar)
        } catch { NSAlert(error: error).runModal(); NSApp.terminate(nil); return }
        #endif
        statusBarController = StatusBarController()
        StorageNotice.presentIfNeeded()
        if LocalPreviewMode.enabled {
            do {
                let model = statusBarController!.model
                if seedsPreview { try LocalPreviewMode.apply(LocalPreviewMode.loadSeed(), to: model) }
                #if DAYPERK_LOCAL_PREVIEW
                previewLanguageObserver = LocalizationManager.shared.$currentLocale
                    .receive(on: DispatchQueue.main).sink { [weak model] _ in
                        guard let model else { return }
                        do { try LocalPreviewScenarios.relocalize(controller: model.goals) }
                        catch { model.actionError = error.localizedDescription }
                    }
                #endif
                if CommandLine.arguments.contains("--enable-caffeine") { model.tracking.setCaffeine(true, triggerAutomation: false) }
                if !CommandLine.arguments.contains("--background") { statusBarController?.showPopover = true }
            } catch {
                let alert = NSAlert(error: error)
                alert.runModal()
                NSApp.terminate(nil)
            }
            return
        }
        if CommandLine.arguments.contains("--enable-caffeine") {
            statusBarController?.model.tracking.setCaffeine(true, triggerAutomation: false)
        } else if LaunchAtLoginManager.shared.startsCaffeine && !CommandLine.arguments.contains("--background") {
            statusBarController?.model.tracking.setCaffeine(true)
        }
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if hasVisibleWindows {
            NSApp.keyWindow?.makeKeyAndOrderFront(nil)
            return true
        }

        statusBarController?.showPopover = true
        return true
    }

    func applicationWillTerminate(_: Notification) {
        statusBarController?.shutdown()
        _ = UserDataStore.shared.synchronize()
        LogService.info(L10n.text("ui.application_quit.0b009bfa"))
    }
}

@main
struct DayPerkApp: App {
    @ObservedObject private var language = LocalizationManager.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        Settings {}
            .commands {
                CommandGroup(replacing: .appSettings) {
                    Button(L10n.text("ui.settings.148d195e")) {
                        appDelegate.statusBarController?.showSettingsWindow()
                    }.keyboardShortcut(",", modifiers: .command)
                }
                CommandMenu(L10n.text("ui.work_tracking.251d9be1")) {
                    Button(L10n.text("ui.open_menu_panel.e39e620f")) {
                        appDelegate.statusBarController?.showPopover = true
                    }
                    Button(L10n.text("ui.open_tracking_window.380761c8")) {
                        appDelegate.statusBarController?.showDashboardWindow()
                    }
                }
            }
    }
}
