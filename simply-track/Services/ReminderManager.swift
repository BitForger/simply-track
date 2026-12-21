//
//  ReminderManager.swift
//  simply-track
//
//  Created by Noah on 10/2/26.
//

import Foundation
import UserNotifications

/// The part of `UNUserNotificationCenter` the reminder uses, so tests can stand in for it.
nonisolated protocol ReminderNotificationCenter: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    /// Shows the iOS prompt the first time it's called.
    func requestAuthorization() async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePending(identifier: String)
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
}

/// Schedules the evening reminder. It never changes the preference: `UserProfile.enableReminders` is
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

    /// Whether this device can deliver the reminder.
    enum Permission {
        case allowed
        /// iOS hasn't been asked on this device.
        case notAsked
        case off
    }

    static let reminderHour = 20

    /// "20:00" or "8:00 PM", as the locale writes it.
    nonisolated static func reminderTimeText(locale: Locale = .current, calendar: Calendar = .current) -> String {
        let time = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: .now) ?? .now
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return time.formatted(style)
    }

    private let reminderIdentifier = "daily-calorie-log-reminder"
    private let center: any ReminderNotificationCenter

    init(center: any ReminderNotificationCenter = SystemNotificationCenter()) {
        self.center = center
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
            disableReminder()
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

        let content = UNMutableNotificationContent()
        content.title = "Log today's meals"
        content.body = "A quick log keeps today's number right."
        content.sound = .default

        var components = DateComponents()
        components.hour = Self.reminderHour
        components.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: reminderIdentifier, content: content, trigger: trigger)

        center.removePending(identifier: reminderIdentifier)
        do {
            try await center.add(request)
            return .scheduled
        } catch {
            return .error(error)
        }
    }

    private func disableReminder() {
        center.removePending(identifier: reminderIdentifier)
    }
}
