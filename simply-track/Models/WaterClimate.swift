import Foundation

/// A typical climate for the water target, used in place of the day's weather.
enum WaterClimate: String, CaseIterable, Identifiable {
    case mild
    case warm
    case hot
    case hotAndHumid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mild: return "Mild"
        case .warm: return "Warm"
        case .hot: return "Hot"
        case .hotAndHumid: return "Hot and Humid"
        }
    }

    var temperatureC: Double {
        switch self {
        case .mild: return 20
        case .warm: return 29
        case .hot: return 36
        case .hotAndHumid: return 34
        }
    }

    var humidityPercent: Double {
        switch self {
        case .mild: return 50
        case .warm: return 65
        case .hot: return 25
        case .hotAndHumid: return 80
        }
    }
}
