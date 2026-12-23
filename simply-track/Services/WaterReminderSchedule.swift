import Foundation

/// When water reminders may arrive. Kept in UserDefaults, so each device has its own.
nonisolated struct WaterReminderSchedule: Codable, Equatable, Sendable {
    static let defaultsKey = "waterReminderSchedule"
    static let maxPerDayChoices = 2...6
    static let minimumSpan = 2 * 60
    private static let lastMinute = 24 * 60 - 1

    var isOn = false
    /// Minutes after midnight.
    private(set) var startMinutes = 9 * 60
    private(set) var endMinutes = 20 * 60
    private(set) var maxPerDay = 4

    init() {}

    /// The default schedule when there is no data or it can't be read.
    init(data: Data?) {
        self = data.flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self()
        clamp()
    }

    var data: Data? { try? JSONEncoder().encode(self) }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        Self(data: defaults.data(forKey: defaultsKey))
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(data, forKey: Self.defaultsKey)
    }

    /// A late start pushes the end later.
    mutating func setStart(_ minutes: Int) {
        startMinutes = minutes
        clamp()
    }

    /// An end too close to the start stops two hours after it.
    mutating func setEnd(_ minutes: Int) {
        endMinutes = minutes
        clamp()
    }

    mutating func setMaxPerDay(_ count: Int) {
        maxPerDay = count
        clamp()
    }

    private mutating func clamp() {
        startMinutes = min(max(startMinutes, 0), Self.lastMinute - Self.minimumSpan)
        endMinutes = min(max(endMinutes, startMinutes + Self.minimumSpan), Self.lastMinute)
        maxPerDay = min(max(maxPerDay, Self.maxPerDayChoices.lowerBound), Self.maxPerDayChoices.upperBound)
    }

    /// `maxPerDay` times spaced evenly inside the window, in minutes after midnight, to the nearest 5.
    var checkpoints: [Int] {
        let span = Double(endMinutes - startMinutes)
        return (1...maxPerDay).map { index in
            let minutes = Double(startMinutes) + span * Double(index) / Double(maxPerDay + 1)
            return Int((minutes / 5).rounded()) * 5
        }
    }

    /// A time on a fixed winter day, so a daylight saving change can't shift it.
    static func time(minutes: Int, calendar: Calendar = .current) -> Date {
        let day = Date(timeIntervalSinceReferenceDate: 0)
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }

    static func minutes(of time: Date, calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
}
