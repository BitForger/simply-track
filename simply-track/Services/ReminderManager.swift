//
//  ReminderManager.swift
//  simply-track
//
//  Created by Noah on 10/2/26.
//

import Foundation
import UserNotifications

/// The part of `UNUserNotificationCenter` the reminders use, so tests can stand in for it.
nonisolated protocol ReminderNotificationCenter: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    /// Shows the iOS prompt the first time it's called.
    func requestAuthorization() async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePending(identifier: String)
    func pendingRequests() async -> [UNNotificationRequest]
    /// Replaces every registered category.
    func setCategories(_ categories: Set<UNNotificationCategory>)
}

nonisolated struct SystemNotificationCenter: ReminderNotificationCenter {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }

    func removePending(identifier: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    func pendingRequests() async -> [UNNotificationRequest] {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
    }

    func setCategories(_ categories: Set<UNNotificationCategory>) {
        UNUserNotificationCenter.current().setNotificationCategories(categories)
    }
}

/// Schedules the reminders in `ReminderSchedule`. It never changes the preference: `UserProfile.enableReminders` is
/// shared between devices, while permission to notify belongs to each one.
actor ReminderManager {
    enum ReminderUpdateStatus {
        case scheduled
        case disabled
        case denied
        /// iOS hasn't been asked yet, and this call wasn't allowed to ask.
        case notDetermined
        case error(Error)
    }

    /// Whether this device can deliver reminders.
    enum Permission {
        case allowed
        /// iOS hasn't been asked on this device.
        case notAsked
        case off
    }

    private let center: any ReminderNotificationCenter

    private let loadSchedule: @Sendable () -> ReminderSchedule

    init(
        center: any ReminderNotificationCenter = SystemNotificationCenter(),
        loadSchedule: @escaping @Sendable () -> ReminderSchedule = { .load() }
    ) {
        self.center = center
        self.loadSchedule = loadSchedule
    }

    /// Never shows a prompt.
    func permission() async -> Permission {
        switch await center.authorizationStatus() {
        case .notDetermined: .notAsked
        case .denied: .off
        default: .allowed
        }
    }

    /// Pass `promptIfNeeded: false` anywhere the user didn't just ask for a reminder.
    func updateReminderSchedule(enabled: Bool, promptIfNeeded: Bool = true) async -> ReminderUpdateStatus {
        guard enabled else {
            removeAll()
            return .disabled
        }

        switch await permission() {
        case .allowed:
            break
        case .off:
            return .denied
        case .notAsked:
            guard promptIfNeeded else { return .notDetermined }
            do {
                guard try await center.requestAuthorization() else { return .denied }
            } catch {
                return .error(error)
            }
        }

        for meal in ReminderMeal.allCases {
            center.removePending(identifier: meal.notificationIdentifier)
            // Read for each meal: the schedule can change while an earlier one is being added.
            let schedule = loadSchedule()
            guard schedule.isOn(meal) else { continue }
            do {
                try await center.add(Self.request(for: meal, minutes: schedule.minutes(for: meal)))
            } catch {
                // All or nothing, so a failed setup leaves no reminder behind.
                removeAll()
                return .error(error)
            }
        }
        return .scheduled
    }

    private static func request(for meal: ReminderMeal, minutes: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = meal.notificationTitle
        content.body = "A quick log keeps today's number right."
        content.sound = .default

        let components = DateComponents(hour: minutes / 60, minute: minutes % 60)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        return UNNotificationRequest(identifier: meal.notificationIdentifier, content: content, trigger: trigger)
    }

    private func removeAll() {
        for meal in ReminderMeal.allCases {
            center.removePending(identifier: meal.notificationIdentifier)
        }
    }
}
