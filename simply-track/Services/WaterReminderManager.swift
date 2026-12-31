import Foundation
import UserNotifications

/// What the water reminders are planned from.
nonisolated struct WaterReminderInput: Sendable {
    var schedule: WaterReminderSchedule
    var now: Date
    var drinks: [WaterDrink]
    var target: Double
    var units: BodyUnits
    var calendar: Calendar = .current
}

/// The "Log 250 mL" buttons on a water reminder. Each carries its millilitres in the identifier, so
/// changing units later can't log a different amount.
nonisolated enum WaterReminderAction {
    static let categoryIdentifier = "water-reminder"
    private static let prefix = "water-log:"

    static func identifier(milliliters: Double) -> String {
        "\(prefix)\(milliliters)"
    }

    static func milliliters(fromIdentifier identifier: String) -> Double? {
        guard identifier.hasPrefix(prefix),
              let value = Double(identifier.dropFirst(prefix.count)),
              value.isFinite, value > 0 else { return nil }
        return value
    }

    static func category(units: BodyUnits) -> UNNotificationCategory {
        let actions = WaterVolume.quickAmounts(units).map { amount in
            UNNotificationAction(
                identifier: identifier(milliliters: amount),
                title: "Log \(WaterVolume.text(milliliters: amount, units: units))",
                options: []
            )
        }
        return UNNotificationCategory(identifier: categoryIdentifier, actions: actions, intentIdentifiers: [])
    }
}

/// Keeps the pending water notifications matching the plan. It never touches meal reminders.
actor WaterReminderManager {
    enum Status {
        case scheduled
        case disabled
        case denied
        /// iOS hasn't been asked yet, and this call wasn't allowed to ask.
        case notDetermined
        /// A newer update arrived before this one started.
        case superseded
        case error(Error)
    }

    /// Updates are only ordered within one instance, so the app uses this one.
    static let shared = WaterReminderManager()

    private let center: any ReminderNotificationCenter
    private var newest = 0
    private var last: Task<Status, Never>?

    init(center: any ReminderNotificationCenter = SystemNotificationCenter()) {
        self.center = center
    }

    /// Pass nil when water isn't tracked. Updates run one at a time, and only the newest of those
    /// waiting is applied. One that may prompt is never skipped.
    @discardableResult
    func update(_ input: WaterReminderInput?, promptIfNeeded: Bool = false) async -> Status {
        newest += 1
        let turn = newest
        let previous = last
        let task = Task { () -> Status in
            _ = await previous?.value
            guard turn == newest || promptIfNeeded else { return .superseded }
            return await apply(input, promptIfNeeded: promptIfNeeded)
        }
        last = task
        return await task.value
    }

    private func apply(_ input: WaterReminderInput?, promptIfNeeded: Bool) async -> Status {
        guard let input, input.schedule.isOn else {
            await removeAll()
            return .disabled
        }

        switch await center.authorizationStatus() {
        case .notDetermined:
            guard promptIfNeeded else {
                await removeAll()
                return .notDetermined
            }
            do {
                guard try await center.requestAuthorization() else {
                    await removeAll()
                    return .denied
                }
            } catch {
                return .error(error)
            }
        case .denied:
            await removeAll()
            return .denied
        default:
            break
        }

        center.setCategories([WaterReminderAction.category(units: input.units)])

        let plan = WaterReminderPlanner.plan(
            schedule: input.schedule,
            now: input.now,
            drinks: input.drinks,
            target: input.target,
            units: input.units,
            calendar: input.calendar
        )
        let pending = await pendingWaterRequests()
        let planned = Set(plan.map(\.identifier))
        for request in pending where !planned.contains(request.identifier) {
            center.removePending(identifier: request.identifier)
        }

        for reminder in plan {
            let isUnchanged = pending.contains { Self.request($0, matches: reminder) }
            guard !isUnchanged else { continue }
            do {
                try await center.add(Self.request(for: reminder))
            } catch {
                await removeAll()
                return .error(error)
            }
        }
        return .scheduled
    }

    private static func request(for reminder: PlannedWaterReminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.categoryIdentifier = WaterReminderAction.categoryIdentifier

        let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.dateComponents, repeats: false)
        return UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger)
    }

    private static func request(_ request: UNNotificationRequest, matches reminder: PlannedWaterReminder) -> Bool {
        guard request.identifier == reminder.identifier,
              request.content.body == reminder.body,
              let trigger = request.trigger as? UNCalendarNotificationTrigger else { return false }
        return trigger.dateComponents.hour == reminder.dateComponents.hour
            && trigger.dateComponents.minute == reminder.dateComponents.minute
    }

    private func pendingWaterRequests() async -> [UNNotificationRequest] {
        await center.pendingRequests().filter { $0.identifier.hasPrefix(WaterReminderPlanner.identifierPrefix) }
    }

    private func removeAll() async {
        for request in await pendingWaterRequests() {
            center.removePending(identifier: request.identifier)
        }
    }
}
