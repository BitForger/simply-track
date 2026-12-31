import Foundation

enum SyncStatusFormatter {
    static func homeValue(
        for phase: HealthSyncPhase,
        now: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        switch phase {
        case .off: return "Off"
        case .needsAccess: return "Needs access"
        case .syncing: return "Syncing…"
        case .neverSynced: return "Not yet"
        case .failed: return "Couldn't sync"
        case .synced(let date):
            if calendar.isDate(date, inSameDayAs: now) {
                return time(date, calendar: calendar, locale: locale)
            }
            if isYesterday(date, now: now, calendar: calendar) {
                return "Yesterday"
            }
            return shortDate(date, calendar: calendar, locale: locale)
        }
    }

    static func lastSyncedText(
        _ date: Date?,
        now: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        guard let date else { return "Never" }
        let clock = time(date, calendar: calendar, locale: locale)
        if calendar.isDate(date, inSameDayAs: now) { return "Today, \(clock)" }
        if isYesterday(date, now: now, calendar: calendar) { return "Yesterday, \(clock)" }
        return "\(shortDate(date, calendar: calendar, locale: locale)), \(clock)"
    }

    private static func isYesterday(_ date: Date, now: Date, calendar: Calendar) -> Bool {
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now) else { return false }
        return calendar.isDate(date, inSameDayAs: yesterday)
    }

    private static func time(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = locale
        return date.formatted(style)
    }

    private static func shortDate(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        style.locale = locale
        return date.formatted(style)
    }
}
