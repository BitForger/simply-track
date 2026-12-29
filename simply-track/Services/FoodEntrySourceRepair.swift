import Foundation

/// Fixes Pasa's own entries that older builds labeled as Apple Health entries.
///
/// Before the fix, a sync round trip relabeled every entry `healthKit`. A real Health entry
/// always has an ID equal to its sample ID (`HealthKitService.payload`), while a Pasa entry keeps
/// its own ID, so the two are told apart without any extra stored state.
enum FoodEntrySourceRepair {
    /// Returns how many entries were relabeled.
    @discardableResult
    static func repair(_ entries: [FoodEntry]) -> Int {
        var relabeled = 0
        for entry in entries where isMislabeled(entry) {
            entry.source = FoodEntrySource.manual
            relabeled += 1
        }
        return relabeled
    }

    static func isMislabeled(_ entry: FoodEntry) -> Bool {
        guard entry.source == FoodEntrySource.healthKit, let sampleID = entry.healthKitSampleIdentifier else { return false }
        return UUID(uuidString: sampleID) != entry.id
    }
}
