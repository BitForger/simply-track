import Foundation

struct QuickLogSession {
    struct Log: Equatable {
        let entryID: UUID
        let consumedAt: Date
    }

    private(set) var logs: [FoodSuggestion.ID: Log] = [:]

    var hasLogged: Bool { !logs.isEmpty }

    mutating func record(_ foodID: FoodSuggestion.ID, entryID: UUID, consumedAt: Date) {
        logs[foodID] = Log(entryID: entryID, consumedAt: consumedAt)
    }

    mutating func undo(_ foodID: FoodSuggestion.ID) -> UUID? {
        logs.removeValue(forKey: foodID)?.entryID
    }
}
