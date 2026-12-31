import Foundation
import SwiftData
import UserNotifications

nonisolated final class WaterNotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = WaterNotificationDelegate()

    @MainActor private var persistence: AppPersistence?

    nonisolated deinit {}

    @MainActor func install(persistence: AppPersistence) {
        self.persistence = persistence
        UNUserNotificationCenter.current().delegate = self
    }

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
