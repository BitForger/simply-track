import Foundation

enum NutritionGoal: String, CaseIterable, Identifiable {
    case maintain
    case loseWeight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .maintain: return "Maintain Weight"
        case .loseWeight: return "Lose Weight"
        }
    }

    var burnMultiplier: Double {
        self == .loseWeight ? 0.8 : 1.0
    }
}
