import Foundation

/// The values shown at the trailing edge of the Settings root rows.
enum SettingsSummary {
    /// "30 · 175 cm · 75 kg" or "30 · 5 ft 9 in · 165 lb"
    static func profileValue(
        age: Int,
        heightCm: Double,
        weightKg: Double,
        units: BodyUnits = .metric,
        locale: Locale = .current
    ) -> String {
        let height = units.heightText(centimeters: heightCm)
        let weight = units.weightText(kilograms: weightKg)
        return "\(age.formatted(.number.locale(locale))) · \(height) · \(weight)"
    }

    /// "2,300 a day"
    static func targetsValue(daily: Double, locale: Locale = .current) -> String {
        "\(Int(daily.rounded()).formatted(.number.locale(locale))) a day"
    }

    /// "Health on" or "Health off"
    static func privacyValue(useHealthSync: Bool) -> String {
        useHealthSync ? "Health on" : "Health off"
    }
}
