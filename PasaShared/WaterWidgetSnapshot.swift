import Foundation

nonisolated struct WaterWidgetSnapshot: Codable, Equatable {
    var isEnabled: Bool
    var day: Date
    var totalMl: Double
    var targetMl: Double
    var baseTargetMl: Double
    var quickAmounts: [Double]
    var usesUSUnits: Bool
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
