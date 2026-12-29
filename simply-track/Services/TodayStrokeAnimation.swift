import Foundation

enum TodayStrokeAnimation: Equatable {
    case none
    case grow
    /// Reduce Motion: skip the movement and cross-fade from the old stroke to the new one.
    case crossfade

    static func plan(
        lastShown: Double?,
        lastShownDay: Date?,
        current: Double,
        today: Date,
        reduceMotion: Bool,
        calendar: Calendar = .current
    ) -> TodayStrokeAnimation {
        guard let lastShown, let lastShownDay else { return .none }
        guard calendar.isDate(lastShownDay, inSameDayAs: today) else { return .none }
        guard abs(current - lastShown) >= 1 else { return .none }
        return reduceMotion ? .crossfade : .grow
    }
}
