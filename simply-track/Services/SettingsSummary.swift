import Foundation

/// The values shown at the trailing edge of the Settings root rows.
enum SettingsSummary {
    /// "30 · 175 cm · 75 kg"
    static func profileValue(age: Int, heightCm: Double, weightKg: Double, locale: Locale = .current) -> String {
        let height = Int(heightCm.rounded()).formatted(.number.locale(locale))
        let weight = Int(weightKg.rounded()).formatted(.number.locale(locale))
        return "\(age.formatted(.number.locale(locale))) · \(height) cm · \(weight) kg"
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
