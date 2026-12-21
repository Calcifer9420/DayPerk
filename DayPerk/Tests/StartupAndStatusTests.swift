import AppKit
@testable import DayPerk
import ServiceManagement
import Testing

struct StartupAndStatusTests {
    @Test func testBadgeUsesApplicationIdentityAndKeepsPrivateAmountsHidden() {
        for identifier in ["com.mini.Paytick.Paytick", "app.dayperk.mac", "app.dayperk.documentation.test", "app.dayperk.tests.status", nil] {
            #expect(StatusBarPresentation.title(amount: "123", bundleIdentifier: identifier) == "123")
            #expect(StatusBarPresentation.title(amount: "", bundleIdentifier: identifier).isEmpty)
        }
        #expect(StatusBarPresentation.title(amount: "123", bundleIdentifier: LocalPreviewMode.bundleIdentifier) == "TEST · 123")
        for hidden in [false, true] {
            for showcase in [false, true] {
                for working in [false, true] {
                    let amount = StatusBarPresentation.amount(123, privateMode: hidden, showcase: showcase,
                        isWorking: working, hideWhenPaused: true)
                    let title = StatusBarPresentation.title(amount: amount, bundleIdentifier: LocalPreviewMode.bundleIdentifier)
                    #expect(title == (hidden || showcase || !working ? "TEST" : "TEST · 123"))
                }
            }
        }
        #expect(!LocalPreviewMode.enabled)
    }
    @MainActor @Test func menuBarAmountUsesIndependentPauseAndClockOutSettings() {
        let store = TemporaryTestDefaults(domain: "status-test-\(UUID().uuidString)")!
        store.set(false, forKey: "hideAmountWhenPaused")
        let access = SalaryAccessController(defaults: store) { _, done in done(true) }
        #expect(!access.hideWhenPaused && !access.hideAfterClockOut)
        access.setHideWhenPaused(true)
        access.lockAllData()
        let reopened = SalaryAccessController(defaults: store)
        #expect(reopened.hideWhenPaused && !reopened.hideAfterClockOut)
        #expect(StatusBarPresentation.amount(123, privateMode: false, isWorking: false, hideWhenPaused: reopened.hideAfterClockOut) == "123")
        access.setHideWhenPaused(false)
        access.setHideWhenPaused(true, afterClockOut: true)
        #expect(!access.hideWhenPaused && access.hideAfterClockOut)
    }

    @MainActor @Test func sensitiveMaskSurvivesLockUnlockAndRelaunch() {
        let store = TemporaryTestDefaults(domain: "sensitive-visibility-test-\(UUID().uuidString)")!
        let privacy = PrivacySettings(defaults: store)
        let access = SalaryAccessController(defaults: store) { _, done in done(true) }
        #expect(!privacy.isPrivacyModeEnabled)
        access.setSensitiveInformationHidden(true, privacy: privacy)
        access.setHideWhenPaused(false)
        access.lockAllData(); access.unlockAllData()
        #expect(!access.isDataLocked && access.settingsUnlocked && privacy.isPrivacyModeEnabled)
        #expect(PrivacySettings(defaults: store).isPrivacyModeEnabled && !access.hideWhenPaused)
        #expect(StatusBarPresentation.amount(123, privateMode: privacy.isPrivacyModeEnabled || access.isDataLocked).isEmpty)
        access.setSensitiveInformationHidden(false, privacy: privacy)
        #expect(!PrivacySettings(defaults: store).isPrivacyModeEnabled)
        #expect(StatusBarPresentation.amount(123, privateMode: privacy.isPrivacyModeEnabled) == "123")
    }

    @MainActor @Test func legacyNumberHidingMigratesOnceWithoutChangingOtherPreferences() {
        let store = TemporaryTestDefaults(domain: "sensitive-migration-test-\(UUID().uuidString)")!
        store.set(true, forKey: "isMenuBarAmountHidden")
        store.set(true, forKey: "allDataLocked")
        store.set(false, forKey: "hideAmountWhenPaused")
        let privacy = PrivacySettings(defaults: store)
        #expect(privacy.isPrivacyModeEnabled && !store.bool(forKey: "isMenuBarAmountHidden"))
        #expect(store.bool(forKey: "allDataLocked") && !store.bool(forKey: "hideAmountWhenPaused"))
        let access = SalaryAccessController(defaults: store) { _, done in done(true) }
        access.setSensitiveInformationHidden(false, privacy: privacy)
        #expect(!PrivacySettings(defaults: store).isPrivacyModeEnabled)
    }

    @Test func overdueUsesConfiguredHoursAndIconRemainsAdaptive() {
        #expect(!StatusBarPresentation.isOverdue(seconds: 8 * 3600, referenceMinutes: 480))
        #expect(StatusBarPresentation.isOverdue(seconds: 8 * 3600 + 1, referenceMinutes: 480))
        #expect(StatusBarPresentation.isOverdue(seconds: 7 * 3600, referenceMinutes: 360))
        #expect(!StatusBarPresentation.isOverdue(seconds: .nan, referenceMinutes: 480))
        #expect(!StatusBarPresentation.isOverdue(seconds: 3600, referenceMinutes: 0))
        #expect(CoffeeStatusIcon.make(active: true).isTemplate)
        #expect(CoffeeStatusIcon.make(active: false).isTemplate)
    }

    @MainActor @Test func caffeineOnlyAddsSteamWithoutMovingTheCup() throws {
        let off = CoffeeStatusIcon.make(active: false)
        let on = CoffeeStatusIcon.make(active: true)
        #expect(off.size == on.size)

        func pixels(_ image: NSImage, scale: Int, height: Int) throws -> Data {
            let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil,
                pixelsWide: 24 * scale, pixelsHigh: height * scale,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            let data = try #require(bitmap.bitmapData)
            data.initialize(repeating: 0, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            let transform = NSAffineTransform()
            transform.scale(by: CGFloat(scale)); transform.concat()
            image.draw(in: NSRect(x: 0, y: 0, width: 24, height: height),
                from: NSRect(x: 0, y: 0, width: 24, height: height), operation: .copy, fraction: 1)
            return Data(bytes: data, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
        }

        for scale in [1, 2, 4] {
            #expect(try pixels(off, scale: scale, height: 14) == pixels(on, scale: scale, height: 14))
            #expect(try pixels(off, scale: scale, height: 20) != pixels(on, scale: scale, height: 20))
        }
    }

    @MainActor @Test func loginRegistrationReportsApprovalAndFailureWithoutFalseEnabledState() {
        let defaults = TemporaryTestDefaults(domain: "launch-registration-test-\(UUID().uuidString)")!
        var state = SMAppService.Status.notRegistered
        let settings = LaunchAtLoginManager(readStatus: { state }, register: { state = .requiresApproval }, unregister: { state = .notRegistered }, defaults: defaults)
        #expect(!settings.isEnabled && !settings.startsCaffeine)
        settings.setEnabled(true)
        #expect(settings.isEnabled && settings.needsApproval && !settings.startsCaffeine)
        state = .enabled; settings.refreshStatus()
        #expect(settings.startsCaffeine)
        settings.setEnabled(false)
        #expect(!settings.isEnabled)
        let failed = LaunchAtLoginManager(readStatus: { .notRegistered }, register: { throw CocoaError(.fileWriteNoPermission) }, defaults: defaults)
        failed.setEnabled(true)
        #expect(!failed.isEnabled && !failed.errorMessage.isEmpty)
    }
}

@MainActor struct StatusItemClickTests {
    @Test func singleClickIsHandledOnPressWithoutAReleaseOrTimer() {
        #expect(StatusItemAction.triggeringEvents.contains(.leftMouseDown))
        #expect(!StatusItemAction.triggeringEvents.contains(.leftMouseUp))
        #expect(StatusItemAction.resolve(eventType: .leftMouseDown, modifiers: []) == .togglePanel)
        #expect(StatusItemAction.resolve(eventType: .leftMouseDown, modifiers: [.command]) == .togglePanel)
        #expect(StatusItemAction.resolve(eventType: nil, modifiers: []) == .togglePanel)
    }

    @Test func unmatchedModifierClickOpensThePanelAndTheContextMenuKeepsItsOwnAction() {
        #expect(StatusItemAction.resolve(eventType: .leftMouseDown, modifiers: [.option]) == .togglePanel)
        #expect(StatusItemAction.resolve(eventType: .leftMouseDown, modifiers: [.option, .shift]) == .togglePanel)
        #expect(StatusItemAction.triggeringEvents.contains(.rightMouseUp))
        #expect(StatusItemAction.resolve(eventType: .rightMouseUp, modifiers: [.option]) == .menu)
        #expect(StatusItemAction.resolve(eventType: .keyDown, modifiers: [.control, .option]) == .togglePanel)
    }
}
