import Foundation

/// The day this device started using Pasa. Days before it are left quiet in the first week.
/// Device-local, and only written by first-launch setup, so existing users have none.
enum FirstUseDay {
    static let defaultsKey = "firstUseDay"

    static func record(_ now: Date = .now, defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        guard defaults.object(forKey: defaultsKey) == nil else { return }
        defaults.set(calendar.startOfDay(for: now).timeIntervalSince1970, forKey: defaultsKey)
    }

    /// The first tracked day of this week (Sunday = 0). 0 when there is no first day or it was before this week.
    static func trackedIndex(
        firstUseDay: TimeInterval,
        now: Date = .now,
        calendar: Calendar = .gregorianSundayStart
    ) -> Int {
        guard firstUseDay > 0 else { return 0 }
        let weekStart = calendar.startOfWeekSunday(for: now)
        let firstDay = calendar.startOfDay(for: Date(timeIntervalSince1970: firstUseDay))
        let offset = calendar.dateComponents([.day], from: weekStart, to: firstDay).day ?? 0
        let todayIndex = calendar.component(.weekday, from: now) - 1
        return min(max(offset, 0), todayIndex)
    }
}
