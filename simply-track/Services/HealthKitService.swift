//
//  HealthKitService.swift
//  simply-track
//
//  Created by Noah on 10/2/26.
//

import Foundation
#if canImport(HealthKit)
import HealthKit
#endif

final class HealthKitService {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

#if canImport(HealthKit)
    private let store = HKHealthStore()
    private let dietaryType = HKObjectType.quantityType(forIdentifier: .dietaryEnergyConsumed)
    private let activeEnergyType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)
#endif

    enum ServiceError: LocalizedError {
        case unsupported
        case authorizationUnavailable

        var errorDescription: String? {
            switch self {
            case .unsupported:
                return "HealthKit is not available on this platform."
            case .authorizationUnavailable:
                return "HealthKit permissions are unavailable."
            }
        }
    }

    func requestAuthorization(includeActiveCalories: Bool, includeWater: Bool = false) async throws {
#if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable(),
              let dietaryType else {
            throw ServiceError.authorizationUnavailable
        }

        var readTypes: Set<HKObjectType> = [dietaryType]
        var shareTypes: Set<HKSampleType> = [dietaryType]
        if includeWater {
            readTypes.insert(HKQuantityType(.dietaryWater))
            shareTypes.insert(HKQuantityType(.dietaryWater))
        }
        if includeActiveCalories {
            guard let activeEnergyType else {
                throw ServiceError.unsupported
            }

            readTypes.insert(activeEnergyType)
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.requestAuthorization(toShare: shareTypes, read: readTypes) { granted, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if granted {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ServiceError.authorizationUnavailable)
                }
            }
        }
#else
        throw ServiceError.unsupported
#endif
    }

    static var isHealthDataAvailable: Bool {
#if canImport(HealthKit)
        return HKHealthStore.isHealthDataAvailable()
#else
        return false
#endif
    }

    /// True once the user has turned down saving meals. iOS won't show the Health sheet again.
    func isSharingDenied() -> Bool {
#if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable(), let dietaryType else { return false }
        return store.authorizationStatus(for: dietaryType) == .sharingDenied
#else
        return false
#endif
    }

    func hasCurrentAuthorization() -> Bool {
#if canImport(HealthKit)
        guard HKHealthStore.isHealthDataAvailable(),
              let dietaryType else {
            return false
        }

        return store.authorizationStatus(for: dietaryType) == .sharingAuthorized
#else
        return false
#endif
    }

    /// Active energy for each day of the week starting at `weekStart`, Sunday first. Days with no
    /// samples, and days after `endDate`, are 0.
    func fetchActiveCaloriesByDay(from weekStart: Date, to endDate: Date) async throws -> [Double] {
#if canImport(HealthKit)
        guard let activeEnergyType else {
            throw ServiceError.unsupported
        }

        let calendar = Calendar.gregorianSundayStart
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Double], Error>) in
            let predicate = HKQuery.predicateForSamples(withStart: weekStart, end: endDate, options: .strictStartDate)
            let query = HKStatisticsCollectionQuery(
                quantityType: activeEnergyType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: weekStart,
                intervalComponents: DateComponents(day: 1)
            )
            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                var days = [Double](repeating: 0, count: 7)
                collection?.enumerateStatistics(from: weekStart, to: endDate) { statistics, _ in
                    let offset = calendar.dateComponents([.day], from: weekStart, to: statistics.startDate).day ?? -1
                    guard days.indices.contains(offset) else { return }
                    days[offset] = statistics.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
                }
                continuation.resume(returning: days)
            }
            store.execute(query)
        }
#else
        throw ServiceError.unsupported
#endif
    }

    func fetchEntries(from startDate: Date, to endDate: Date) async throws -> [CalorieEntryPayload] {
#if canImport(HealthKit)
        let samples = try await fetchSamples(from: startDate, to: endDate)
        return samples.map(Self.payload(from:))
#else
        throw ServiceError.unsupported
#endif
    }

    /// Every change since `anchor`. Without one, all the meals in Health.
    func fetchChanges(since anchor: Data?) async throws -> HealthChanges<CalorieEntryPayload> {
        guard let dietaryType else { throw ServiceError.unsupported }
        return try await HealthChanges.read(dietaryType, since: anchor, from: store, payload: Self.payload(from:))
    }

    /// Which of these entries still have a sample in Health.
    func entriesWithSamples(among ids: Set<UUID>) async throws -> Set<UUID> {
        guard let dietaryType else { throw ServiceError.unsupported }
        return Set(try await Self.samples(of: dietaryType, forEntries: ids, in: store).map { Self.payload(from: $0).id })
    }

    /// Samples Pasa saved for these entries, and other apps' samples, whose own IDs are the entry IDs.
    static func samples(
        of type: HKQuantityType,
        forEntries ids: Set<UUID>,
        in store: HKHealthStore
    ) async throws -> [HKQuantitySample] {
        guard !ids.isEmpty else { return [] }
        let predicate = NSCompoundPredicate(orPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withMetadataKey: "localEntryID", allowedValues: ids.map(\.uuidString)),
            HKQuery.predicateForObjects(with: ids)
        ])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: []
        )
        return try await descriptor.result(for: store)
    }

    private static func payload(from sample: HKQuantitySample) -> CalorieEntryPayload {
        payload(
            sampleUUID: sample.uuid,
            start: sample.startDate,
            end: sample.endDate,
            kilocalories: sample.quantity.doubleValue(for: .kilocalorie()),
            metadata: sample.metadata ?? [:]
        )
    }

    /// Maps one dietary-energy sample to an entry payload.
    ///
    /// Pasa writes `localEntryID` into the metadata of its own samples, so a valid one means the
    /// sample is Pasa's own entry (`manual`, keeping its ID). Anything else came from another app
    /// (`healthKit`, identified by the sample UUID).
    static func payload(
        sampleUUID: UUID,
        start: Date,
        end: Date,
        kilocalories: Double,
        metadata: [String: Any]
    ) -> CalorieEntryPayload {
        let localID = (metadata["localEntryID"] as? String).flatMap(UUID.init(uuidString:))
        return CalorieEntryPayload(
            id: localID ?? sampleUUID,
            foodName: metadata["foodName"] as? String ?? "Health Entry",
            amountDescription: metadata["amount"] as? String ?? "Imported",
            calories: kilocalories,
            consumedAt: start,
            updatedAt: metadata["updatedAt"] as? Date ?? end,
            source: localID == nil ? FoodEntrySource.healthKit : FoodEntrySource.manual,
            healthKitSampleIdentifier: sampleUUID.uuidString
        )
    }

    func syncReadFirst(localEntries: [CalorieEntryPayload]) async throws -> [CalorieEntryPayload] {
#if canImport(HealthKit)
        guard !localEntries.isEmpty else { return [] }

        let startDate = localEntries.map(\.consumedAt).min() ?? Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        let endDate = Date.now

        let remoteEntriesBeforePush = try await fetchEntries(from: startDate, to: endDate)
        let pushCandidates = entriesNeedingPush(localEntries: localEntries, remoteEntries: remoteEntriesBeforePush)
        if !pushCandidates.isEmpty {
            try await saveToHealthKit(pushCandidates)
        }
        let remoteEntriesAfterPush = try await fetchEntries(from: startDate, to: endDate)
        return merge(localEntries: localEntries, remoteEntries: remoteEntriesAfterPush)
#else
        return localEntries
#endif
    }

    /// `keeping` are samples to leave: the new versions, when older ones are being replaced.
    func deleteEntries(_ entries: [CalorieEntryPayload], keeping: Set<UUID> = []) async throws {
#if canImport(HealthKit)
        guard let dietaryType else {
            throw ServiceError.unsupported
        }

        let uuids = entries
            .compactMap(\.healthKitSampleIdentifier)
            .compactMap(UUID.init(uuidString:))

        let localEntryIDPredicates = entries.map {
            HKQuery.predicateForObjects(withMetadataKey: "localEntryID", operatorType: .equalTo, value: $0.id.uuidString)
        }

        var subpredicates: [NSPredicate] = localEntryIDPredicates
        if !uuids.isEmpty {
            subpredicates.append(HKQuery.predicateForObjects(with: Set(uuids)))
        }

        guard !subpredicates.isEmpty else { return }
        var predicate = NSCompoundPredicate(orPredicateWithSubpredicates: subpredicates)
        if !keeping.isEmpty {
            predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                predicate,
                NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(with: keeping))
            ])
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.deleteObjects(of: dietaryType, predicate: predicate) { success, _, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ServiceError.authorizationUnavailable)
                }
            }
        }
#else
        throw ServiceError.unsupported
#endif
    }

#if canImport(HealthKit)
    private func fetchSamples(from startDate: Date, to endDate: Date) async throws -> [HKQuantitySample] {
        guard let dietaryType else {
            throw ServiceError.unsupported
        }

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKQuantitySample], Error>) in
            let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: [])
            let sort = [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]
            let query = HKSampleQuery(sampleType: dietaryType, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: sort) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    let values = (samples as? [HKQuantitySample]) ?? []
                    continuation.resume(returning: values)
                }
            }
            store.execute(query)
        }
    }

    private func saveToHealthKit(_ entries: [CalorieEntryPayload]) async throws {
        guard let dietaryType else {
            throw ServiceError.unsupported
        }

        let samples = entries.map { entry in
            HKQuantitySample(
                type: dietaryType,
                quantity: HKQuantity(unit: .kilocalorie(), doubleValue: entry.calories),
                start: entry.consumedAt,
                end: entry.consumedAt,
                metadata: [
                    "localEntryID": entry.id.uuidString,
                    "foodName": entry.foodName,
                    "amount": entry.amountDescription,
                    "updatedAt": entry.updatedAt
                ]
            )
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            store.save(samples) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ServiceError.authorizationUnavailable)
                }
            }
        }

        // After the save, so an edited meal is never missing from Health, which would look like a deletion.
        do {
            try await deleteEntries(entries, keeping: Set(samples.map(\.uuid)))
        } catch let error as HKError where error.code == .errorNoData {
            // Nothing older was there.
        }
    }
#endif

    private func merge(localEntries: [CalorieEntryPayload], remoteEntries: [CalorieEntryPayload]) -> [CalorieEntryPayload] {
        var mergedByKey: [String: CalorieEntryPayload] = [:]

        remoteEntries.forEach { remote in
            let key = mergeKey(for: remote)
            if let existing = mergedByKey[key] {
                mergedByKey[key] = remote.updatedAt >= existing.updatedAt ? remote : existing
            } else {
                mergedByKey[key] = remote
            }
        }

        for local in localEntries {
            let key = mergeKey(for: local)
            guard let remote = mergedByKey[key] else {
                mergedByKey[key] = local
                continue
            }

            if local.updatedAt > remote.updatedAt {
                mergedByKey[key] = local
            } else if local.updatedAt == remote.updatedAt {
                mergedByKey[key] = remote
            }
        }

        return Array(mergedByKey.values).sorted { $0.consumedAt > $1.consumedAt }
    }

    private func entriesNeedingPush(localEntries: [CalorieEntryPayload], remoteEntries: [CalorieEntryPayload]) -> [CalorieEntryPayload] {
        var remoteByKey: [String: CalorieEntryPayload] = [:]
        remoteEntries.forEach { remote in
            let key = mergeKey(for: remote)
            if let existing = remoteByKey[key] {
                remoteByKey[key] = remote.updatedAt >= existing.updatedAt ? remote : existing
            } else {
                remoteByKey[key] = remote
            }
        }

        return localEntries.filter { local in
            // Another app's meal is never written back. It would count twice in Health, or return after that
            // app deleted it.
            guard local.source != FoodEntrySource.healthKit else { return false }
            let key = mergeKey(for: local)
            guard let remote = remoteByKey[key] else {
                return true
            }
            return local.updatedAt > remote.updatedAt
        }
    }

    private func mergeKey(for payload: CalorieEntryPayload) -> String {
        return "entry-\(payload.id.uuidString)"
    }
}
