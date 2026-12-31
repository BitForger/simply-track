import Foundation

enum SettingsSummary {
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

    static func targetsValue(daily: Double, locale: Locale = .current) -> String {
        "\(Int(daily.rounded()).formatted(.number.locale(locale))) a day"
    }

    static func waterValue(
        tracksWater: Bool,
        targetMl: Double,
        units: BodyUnits = .metric,
        locale: Locale = .current
    ) -> String {
        guard tracksWater else { return "Off" }
        return "\(WaterVolume.text(milliliters: targetMl, units: units, locale: locale)) a day"
    }

    static func privacyValue(useHealthSync: Bool, iCloudError: PersistenceStatus.PersistenceError? = nil) -> String {
        switch iCloudError {
        case .cloudKitQuotaExceeded: "iCloud full"
        case .cloudKitUnavailable: "iCloud not syncing"
        case nil: useHealthSync ? "Health on" : "Health off"
        }
    }
}
