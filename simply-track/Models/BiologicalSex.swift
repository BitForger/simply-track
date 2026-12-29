import Foundation

enum BiologicalSex: String, CaseIterable, Identifiable {
    case female
    case male

    var id: String { rawValue }
}
