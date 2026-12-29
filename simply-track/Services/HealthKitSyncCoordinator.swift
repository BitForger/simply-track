//
//  HealthKitSyncCoordinator.swift
//  simply-track
//
//  Created by Noah on 10/2/26.
//

import Foundation
import Combine

/// Where Apple Health sync stands, for the Home row and the Sync details page.
enum HealthSyncPhase: Equatable {
    case off
    case needsAccess
    case syncing
    case neverSynced
    case synced(Date)
    case failed(lastSuccess: Date?)
}

@MainActor
final class HealthKitSyncCoordinator: ObservableObject {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    @Published private(set) var lastSuccessfulSyncAt: Date?
    @Published private(set) var lastErrorDescription: String?
    @Published private(set) var activeOperationCount = 0
    @Published var hasHealthKitAccess: Bool

    private let healthKitService = HealthKitService()
    private let defaults: UserDefaults

    private static let hasHealthKitAccessKey = "hasHealthKitAccess"
    private static let lastSuccessKey = "lastHealthSyncSuccessAt"
    private static let lastErrorKey = "lastHealthSyncError"
    private static let retiredSyncMessageKey = "lastHealthKitSyncMessage"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let persistedAccess = defaults.bool(forKey: Self.hasHealthKitAccessKey)
        let liveStatus = healthKitService.hasCurrentAuthorization()

        hasHealthKitAccess = liveStatus
        if defaults.object(forKey: Self.lastSuccessKey) != nil {
            lastSuccessfulSyncAt = Date(timeIntervalSince1970: defaults.double(forKey: Self.lastSuccessKey))
        }
        lastErrorDescription = defaults.string(forKey: Self.lastErrorKey)

        // The old free-text status message is gone; drop what earlier builds stored.
        defaults.removeObject(forKey: Self.retiredSyncMessageKey)

        if persistedAccess != liveStatus {
            defaults.set(liveStatus, forKey: Self.hasHealthKitAccessKey)
        }
    }

    // MARK: - Phase

    /// The first match wins: off, needs access, syncing, failed, synced, never synced.
    nonisolated static func phase(
        useHealthSync: Bool,
        hasAccess: Bool,
        activeOperations: Int,
        lastSuccess: Date?,
        lastError: String?
    ) -> HealthSyncPhase {
        if !useHealthSync { return .off }
        if !hasAccess { return .needsAccess }
        if activeOperations > 0 { return .syncing }
        if lastError != nil { return .failed(lastSuccess: lastSuccess) }
        if let lastSuccess { return .synced(lastSuccess) }
        return .neverSynced
    }

    func phase(useHealthSync: Bool) -> HealthSyncPhase {
        Self.phase(
            useHealthSync: useHealthSync,
            hasAccess: hasHealthKitAccess,
            activeOperations: activeOperationCount,
            lastSuccess: lastSuccessfulSyncAt,
            lastError: lastErrorDescription
        )
    }

    // MARK: - Bookkeeping

    func recordSuccess(at date: Date = .now) {
        lastSuccessfulSyncAt = date
        lastErrorDescription = nil
        defaults.set(date.timeIntervalSince1970, forKey: Self.lastSuccessKey)
        defaults.removeObject(forKey: Self.lastErrorKey)
    }

    /// Without access HealthKit returns nothing instead of failing, which isn't a sync.
    private func recordSuccessIfAuthorized() {
        if hasHealthKitAccess { recordSuccess() }
    }

    func recordFailure(_ description: String) {
        lastErrorDescription = description
        defaults.set(description, forKey: Self.lastErrorKey)
    }

    // MARK: - Authorization

    static let deniedMessage = "Health access is off. Turn it on in Settings › Health › Data Access & Devices › Pasa."

    var isHealthSharingDenied: Bool { healthKitService.isSharingDenied() }

    func refreshAuthorizationStatus() {
        let liveStatus = healthKitService.hasCurrentAuthorization()
        hasHealthKitAccess = liveStatus
        defaults.set(liveStatus, forKey: Self.hasHealthKitAccessKey)
    }

    func requestAuthorization(includeActiveCalories: Bool, includeWater: Bool = false) async -> Bool {
        do {
            try await healthKitService.requestAuthorization(includeActiveCalories: includeActiveCalories, includeWater: includeWater)
            refreshAuthorizationStatus()
            return true
        } catch {
            hasHealthKitAccess = false
            defaults.set(false, forKey: Self.hasHealthKitAccessKey)
            return false
        }
    }

    // MARK: - Sync

    func pullLatestEntries(from startDate: Date, to endDate: Date) async -> [CalorieEntryPayload] {
        activeOperationCount += 1
        defer { activeOperationCount -= 1 }

        do {
            let payloads = try await healthKitService.fetchEntries(from: startDate, to: endDate)
            recordSuccessIfAuthorized()
            return payloads
        } catch {
            recordFailure(error.localizedDescription)
            return []
        }
    }

    /// Nil when Health couldn't be read, for example while the phone is locked. The next look catches up.
    func pullChanges(since anchor: Data?) async -> HealthChanges<CalorieEntryPayload>? {
        activeOperationCount += 1
        defer { activeOperationCount -= 1 }
        return try? await healthKitService.fetchChanges(since: anchor)
    }

    /// Nil when Health couldn't be read.
    func entriesWithSamples(among ids: Set<UUID>) async -> Set<UUID>? {
        try? await healthKitService.entriesWithSamples(among: ids)
    }

    func deleteEntriesFromHealthKit(_ entries: [CalorieEntryPayload]) async {
        do {
            try await healthKitService.deleteEntries(entries)
        } catch {
            recordFailure(error.localizedDescription)
        }
    }

    func sync(localEntries: [CalorieEntryPayload]) async -> [CalorieEntryPayload] {
        activeOperationCount += 1
        defer { activeOperationCount -= 1 }

        do {
            let merged = try await healthKitService.syncReadFirst(localEntries: localEntries)
            recordSuccessIfAuthorized()
            return merged
        } catch {
            recordFailure(error.localizedDescription)
            return localEntries
        }
    }

    /// A failed read doesn't touch the sync status; Home and Sync details show it as "Unavailable".
    func pullActiveCaloriesByDay(from weekStart: Date, to endDate: Date) async -> ActiveCaloriesByDayResult {
        do {
            let calories = try await healthKitService.fetchActiveCaloriesByDay(from: weekStart, to: endDate)
            return ActiveCaloriesByDayResult(calories: calories, fallbackNote: nil)
        } catch {
            let note = "Active calories unavailable right now. Using base targets only until Health data is available."
            return ActiveCaloriesByDayResult(calories: Array(repeating: 0, count: 7), fallbackNote: note)
        }
    }
}
