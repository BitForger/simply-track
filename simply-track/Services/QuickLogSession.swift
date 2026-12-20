import Foundation

/// What has been logged with one tap while the Add Entry sheet is open, so it can be undone.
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

    /// Forgets the log and returns the entry to delete, or nil if the food isn't logged.
    mutating func undo(_ foodID: FoodSuggestion.ID) -> UUID? {
        logs.removeValue(forKey: foodID)?.entryID
    }
}
