import Foundation

final class FoodEntryHealthQueue {
    nonisolated deinit {}

    private var lastTask: Task<Void, Never>?
    private var deletedIDs: DeletedEntryIDs

    init(deletedIDsKey: String? = nil, defaults: UserDefaults = .standard) {
        deletedIDs = DeletedEntryIDs(key: deletedIDsKey, defaults: defaults)
    }

    func recordDeletion(of payloads: [CalorieEntryPayload]) {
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
