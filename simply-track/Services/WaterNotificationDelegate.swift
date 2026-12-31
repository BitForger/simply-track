import Foundation
import SwiftData
import UserNotifications

/// Handles the buttons on water reminders. It must be in place before launch finishes, so a tap that
/// starts the app in the background isn't lost.
nonisolated final class WaterNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = WaterNotificationDelegate()

    /// Read at the time of a tap, because turning on iCloud replaces the container.
    @MainActor private var persistence: AppPersistence?

    nonisolated deinit {}

    @MainActor func install(persistence: AppPersistence) {
        self.persistence = persistence
        UNUserNotificationCenter.current().delegate = self
    }

    /// Nothing is shown while the app is open, which is what happens without a delegate.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let action = response.actionIdentifier
        nonisolated(unsafe) let done = completionHandler
        Task { @MainActor in
            if let context = persistence?.container.mainContext {
                await WaterReminderRefresh.handleAction(action, context: context)
            }
            done()
        }
    }
}
