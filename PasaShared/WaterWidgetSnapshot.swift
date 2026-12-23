import Foundation

/// What the app last told the widgets. Volumes are millilitres.
nonisolated struct WaterWidgetSnapshot: Codable, Equatable {
    var isEnabled: Bool
    /// Start of the day `totalMl` and `targetMl` belong to.
    var day: Date
    var totalMl: Double
    var targetMl: Double
    /// The target without that day's activity, for the days after.
    var baseTargetMl: Double
    var quickAmounts: [Double]
    var usesUSUnits: Bool
    /// Entries already counted in `totalMl`, so a log still in the inbox isn't counted twice.
    var importedIDs: [UUID]

    var units: BodyUnits { usesUSUnits ? .us : .metric }

    func displayTotal(pending: [WaterInbox.Log], now: Date, calendar: Calendar = .current) -> Double {
        let counted = Set(importedIDs)
        let stored = calendar.isDate(day, inSameDayAs: now) ? totalMl : 0
        return pending
            .filter { calendar.isDate($0.date, inSameDayAs: now) && !counted.contains($0.id) }
            .reduce(stored) { $0 + $1.milliliters }
    }

    func displayTarget(now: Date, calendar: Calendar = .current) -> Double {
        calendar.isDate(day, inSameDayAs: now) ? targetMl : baseTargetMl
    }
}
