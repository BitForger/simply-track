import Foundation

nonisolated enum ReminderMeal: String, CaseIterable, Codable, Identifiable, Sendable {
    case breakfast, lunch, dinner, evening

    var id: Self { self }

    var title: String {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .evening: "Evening"
        }
    }

    var notificationTitle: String {
        switch self {
        case .breakfast: "Log your breakfast"
        case .lunch: "Log your lunch"
        case .dinner: "Log your dinner"
        case .evening: "Log today's meals"
        }
    }

    /// Evening keeps the identifier of the single reminder in earlier builds, so updating replaces it.
    var notificationIdentifier: String {
        self == .evening ? "daily-calorie-log-reminder" : "daily-calorie-log-reminder-\(rawValue)"
    }

    /// Minutes after midnight.
    var defaultMinutes: Int {
        switch self {
        case .breakfast: 8 * 60
        case .lunch: 12 * 60 + 30
        case .dinner: 18 * 60 + 30
        case .evening: 20 * 60
        }
    }
}

/// Which meals get a reminder, and when. Kept in UserDefaults, so each device has its own.
/// `UserProfile.enableReminders` is the switch over all of them.
nonisolated struct ReminderSchedule: Codable, Equatable, Sendable {
    static let defaultsKey = "reminderSchedule"

    private var enabled: Set<ReminderMeal> = [.evening]
    private var customMinutes: [ReminderMeal: Int] = [:]

    init() {}

    /// The default schedule when there is no data or it can't be read.
    init(data: Data?) {
        self = data.flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self()
    }

    var data: Data? { try? JSONEncoder().encode(self) }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        Self(data: defaults.data(forKey: defaultsKey))
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(data, forKey: Self.defaultsKey)
    }

    var enabledMeals: [ReminderMeal] {
        ReminderMeal.allCases.filter(enabled.contains)
    }

    func isOn(_ meal: ReminderMeal) -> Bool { enabled.contains(meal) }

    mutating func setOn(_ isOn: Bool, for meal: ReminderMeal) {
        if isOn {
            enabled.insert(meal)
        } else {
            enabled.remove(meal)
        }
    }

    /// Turning reminders on with every meal off would do nothing, so Evening comes back.
    mutating func ensureOneIsOn() {
        if enabled.isEmpty { enabled = [.evening] }
    }

    func minutes(for meal: ReminderMeal) -> Int {
        customMinutes[meal] ?? meal.defaultMinutes
    }

    /// The meal's time on a fixed winter day, so a daylight saving change can't shift it.
    func time(for meal: ReminderMeal, calendar: Calendar = .current) -> Date {
        let day = Date(timeIntervalSinceReferenceDate: 0)
        let minutes = minutes(for: meal)
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }

    mutating func setTime(_ time: Date, for meal: ReminderMeal, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        customMinutes[meal] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// "20:00" or "12:30 PM and 8:00 PM", in time order, as the locale writes it.
    func timesText(locale: Locale = .current, calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return enabledMeals
            .map { time(for: $0, calendar: calendar) }
            .sorted()
            .map { $0.formatted(style) }
            .formatted(.list(type: .and).locale(locale))
    }
}
