import XCTest
import SwiftData
import HealthKit
@testable import simply_track

private final class FakeWaterStore: WaterHealthStore {
    nonisolated deinit {}

    var status = WaterHealthAccess.granted
    var stored: [WaterSamplePayload] = []
    var requests = 0
    var reads = 0
    var writes: [[UUID]] = []
    /// Runs while a read is in flight.
    var duringRead: () -> Void = {}

    func access() -> WaterHealthAccess { status }
    func requestAccess() async throws {
        requests += 1
        status = .granted
    }

    func samples(from start: Date, to end: Date) async throws -> [WaterSamplePayload] {
        reads += 1
        let result = stored.filter { $0.consumedAt >= start && $0.consumedAt <= end }
        duringRead()
        return result
    }

    /// Reported by the next look, like Health's own change feed.
    var deletedSamples: Set<String> = []

    func changes(since anchor: Data?) async throws -> HealthChanges<WaterSamplePayload> {
        defer { deletedSamples = [] }
        return HealthChanges(added: anchor == nil ? stored : [], deletedSampleIDs: deletedSamples, anchor: Data("anchor".utf8))
    }

    func entriesWithSamples(among ids: Set<UUID>) async throws -> Set<UUID> {
        ids.intersection(stored.map(\.id))
    }

    func replace(_ entries: [WaterSamplePayload]) async throws {
        writes.append(entries.map(\.id))
        let ids = Set(entries.map(\.id))
        stored.removeAll { ids.contains($0.id) }
        stored += entries
    }

    func delete(ids: Set<UUID>) async throws {
        stored.removeAll { ids.contains($0.id) && $0.source == FoodEntrySource.manual }
    }
}

@MainActor
final class WaterHealthTests: XCTestCase {
    private let now = Date.now
    private let store = FakeWaterStore()
    private var directory: URL!
    private var defaults: UserDefaults!
    private let suiteName = "WaterHealthTests"

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeSync() -> WaterHealthSync {
        WaterHealthSync(store: store, anchors: HealthAnchorStore(directory: directory), defaults: defaults)
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema(SimplyTrackSchemaV8.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    private func payload(
        id: UUID = UUID(),
        milliliters: Double = 250,
        age: TimeInterval = 60,
        updatedAt: Date? = nil,
        source: String = FoodEntrySource.manual
    ) -> WaterSamplePayload {
        WaterSamplePayload(
            id: id, milliliters: milliliters, consumedAt: now - age, updatedAt: updatedAt ?? now - age,
            source: source, healthKitSampleIdentifier: nil
        )
    }

    private func entries(_ context: ModelContext) throws -> [WaterEntry] {
        try context.fetch(FetchDescriptor<WaterEntry>())
    }

    private func run(_ sync: WaterHealthSync, _ context: ModelContext, health: Bool = true, water: Bool = true) async {
        await sync.sync(context: context, useHealthSync: health, tracksWater: water, now: now)?.value
    }

    // MARK: - Samples

    func testPasaSampleRoundTripsWithItsOwnID() {
        let original = payload(updatedAt: now - 500)
        let sample = HealthKitWaterStore.sample(for: original)
        let result = HealthKitWaterStore.payload(from: sample)

        XCTAssertEqual(result.id, original.id)
        XCTAssertEqual(result.milliliters, 250, accuracy: 0.001)
        XCTAssertEqual(result.updatedAt, original.updatedAt)
        XCTAssertEqual(result.consumedAt, original.consumedAt)
        XCTAssertEqual(result.source, FoodEntrySource.manual)
        XCTAssertEqual(result.healthKitSampleIdentifier, sample.uuid.uuidString)
    }

    func testForeignSampleInLitersBecomesMilliliters() {
        let sample = HKQuantitySample(
            type: HKQuantityType(.dietaryWater),
            quantity: HKQuantity(unit: .liter(), doubleValue: 0.5),
            start: now - 60,
            end: now
        )
        let result = HealthKitWaterStore.payload(from: sample)

        XCTAssertEqual(result.milliliters, 500, accuracy: 0.001)
        XCTAssertEqual(result.id, sample.uuid)
        XCTAssertEqual(result.source, FoodEntrySource.healthKit)
        XCTAssertEqual(result.updatedAt, sample.endDate)
    }

    // MARK: - Merge and push

    func testMergeTakesTheNewerVersion() {
        let entry = WaterEntry(milliliters: 250, consumedAt: now - 60, updatedAt: now - 60)
        let older = payload(id: entry.id, milliliters: 100, updatedAt: now - 120)
        WaterHealthSync.merge([older], into: [entry]) { _ in XCTFail("same ID, no insert") }
        XCTAssertEqual(entry.milliliters, 250)

        let newer = payload(id: entry.id, milliliters: 400, updatedAt: now)
        WaterHealthSync.merge([newer], into: [entry]) { _ in XCTFail("same ID, no insert") }
        XCTAssertEqual(entry.milliliters, 400)
    }

    func testOnlyMissingOrOutdatedOwnEntriesNeedPushing() {
        let missing = payload()
        let current = payload()
        let edited = payload(updatedAt: now)
        let foreign = payload(source: FoodEntrySource.healthKit)
        let remote = WaterHealthSync.latestByID([current, payload(id: edited.id, updatedAt: now - 100)])

        let pending = WaterHealthSync.needingPush(local: [missing, current, edited, foreign], remote: remote)

        XCTAssertEqual(pending.map(\.id), [missing.id, edited.id])
    }

    func testSyncPushesOnceAndImportsForeignWater() async throws {
        let context = try makeContext()
        let own = WaterEntry(milliliters: 250, consumedAt: now - 60, updatedAt: now - 60)
        context.insert(own)
        let foreign = payload(milliliters: 330, source: FoodEntrySource.healthKit)
        store.stored = [foreign]
        let sync = makeSync()

        await run(sync, context)
        await run(sync, context)

        XCTAssertEqual(store.writes, [[own.id]])
        let all = try entries(context)
        XCTAssertEqual(Set(all.map(\.id)), [own.id, foreign.id])
        XCTAssertEqual(all.first { $0.id == foreign.id }?.source, FoodEntrySource.healthKit)
        XCTAssertEqual(store.requests, 0)
    }

    func testADrinkImportedOnTwoDevicesCountsAndSyncsOnce() async throws {
        let context = try makeContext()
        let id = UUID()
        // iCloud brought a second record with the same ID; this device's copy was edited since.
        context.insert(WaterEntry(id: id, milliliters: 250, consumedAt: now, updatedAt: now - 60))
        context.insert(WaterEntry(id: id, milliliters: 300, consumedAt: now, updatedAt: now))

        XCTAssertEqual(WaterTargetCalculator.dailyTotal(from: try entries(context), on: now), 300)

        await run(makeSync(), context)
        XCTAssertEqual(store.writes, [[id]])
        XCTAssertEqual(store.stored.map(\.milliliters), [300])
    }

    func testForeignWaterOlderThanTheLookbackIsNotImported() async throws {
        let context = try makeContext()
        store.stored = [payload(age: 5 * 86_400, source: FoodEntrySource.healthKit)]

        await run(makeSync(), context)

        XCTAssertTrue(try entries(context).isEmpty)
    }

    func testEditMovedOutOfThePushWindowStillReplacesTheSample() async throws {
        let context = try makeContext()
        let entry = WaterEntry(milliliters: 250, consumedAt: now - 30 * 86_400, updatedAt: now)
        context.insert(entry)
        let sync = makeSync()

        await run(sync, context)
        XCTAssertTrue(store.writes.isEmpty)

        sync.markChanged(entry.id)
        await run(sync, context)
        XCTAssertEqual(store.writes, [[entry.id]])
    }

    // MARK: - Deletion

    func testDeletedEntryIsNotBroughtBackBySyncAlreadyReading() async throws {
        let context = try makeContext()
        let entry = WaterEntry(milliliters: 250, consumedAt: now - 60, updatedAt: now - 60)
        context.insert(entry)
        store.stored = [payload(id: entry.id)]
        let sync = makeSync()
        var deletion: Task<Void, Never>?
        store.duringRead = {
            deletion = sync.delete([entry])
            context.delete(entry)
        }

        await run(sync, context)
        await deletion?.value

        XCTAssertTrue(try entries(context).isEmpty)
        XCTAssertTrue(store.stored.isEmpty)
        XCTAssertTrue(store.writes.isEmpty)
    }

    // MARK: - Switches and permission

    func testNothingTouchesHealthWithEitherSwitchOffOrBeforeAsking() async throws {
        let context = try makeContext()
        context.insert(WaterEntry(milliliters: 250, consumedAt: now - 60))
        let sync = makeSync()

        await run(sync, context, health: false)
        await run(sync, context, water: false)
        store.status = .notAsked
        await run(sync, context)

        XCTAssertEqual(store.reads, 0)
        XCTAssertTrue(store.writes.isEmpty)
        XCTAssertEqual(store.requests, 0)
    }

    func testDeniedWaterNeverWrites() async throws {
        let context = try makeContext()
        context.insert(WaterEntry(milliliters: 250, consumedAt: now - 60))
        store.status = .denied

        await run(makeSync(), context)

        XCTAssertTrue(store.writes.isEmpty)
        XCTAssertEqual(store.requests, 0)
    }

    func testAsksOnlyWithBothSwitchesOnAndNotYetAsked() async {
        store.status = .notAsked
        let model = WaterHealthAccessModel(store: store)

        await model.requestIfNeeded(useHealthSync: false, tracksWater: true)
        await model.requestIfNeeded(useHealthSync: true, tracksWater: false)
        XCTAssertEqual(store.requests, 0)

        await model.requestIfNeeded(useHealthSync: true, tracksWater: true)
        await model.requestIfNeeded(useHealthSync: true, tracksWater: true)
        XCTAssertEqual(store.requests, 1)
        XCTAssertEqual(model.access, .granted)
    }

    func testMealPhaseDoesNotDependOnWaterAccess() {
        store.status = .denied
        let phase = HealthKitSyncCoordinator.phase(
            useHealthSync: true, hasAccess: true, activeOperations: 0, lastSuccess: now, lastError: nil
        )
        XCTAssertEqual(phase, .synced(now))
    }

    // MARK: - History and deletions

    func testOldWaterOfPasasOwnComesBackButNotOtherApps() async throws {
        let context = try makeContext()
        let old = payload(age: 90 * 86_400)
        store.stored = [old, payload(age: 90 * 86_400, source: FoodEntrySource.healthKit)]

        await run(makeSync(), context)
        XCTAssertEqual(try entries(context).map(\.id), [old.id])
    }

    func testWaterDeletedElsewhereIsDeletedHereAndNotPushedAgain() async throws {
        let context = try makeContext()
        var drink = payload()
        drink.healthKitSampleIdentifier = "sample"
        store.stored = [drink]
        let sync = makeSync()
        await run(sync, context)
        XCTAssertEqual(try entries(context).count, 1)

        store.stored = []
        store.deletedSamples = ["sample"]
        await run(sync, context)

        XCTAssertTrue(try entries(context).isEmpty)
        XCTAssertTrue(store.stored.isEmpty)
    }

    func testAnEditedDrinkIsNotTakenForADeletion() async throws {
        let context = try makeContext()
        var drink = payload()
        drink.healthKitSampleIdentifier = "old"
        store.stored = [drink]
        let sync = makeSync()
        await run(sync, context)

        // Still in Health, as a new sample.
        store.deletedSamples = ["old"]
        store.stored[0].healthKitSampleIdentifier = "new"
        await run(sync, context)

        XCTAssertEqual(try entries(context).map(\.healthKitSampleIdentifier), ["new"])
    }

    func testDeletedWaterStaysDeletedAfterARelaunch() async throws {
        let context = try makeContext()
        let drink = payload()
        store.stored = [drink]
        let sync = makeSync()
        await run(sync, context)
        // Health couldn't delete it.
        store.status = .denied
        let entry = try XCTUnwrap(entries(context).first)
        let deletion = sync.delete([entry])
        context.delete(entry)
        await deletion?.value

        await run(makeSync(), context)
        XCTAssertTrue(try entries(context).isEmpty)
    }
}
