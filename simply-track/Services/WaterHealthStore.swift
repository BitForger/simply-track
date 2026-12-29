import Foundation
import HealthKit

/// One water sample or entry, in millilitres.
struct WaterSamplePayload: Equatable {
    var id: UUID
    var milliliters: Double
    var consumedAt: Date
    var updatedAt: Date
    var source: String
    var healthKitSampleIdentifier: String?
}

extension WaterSamplePayload {
    init(_ entry: WaterEntry) {
        self.init(
            id: entry.id,
            milliliters: entry.milliliters,
            consumedAt: entry.consumedAt,
            updatedAt: entry.updatedAt,
            source: entry.source,
            healthKitSampleIdentifier: entry.healthKitSampleIdentifier
        )
    }
}

/// Whether Pasa may save water. Separate from meal access, and HealthKit never says what can be read.
enum WaterHealthAccess: Equatable {
    case notAsked
    case granted
    case denied
}

/// What water sync needs from Apple Health. Tests replace it.
protocol WaterHealthStore {
    func access() -> WaterHealthAccess
    /// Raises the Health sheet. Only a user action may lead here.
    func requestAccess() async throws
    func samples(from start: Date, to end: Date) async throws -> [WaterSamplePayload]
    /// Every change since `anchor`. Without one, all the water in Health.
    func changes(since anchor: Data?) async throws -> HealthChanges<WaterSamplePayload>
    /// Which of these entries still have a sample in Health.
    func entriesWithSamples(among ids: Set<UUID>) async throws -> Set<UUID>
    /// Writes one sample per entry, replacing any earlier one.
    func replace(_ entries: [WaterSamplePayload]) async throws
    func delete(ids: Set<UUID>) async throws
}

final class HealthKitWaterStore: WaterHealthStore {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    private let store = HKHealthStore()
    private let type = HKQuantityType(.dietaryWater)
    private static let unit = HKUnit.literUnit(with: .milli)

    func access() -> WaterHealthAccess {
        guard HKHealthStore.isHealthDataAvailable() else { return .notAsked }
        switch store.authorizationStatus(for: type) {
        case .sharingAuthorized: return .granted
        case .sharingDenied: return .denied
        default: return .notAsked
        }
    }

    func requestAccess() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        try await store.requestAuthorization(toShare: [type], read: [type])
    }

    func samples(from start: Date, to end: Date) async throws -> [WaterSamplePayload] {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: []
        )
        return try await descriptor.result(for: store).map(Self.payload(from:))
    }

    func replace(_ entries: [WaterSamplePayload]) async throws {
        // Saved first, so an edited drink is never missing from Health, which would look like a deletion.
        let samples = entries.map(Self.sample(for:))
        try await store.save(samples)
        try await delete(ids: Set(entries.map(\.id)), keeping: Set(samples.map(\.uuid)))
    }

    func delete(ids: Set<UUID>) async throws {
        try await delete(ids: ids, keeping: [])
    }

    func changes(since anchor: Data?) async throws -> HealthChanges<WaterSamplePayload> {
        try await HealthChanges.read(type, since: anchor, from: store, payload: Self.payload(from:))
    }

    func entriesWithSamples(among ids: Set<UUID>) async throws -> Set<UUID> {
        Set(try await HealthKitService.samples(of: type, forEntries: ids, in: store).map { Self.payload(from: $0).id })
    }

    private func delete(ids: Set<UUID>, keeping: Set<UUID>) async throws {
        guard !ids.isEmpty else { return }
        var predicate: NSPredicate = HKQuery.predicateForObjects(withMetadataKey: "localEntryID", allowedValues: ids.map(\.uuidString))
        if !keeping.isEmpty {
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                predicate,
                NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(with: keeping))
            ])
        }
        do {
            _ = try await store.deleteObjects(of: type, predicate: predicate)
        } catch let error as HKError where error.code == .errorNoData {
            // Nothing was there to delete.
        }
    }

    static func sample(for entry: WaterSamplePayload) -> HKQuantitySample {
        HKQuantitySample(
            type: HKQuantityType(.dietaryWater),
            quantity: HKQuantity(unit: unit, doubleValue: entry.milliliters),
            start: entry.consumedAt,
            end: entry.consumedAt,
            metadata: ["localEntryID": entry.id.uuidString, "updatedAt": entry.updatedAt]
        )
    }

    /// As with meals, a valid `localEntryID` marks Pasa's own sample; anything else is another app's.
    static func payload(from sample: HKQuantitySample) -> WaterSamplePayload {
        let localID = (sample.metadata?["localEntryID"] as? String).flatMap(UUID.init(uuidString:))
        return WaterSamplePayload(
            id: localID ?? sample.uuid,
            milliliters: sample.quantity.doubleValue(for: unit),
            consumedAt: sample.startDate,
            updatedAt: sample.metadata?["updatedAt"] as? Date ?? sample.endDate,
            source: localID == nil ? FoodEntrySource.healthKit : FoodEntrySource.manual,
            healthKitSampleIdentifier: sample.uuid.uuidString
        )
    }
}
