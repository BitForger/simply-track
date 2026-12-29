import Foundation

/// Runs the Health work that follows local changes one step at a time, and remembers deletions
/// so a sync that started earlier can't bring a deleted entry back (for example after Undo).
final class FoodEntryHealthQueue {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    private var lastTask: Task<Void, Never>?
    private var deletedIDs: DeletedEntryIDs

    /// With a key, deletions are remembered between launches.
    init(deletedIDsKey: String? = nil, defaults: UserDefaults = .standard) {
        deletedIDs = DeletedEntryIDs(key: deletedIDsKey, defaults: defaults)
    }

    func recordDeletion(of payloads: [CalorieEntryPayload]) {
        // Another app's sample uses its own UUID as the entry ID. Pasa can't delete it from
        // Health, so it isn't remembered here.
        let ownEntries = payloads.filter { $0.healthKitSampleIdentifier != $0.id.uuidString }
        deletedIDs.insert(ownEntries.map(\.id))
    }

    func withoutDeleted(_ payloads: [CalorieEntryPayload]) -> [CalorieEntryPayload] {
        payloads.filter { !deletedIDs.contains($0.id) }
    }

    @discardableResult
    func enqueue(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = lastTask
        let task = Task {
            await previous?.value
            await work()
        }
        lastTask = task
        return task
    }
}
