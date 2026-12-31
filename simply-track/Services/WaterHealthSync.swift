import Combine
import SwiftData
import SwiftUI

final class WaterHealthSync {
    nonisolated deinit {}

    static let pullDays = 2
    static let pushDays = 14

    private let store: any WaterHealthStore
    private let queue = FoodEntryHealthQueue()
    private let anchors: HealthAnchorStore
    private var deletedIDs: DeletedEntryIDs
    private var changedIDs = Set<UUID>()

    init(
        store: any WaterHealthStore = HealthKitWaterStore(),
        anchors: HealthAnchorStore = HealthAnchorStore(),
        defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.anchors = anchors
        deletedIDs = DeletedEntryIDs(key: "deletedWaterIDs", defaults: defaults)
    }

    func markChanged(_ id: UUID) {
        changedIDs.insert(id)
    }

    @discardableResult
    func sync(
        context: ModelContext,
        useHealthSync: Bool,
        tracksWater: Bool,
        now: Date = .now
    ) -> Task<Void, Never>? {
        guard useHealthSync, tracksWater else { return nil }
        return queue.enqueue { [self] in
            do {
                try await run(context: context, now: now)
            } catch {
                print("Warning: Could not sync water with Apple Health: \(error)")
            }
        }
    }

    @discardableResult
    func delete(_ entries: [WaterEntry]) -> Task<Void, Never>? {
        let ids = Set(entries.filter { $0.source != FoodEntrySource.healthKit }.map(\.id))
        guard !ids.isEmpty else { return nil }
        deletedIDs.insert(ids)
        changedIDs.subtract(ids)

        return queue.enqueue { [self] in
            guard store.access() == .granted else { return }
            do {
                try await store.delete(ids: ids)
            } catch {
                print("Warning: Could not delete water from Apple Health: \(error)")
            }
        }
    }

    private func run(context: ModelContext, now: Date) async throws {
        let access = store.access()
        guard access != .notAsked else { return }

        let today = Calendar.current.startOfDay(for: now)
        let pullStart = Calendar.current.date(byAdding: .day, value: -Self.pullDays, to: today) ?? today
        let pushStart = Calendar.current.date(byAdding: .day, value: -Self.pushDays, to: today) ?? today

        try await applyChanges(context: context)
        let remote = Self.latestByID(try await store.samples(from: pushStart, to: now))
        let entries = WaterTargetCalculator.unique(try context.fetch(FetchDescriptor<WaterEntry>()))
        let recent = remote.values.filter { $0.consumedAt >= pullStart && !deletedIDs.contains($0.id) }
        Self.merge(recent, into: entries, insert: context.insert)
        try context.save()

        guard access == .granted else { return }
        let changed = changedIDs
        let local = entries
            .filter { $0.consumedAt >= pushStart || changed.contains($0.id) }
            .map { WaterSamplePayload($0) }
            .filter { !deletedIDs.contains($0.id) }
        let pending = Self.needingPush(local: local, remote: remote)
        if !pending.isEmpty {
            try await store.replace(pending)
        }
        changedIDs.subtract(changed)
    }

    private func applyChanges(context: ModelContext) async throws {
        let anchor = anchors.load(.water)
        let changes = try await store.changes(since: anchor)

        let own = Self.latestByID(changes.added.filter { $0.source == FoodEntrySource.manual && !deletedIDs.contains($0.id) })
        Self.merge(own.values, into: try context.fetch(FetchDescriptor<WaterEntry>()), insert: context.insert)

        let candidates = HealthDeletions.candidates(
            among: try context.fetch(FetchDescriptor<WaterEntry>()).map { ($0.id, $0.healthKitSampleIdentifier) },
            deletedSampleIDs: changes.deletedSampleIDs,
            hasEarlierAnchor: anchor != nil
        )
        if !candidates.isEmpty {
            let gone = candidates.subtracting(try await store.entriesWithSamples(among: candidates))
            try context.fetch(FetchDescriptor<WaterEntry>())
                .filter { gone.contains($0.id) }
                .forEach(context.delete)
        }

        try context.save()
        anchors.save(changes.anchor, for: .water)
    }

    static func latestByID(_ payloads: [WaterSamplePayload]) -> [UUID: WaterSamplePayload] {
        Dictionary(payloads.map { ($0.id, $0) }) { $1.updatedAt >= $0.updatedAt ? $1 : $0 }
    }

    static func needingPush(local: [WaterSamplePayload], remote: [UUID: WaterSamplePayload]) -> [WaterSamplePayload] {
        local.filter { entry in
            guard entry.source != FoodEntrySource.healthKit, entry.milliliters > 0 else { return false }
            guard let sample = remote[entry.id] else { return true }
            return entry.updatedAt.timeIntervalSince(sample.updatedAt) > 0.001
        }
    }

    static func merge(
        _ samples: some Collection<WaterSamplePayload>,
        into entries: [WaterEntry],
        insert: (WaterEntry) -> Void
    ) {
        let byID = Dictionary(entries.map { ($0.id, $0) }) { first, _ in first }
        for sample in samples {
            guard let entry = byID[sample.id] else {
                insert(
                    WaterEntry(
                        id: sample.id,
                        milliliters: sample.milliliters,
                        consumedAt: sample.consumedAt,
                        updatedAt: sample.updatedAt,
                        source: sample.source,
                        healthKitSampleIdentifier: sample.healthKitSampleIdentifier
                    )
                )
                continue
            }

            let difference = sample.updatedAt.timeIntervalSince(entry.updatedAt)
            if abs(difference) <= 0.001, entry.healthKitSampleIdentifier != sample.healthKitSampleIdentifier {
                entry.healthKitSampleIdentifier = sample.healthKitSampleIdentifier
            }
            guard difference > 0.001 else { continue }
            entry.milliliters = sample.milliliters
            entry.consumedAt = sample.consumedAt
            entry.updatedAt = sample.updatedAt
            entry.healthKitSampleIdentifier = sample.healthKitSampleIdentifier
        }
    }
}

extension Notification.Name {
    static let waterHealthAccessRequested = Notification.Name("waterHealthAccessRequested")
}

private struct WaterHealthSyncModifier: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    let sync: WaterHealthSync
    let profile: UserProfile?
    let entries: [WaterEntry]

    private struct Inputs: Equatable {
        var useHealthSync: Bool
        var tracksWater: Bool
        var versions: [UUID: Date]
    }

    private var inputs: Inputs {
        Inputs(
            useHealthSync: profile?.useHealthSync ?? false,
            tracksWater: profile?.tracksWater ?? false,
            versions: Dictionary(entries.map { ($0.id, $0.updatedAt) }) { max($0, $1) }
        )
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: inputs, initial: true) { _, _ in run() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { run() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .waterHealthAccessRequested).receive(on: RunLoop.main)) { _ in
                run()
            }
    }

    private func run() {
        sync.sync(
            context: modelContext,
            useHealthSync: profile?.useHealthSync ?? false,
            tracksWater: profile?.tracksWater ?? false
        )
    }
}

extension View {
    func waterHealthSync(_ sync: WaterHealthSync, profile: UserProfile?, entries: [WaterEntry]) -> some View {
        modifier(WaterHealthSyncModifier(sync: sync, profile: profile, entries: entries))
    }
}
