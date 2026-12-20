import Foundation

/// How Home's bowl should move today's stroke to a new total.
enum TodayStrokeAnimation: Equatable {
    /// Set the value with no animation.
    case none
    /// Grow or shrink the stroke from the old height to the new one.
    case grow
    /// Reduce Motion: skip the movement and cross-fade from the old stroke to the new one.
    case crossfade

    /// - Parameters:
    ///   - lastShown: the total the bowl last drew for today, or nil before the first draw.
    ///   - lastShownDay: the day `lastShown` belongs to.
    ///   - current: today's real total.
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
