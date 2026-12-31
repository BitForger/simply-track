import Foundation

/// A daily drink target in millilitres and what it's made of.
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
    /// 85% of turnover comes from drinks and food; 20% of that is assumed to be food.
    static let drinksShare = 0.85 * 0.80

    private static let baseClimate = WaterClimate.mild

    /// Water turnover in mL a day, from Yamada et al. 2022, Science, eq. 1. The athlete, altitude and
    /// development-index terms are left at 0.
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

    /// Today's weather, when the profile asks for it, stands in for the typical climate.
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
            // The activity level is already in the base, so only energy beyond it adds water (1 mL a kcal).
            let usualCalories = profile.estimatedBMR() * max(0, profile.activityMultiplier - 1.1)
            rawActivity = max(0, activeCaloriesToday - usualCalories) * sweat
        }

        // Activity gives way first when the two together pass the cap.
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

    /// The person's own target for what they typed in the current unit, kept inside `customRange`.
    /// Nil when the input holds no digits.
    static func customTarget(fromInput input: String, units: BodyUnits) -> Double? {
        guard let value = Double(TargetInput.sanitize(input)) else { return nil }
        return clampedCustomTarget(WaterVolume.milliliters(fromDisplayValue: value, units: units))
    }

    static func clampedCustomTarget(_ milliliters: Double) -> Double {
        min(max(milliliters, customRange.lowerBound), customRange.upperBound)
    }

    /// Two devices sharing iCloud and Apple Health can each import the same drink. It counts once, newest first.
    static func unique(_ entries: [WaterEntry]) -> [WaterEntry] {
        Array(Dictionary(entries.map { ($0.id, $0) }) { $1.updatedAt > $0.updatedAt ? $1 : $0 }.values)
    }

    static func dailyTotal(from entries: [WaterEntry], on day: Date, calendar: Calendar = .current) -> Double {
        self.entries(entries, on: day, calendar: calendar).reduce(0) { $0 + $1.milliliters }
    }

    /// The day's drinks, newest first.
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
    /// The target's parts as shown. Each is a difference of rounded running totals, so in fluid ounces
    /// they still add up to the total on screen.
    static func displayParts(of target: WaterTarget, units: BodyUnits) -> (base: Int, heat: Int, activity: Int) {
        let base = displayValue(milliliters: target.base, units: units)
        let withHeat = displayValue(milliliters: target.base + target.heat, units: units)
        let all = displayValue(milliliters: target.base + target.heat + target.activity, units: units)
        return (base, withHeat - base, all - withHeat)
    }
}
