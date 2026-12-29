import Foundation

/// How water is shown. Display only: entries and targets are always stored in millilitres.
nonisolated enum WaterVolume {
    static let millilitersPerFluidOunce = 29.5735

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

    static func numberText(milliliters: Double, units: BodyUnits, locale: Locale = .current) -> String {
        displayValue(milliliters: milliliters, units: units).formatted(.number.locale(locale))
    }

    static func text(milliliters: Double, units: BodyUnits, locale: Locale = .current) -> String {
        "\(numberText(milliliters: milliliters, units: units, locale: locale)) \(unit(units))"
    }

    static func spokenText(milliliters: Double, units: BodyUnits, locale: Locale = .current) -> String {
        let number = numberText(milliliters: milliliters, units: units, locale: locale)
        switch units {
        case .metric: return "\(number) milliliters"
        case .us: return "\(number) fluid ounces"
        }
    }

    static func quickAmounts(_ units: BodyUnits) -> [Double] {
        switch units {
        case .metric: return [250, 500]
        case .us: return [8, 16].map { milliliters(fromDisplayValue: $0, units: .us) }
        }
    }
}
