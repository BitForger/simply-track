import Foundation

/// How water is shown. Display only: entries and targets are always stored in millilitres.
nonisolated enum WaterVolume {
    static let millilitersPerFluidOunce = 29.5735

    /// The whole number shown for a stored volume.
    static func displayValue(milliliters: Double, units: BodyUnits) -> Int {
        switch units {
        case .metric: return Int(milliliters.rounded())
        case .us: return Int((milliliters / millilitersPerFluidOunce).rounded())
        }
    }

    static func milliliters(fromDisplayValue value: Double, units: BodyUnits) -> Double {
        switch units {
        case .metric: return value
        case .us: return value * millilitersPerFluidOunce
        }
    }

    static func unit(_ units: BodyUnits) -> String {
        switch units {
        case .metric: return "mL"
        case .us: return "fl oz"
        }
    }

    /// "1,250" or "42"
    static func numberText(milliliters: Double, units: BodyUnits, locale: Locale = .current) -> String {
        displayValue(milliliters: milliliters, units: units).formatted(.number.locale(locale))
    }

    /// "1,250 mL" or "42 fl oz"
    static func text(milliliters: Double, units: BodyUnits, locale: Locale = .current) -> String {
        "\(numberText(milliliters: milliliters, units: units, locale: locale)) \(unit(units))"
    }

    /// The unit written out, for VoiceOver.
    static func spokenText(milliliters: Double, units: BodyUnits, locale: Locale = .current) -> String {
        let number = numberText(milliliters: milliliters, units: units, locale: locale)
        switch units {
        case .metric: return "\(number) milliliters"
        case .us: return "\(number) fluid ounces"
        }
    }

    /// The one-tap amounts, in millilitres.
    static func quickAmounts(_ units: BodyUnits) -> [Double] {
        switch units {
        case .metric: return [250, 500]
        case .us: return [8, 16].map { milliliters(fromDisplayValue: $0, units: .us) }
        }
    }

    /// The target's parts as shown. Each is a difference of rounded running totals, so in fluid ounces
    /// they still add up to the total on screen.
    static func displayParts(of target: WaterTarget, units: BodyUnits) -> (base: Int, heat: Int, activity: Int) {
        let base = displayValue(milliliters: target.base, units: units)
        let withHeat = displayValue(milliliters: target.base + target.heat, units: units)
        let all = displayValue(milliliters: target.base + target.heat + target.activity, units: units)
        return (base, withHeat - base, all - withHeat)
    }
}
