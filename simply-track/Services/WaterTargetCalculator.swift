import Foundation

struct WaterTarget: Equatable {
    var base: Double
    var heat: Double
    var activity: Double
    var isCustom: Bool
    var total: Double
}

struct WaterTargetCalculator {
    static let customRange: ClosedRange<Double> = 1_000...5_000
    static let minimumBase = 1_000.0
    static let additionCap = 1_500.0
    static let drinksShare = 0.85 * 0.80

    private static let baseClimate = WaterClimate.mild

    static func waterTurnover(
        activityMultiplier: Double,
        weightKg: Double,
        sex: BiologicalSex,
        age: Int,
        temperatureC: Double,
        humidityPercent: Double
    ) -> Double {
        let years = Double(age)
        var turnover = 1_076 * activityMultiplier
        turnover += 14.34 * weightKg
        turnover += sex == .male ? 374.9 : 0
        turnover += 5.823 * humidityPercent
        turnover += -0.3529 * years * years + 24.78 * years
        turnover += 1.865 * temperatureC * temperatureC - 19.66 * temperatureC
        return turnover - 713.1
    }

    static func target(for profile: UserProfile, activeCaloriesToday: Double, weather: DayWeather?) -> WaterTarget {
        func drinks(temperatureC: Double, humidityPercent: Double) -> Double {
            drinksShare * waterTurnover(
                activityMultiplier: profile.activityMultiplier,
                weightKg: profile.weightKg,
                sex: profile.biologicalSex,
                age: profile.age,
                temperatureC: temperatureC,
                humidityPercent: humidityPercent
            )
        }

        let mildDrinks = drinks(
            temperatureC: baseClimate.temperatureC,
            humidityPercent: baseClimate.humidityPercent
        )
        let used = profile.adjustsWaterForWeather ? weather : nil
        let dayDrinks = drinks(
            temperatureC: used.map { min(max($0.highTemperatureC, 0), 45) } ?? profile.waterClimate.temperatureC,
            humidityPercent: used.map { min(max($0.humidityPercent, 0), 100) } ?? profile.waterClimate.humidityPercent
        )
        let sweat = profile.sweatLevel.factor
        let base = max(minimumBase, roundedToStep(mildDrinks))
        let rawHeat = max(0, dayDrinks - mildDrinks) * sweat

        var rawActivity = 0.0
        if profile.adjustsWaterForActivity {
            let usualCalories = profile.estimatedBMR() * max(0, profile.activityMultiplier - 1.1)
            rawActivity = max(0, activeCaloriesToday - usualCalories) * sweat
        }

        let heat = min(additionCap, roundedToStep(rawHeat))
        let activity = min(additionCap - heat, roundedToStep(rawActivity))
        let custom = profile.customWaterTargetMl

        return WaterTarget(
            base: base,
            heat: heat,
            activity: activity,
            isCustom: custom != nil,
            total: custom ?? base + heat + activity
        )
    }

    static func customTarget(fromInput input: String, units: BodyUnits) -> Double? {
        milliliters(fromInput: input, units: units).map(clampedCustomTarget)
    }

    static func typedCustomTarget(_ input: String, units: BodyUnits) -> Double? {
        guard let value = milliliters(fromInput: input, units: units), value >= customRange.lowerBound else { return nil }
        return clampedCustomTarget(value)
    }

    private static func milliliters(fromInput input: String, units: BodyUnits) -> Double? {
        Double(TargetInput.sanitize(input)).map { WaterVolume.milliliters(fromDisplayValue: $0, units: units) }
    }

    static func clampedCustomTarget(_ milliliters: Double) -> Double {
        min(max(milliliters, customRange.lowerBound), customRange.upperBound)
    }

    static func unique(_ entries: [WaterEntry]) -> [WaterEntry] {
        Array(Dictionary(entries.map { ($0.id, $0) }) { $1.updatedAt > $0.updatedAt ? $1 : $0 }.values)
    }

    static func dailyTotal(from entries: [WaterEntry], on day: Date, calendar: Calendar = .current) -> Double {
        self.entries(entries, on: day, calendar: calendar).reduce(0) { $0 + $1.milliliters }
    }

    static func entries(_ entries: [WaterEntry], on day: Date, calendar: Calendar = .current) -> [WaterEntry] {
        unique(entries)
            .filter { calendar.isDate($0.consumedAt, inSameDayAs: day) }
            .sorted { $0.consumedAt > $1.consumedAt }
    }

    private static func roundedToStep(_ milliliters: Double) -> Double {
        (milliliters / 50).rounded() * 50
    }
}

extension WaterVolume {
    static func displayParts(of target: WaterTarget, units: BodyUnits) -> (base: Int, heat: Int, activity: Int) {
        let base = displayValue(milliliters: target.base, units: units)
        let withHeat = displayValue(milliliters: target.base + target.heat, units: units)
        let all = displayValue(milliliters: target.base + target.heat + target.activity, units: units)
        return (base, withHeat - base, all - withHeat)
    }
}
