//
//  ReminderManager.swift
//  simply-track
//
//  Created by Noah on 10/2/26.
//

import Foundation
import UserNotifications

actor ReminderManager {
    enum ReminderUpdateStatus {
        case scheduled
        case disabled
        case denied
        /// iOS hasn't been asked yet, and this call wasn't allowed to ask.
        case notDetermined
        case error(Error)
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

    /// Pass `promptIfNeeded: false` anywhere the user didn't just ask for a reminder.
    func updateReminderSchedule(enabled: Bool, promptIfNeeded: Bool = true) async -> ReminderUpdateStatus {
        guard enabled else {
            disableReminder()
            return .disabled
        }

        let center = UNUserNotificationCenter.current()
        if !promptIfNeeded, await center.notificationSettings().authorizationStatus == .notDetermined {
            return .notDetermined
        }

        let granted: Bool
        do {
            granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return .error(error)
        }

        guard granted else { return .denied }

        let content = UNMutableNotificationContent()
        content.title = "Log today's meals"
        content.body = "A quick log keeps today's number right."
        content.sound = .default

        var components = DateComponents()
        components.hour = Self.reminderHour
        components.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: reminderIdentifier, content: content, trigger: trigger)

        center.removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])
        do {
            try await center.add(request)
            return .scheduled
        } catch {
            return .error(error)
        }
    }

    private func disableReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])
    }
}
