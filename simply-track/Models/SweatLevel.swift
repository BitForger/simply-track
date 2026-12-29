import Foundation

enum SweatLevel: String, CaseIterable, Identifiable {
    case light
    case typical
    case heavy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: return "Light"
        case .typical: return "Typical"
        case .heavy: return "Heavy"
        }
    }

    var factor: Double {
        switch self {
        case .light: return 0.75
        case .typical: return 1
        case .heavy: return 1.5
        }
    }
}
