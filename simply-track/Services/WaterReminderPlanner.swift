import Foundation

/// One logged drink, as the planner needs it.
nonisolated struct WaterDrink: Equatable, Sendable {
    var milliliters: Double
    var date: Date
}

/// A water notification that should be pending.
nonisolated struct PlannedWaterReminder: Equatable, Sendable {
    var identifier: String
    var fireDate: Date
    var dateComponents: DateComponents
    var title: String
    var body: String
}

/// Decides which water reminders to have pending. iOS can't check progress when a notification fires,
/// so the app plans again after every change.
nonisolated enum WaterReminderPlanner {
    static let identifierPrefix = "water-reminder-"
    static let title = "A glass of water would help"
    /// How far behind pace someone has to be before today's reminder is kept.
    static let slack = 250.0
    static let daysAhead = 2
    /// After this much within an hour, reminders wait an hour.
    static let hourlyLimit = 1_000.0

    static func plan(
        schedule: WaterReminderSchedule,
        now: Date,
        drinks: [WaterDrink],
        target: Double,
        units: BodyUnits,
        calendar: Calendar = .current
    ) -> [PlannedWaterReminder] {
        guard schedule.isOn, target > 0 else { return [] }

        let today = calendar.startOfDay(for: now)
        let todaysDrinks = drinks.filter { calendar.isDate($0.date, inSameDayAs: now) }
        let total = todaysDrinks.reduce(0) { $0 + $1.milliliters }
        let pauseEnd = pauseEnd(after: todaysDrinks)
        let span = Double(schedule.endMinutes - schedule.startMinutes)

        var reminders: [PlannedWaterReminder] = []
        for offset in 0...daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            var previous: Date?
            for (index, minutes) in schedule.checkpoints.enumerated() {
                // A time skipped by daylight saving moves later, where it can land on the next one.
                guard let fireDate = calendar.date(
                    bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day
                ), fireDate != previous else { continue }
                previous = fireDate
                guard fireDate > now, pauseEnd.map({ fireDate >= $0 }) ?? true else { continue }

                var body = "A glass now keeps you on pace."
                if offset == 0 {
                    let expected = target * Double(minutes - schedule.startMinutes) / span
                    guard total < target, total < expected - slack else { continue }
                    body = "About \(amountText(expected - total, units: units)) keeps you on pace."
                }

                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let stamp = String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
                reminders.append(PlannedWaterReminder(
                    identifier: "\(identifierPrefix)\(stamp)-\(index)",
                    fireDate: fireDate,
                    dateComponents: parts,
                    title: title,
                    body: body
                ))
            }
        }
        return reminders
    }

    /// Rounded, and never more than 500 mL (16 fl oz): Pasa doesn't tell anyone to catch up fast.
    static func amountText(_ milliliters: Double, units: BodyUnits) -> String {
        let shown: Double
        switch units {
        case .metric:
            shown = min((milliliters / 50).rounded() * 50, 500)
        case .us:
            let ounces = min((milliliters / WaterVolume.millilitersPerFluidOunce / 2).rounded() * 2, 16)
            shown = WaterVolume.milliliters(fromDisplayValue: ounces, units: units)
        }
        return WaterVolume.text(milliliters: shown, units: units)
    }

    /// An hour after the latest drink that brought an hour's total to the limit. Nil if none did.
    private static func pauseEnd(after drinks: [WaterDrink]) -> Date? {
        drinks
            .filter { last in
                let hour = drinks.filter {
                    $0.date <= last.date && last.date.timeIntervalSince($0.date) <= 3_600
                }
                return hour.reduce(0) { $0 + $1.milliliters } >= hourlyLimit
            }
            .map { $0.date.addingTimeInterval(3_600) }
            .max()
    }
}
