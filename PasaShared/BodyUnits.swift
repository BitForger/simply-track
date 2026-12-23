import Foundation

/// How height, weight and loss pace are shown. Display only: profiles always store centimetres and kilograms.
nonisolated enum BodyUnits: String, CaseIterable, Identifiable {
    case metric
    case us

    var id: String { rawValue }

    var title: String {
        switch self {
        case .metric: return "Metric"
        case .us: return "US"
        }
    }

    /// UserDefaults key for the user's override.
    static let defaultsKey = "bodyUnits"

    static let centimetersPerInch = 2.54
    static let kilogramsPerPound = 0.45359237

    static let metricHeightRange = 120...230
    static let usHeightRange = 48...90
    static let metricWeightRange = 35...250
    static let usWeightRange = 80...550

    /// The stored choice, or the locale's measurement system when nothing was chosen.
    static func resolve(_ stored: String?, locale: Locale = .current) -> BodyUnits {
        if let stored, let units = BodyUnits(rawValue: stored) { return units }
        return locale.measurementSystem == .us ? .us : .metric
    }

    static func inches(fromCentimeters centimeters: Double) -> Int {
        Int((centimeters / centimetersPerInch).rounded())
    }

    static func centimeters(fromInches inches: Int) -> Double {
        Double(inches) * centimetersPerInch
    }

    static func pounds(fromKilograms kilograms: Double) -> Int {
        Int((kilograms / kilogramsPerPound).rounded())
    }

    static func kilograms(fromPounds pounds: Int) -> Double {
        Double(pounds) * kilogramsPerPound
    }

    /// "163 cm" or "5 ft 4 in"
    func heightText(centimeters: Double) -> String {
        switch self {
        case .metric:
            return "\(Int(centimeters.rounded())) cm"
        case .us:
            let inches = Self.inches(fromCentimeters: centimeters)
            return "\(inches / 12) ft \(inches % 12) in"
        }
    }

    /// "68 kg" or "150 lb"
    func weightText(kilograms: Double) -> String {
        switch self {
        case .metric: return "\(Int(kilograms.rounded())) kg"
        case .us: return "\(Self.pounds(fromKilograms: kilograms)) lb"
        }
    }
}
