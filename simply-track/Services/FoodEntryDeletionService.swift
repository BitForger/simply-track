import Foundation
import SwiftData

@MainActor
enum FoodEntryDeletionService {
    /// Deletes the entries with these IDs and returns their last values, for removal from Health.
    static func delete(ids: Set<UUID>, from context: ModelContext) -> [CalorieEntryPayload] {
        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>())) ?? []
        let doomed = entries.filter { ids.contains($0.id) }
        let removed = doomed.map { CalorieEntryPayload($0) }
        doomed.forEach(context.delete)
        return removed
    }
}
