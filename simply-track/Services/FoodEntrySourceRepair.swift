import Foundation

enum FoodEntrySourceRepair {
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
