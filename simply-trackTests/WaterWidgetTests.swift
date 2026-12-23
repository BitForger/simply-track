import SwiftData
import XCTest
@testable import simply_track

private let morning = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!

private func snapshot(
    isEnabled: Bool = true,
    total: Double = 500,
    importedIDs: [UUID] = []
) -> WaterWidgetSnapshot {
    WaterWidgetSnapshot(
        isEnabled: isEnabled,
        day: Calendar.current.startOfDay(for: morning),
        totalMl: total,
        targetMl: 2_900,
        baseTargetMl: 2_250,
        quickAmounts: [250, 500],
        usesUSUnits: false,
        importedIDs: importedIDs
    )
}

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@MainActor
final class WaterWidgetStoreTests: XCTestCase {
    private var directory: URL!
    private var store: WaterWidgetStore!

    override func setUp() async throws {
        directory = try temporaryDirectory()
        store = WaterWidgetStore(directory: directory)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testInboxRoundTripAndRemove() {
        let log = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning.addingTimeInterval(0.123))

        XCTAssertTrue(store.inbox.append(log))
        XCTAssertEqual(store.inbox.pending(), [log])

        store.inbox.remove(ids: [log.id])
        XCTAssertEqual(store.inbox.pending(), [])
    }

    func testTwoAppendsAreTwoFilesOldestFirst() throws {
        let later = WaterInbox.Log(id: UUID(), milliliters: 500, date: morning.addingTimeInterval(60))
        let earlier = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)

        store.inbox.append(later)
        store.inbox.append(earlier)

        XCTAssertEqual(store.inbox.pending(), [earlier, later])
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent("inbox").path)
        XCTAssertEqual(files.count, 2)
    }

    func testCorruptFileIsSkipped() throws {
        let log = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)
        store.inbox.append(log)
        try Data("not json".utf8).write(to: directory.appendingPathComponent("inbox/broken.json"))

        XCTAssertEqual(store.inbox.pending(), [log])
    }

    func testSnapshotRoundTrip() {
        let written = snapshot(importedIDs: [UUID(), UUID()])

        XCTAssertNil(store.snapshot())
        XCTAssertTrue(store.write(written))
        XCTAssertEqual(store.snapshot(), written)
    }

    func testLogQueuesOnlyWhileWaterIsOn() {
        XCTAssertFalse(store.log(milliliters: 250, now: morning), "nothing published yet")

        store.write(snapshot(isEnabled: false))
        XCTAssertFalse(store.log(milliliters: 250, now: morning))
        XCTAssertEqual(store.inbox.pending(), [])

        store.write(snapshot())
        XCTAssertFalse(store.log(milliliters: 0, now: morning))
        XCTAssertTrue(store.log(milliliters: 250, now: morning))
        XCTAssertEqual(store.inbox.pending().map(\.milliliters), [250])
    }

    func testNoGroupContainerDoesNothing() throws {
        let missing = WaterWidgetStore(directory: nil)
        var reloads = 0

        XCTAssertNil(missing.snapshot())
        XCTAssertFalse(missing.write(snapshot()))
        XCTAssertFalse(missing.log(milliliters: 250))
        XCTAssertFalse(missing.inbox.append(WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)))
        XCTAssertEqual(missing.inbox.pending(), [])
        missing.inbox.remove(ids: [UUID()])
        WaterWidgetSync(store: missing, reload: { reloads += 1 }).publish(snapshot())
        XCTAssertEqual(reloads, 0)
    }

    func testDisplayTotalAddsTodaysUncountedLogs() {
        let counted = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)
        let waiting = WaterInbox.Log(id: UUID(), milliliters: 500, date: morning)
        let yesterday = WaterInbox.Log(id: UUID(), milliliters: 1_000, date: morning.addingTimeInterval(-86_400))
        // The app has written the snapshot but not yet removed `counted`'s file.
        let shown = snapshot(total: 750, importedIDs: [counted.id])

        XCTAssertEqual(shown.displayTotal(pending: [counted, waiting, yesterday], now: morning), 1_250)
        XCTAssertEqual(shown.displayTarget(now: morning), 2_900)
    }

    func testDayRolloverStartsAtZeroWithTheBaseTarget() {
        let tomorrow = Calendar.current.startOfDay(for: morning.addingTimeInterval(86_400))
        let lateNight = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)
        let justAfter = WaterInbox.Log(id: UUID(), milliliters: 500, date: tomorrow.addingTimeInterval(60))

        XCTAssertEqual(snapshot().displayTotal(pending: [], now: tomorrow), 0)
        XCTAssertEqual(snapshot().displayTotal(pending: [lateNight, justAfter], now: tomorrow.addingTimeInterval(120)), 500)
        XCTAssertEqual(snapshot().displayTarget(now: tomorrow), 2_250)
    }
}

@MainActor
final class WaterWidgetSyncTests: XCTestCase {
    private var directory: URL!
    private var store: WaterWidgetStore!
    private var container: ModelContainer!
    private var context: ModelContext!
    private var reloads = 0

    private var sync: WaterWidgetSync {
        WaterWidgetSync(store: store, reload: { [unowned self] in reloads += 1 })
    }

    override func setUp() async throws {
        directory = try temporaryDirectory()
        store = WaterWidgetStore(directory: directory)
        let schema = Schema(SimplyTrackSchemaV8.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: [configuration])
        context = ModelContext(container)
        reloads = 0
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func stored() throws -> [WaterEntry] {
        try context.fetch(FetchDescriptor<WaterEntry>())
    }

    func testImportKeepsIDAmountAndTime() throws {
        let log = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)
        store.write(snapshot(total: 0))
        store.inbox.append(log)

        sync.importPending(into: context, now: morning)

        let entry = try XCTUnwrap(stored().first)
        XCTAssertEqual(entry.id, log.id)
        XCTAssertEqual(entry.milliliters, 250)
        XCTAssertEqual(entry.consumedAt, morning)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(store.inbox.pending(), [])
        XCTAssertEqual(store.snapshot()?.totalMl, 250)
        XCTAssertEqual(store.snapshot()?.importedIDs, [log.id])
        XCTAssertEqual(reloads, 1)
    }

    func testImportingTwiceAddsNothing() throws {
        let log = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)
        store.write(snapshot(total: 0))
        store.inbox.append(log)
        sync.importPending(into: context, now: morning)

        sync.importPending(into: context, now: morning)
        // A file that outlived its import, as after a crash between the save and the removal.
        store.inbox.append(log)
        sync.importPending(into: context, now: morning)

        XCTAssertEqual(try stored().count, 1)
        XCTAssertEqual(store.inbox.pending(), [])
        XCTAssertEqual(store.snapshot()?.totalMl, 250)
    }

    func testFailedSaveKeepsTheFilesAndTheTotalStaysRight() throws {
        struct SaveFailed: Error {}
        let log = WaterInbox.Log(id: UUID(), milliliters: 250, date: morning)
        store.write(snapshot(total: 0))
        store.inbox.append(log)

        sync.importPending(into: context, now: morning, save: { _ in throw SaveFailed() })

        XCTAssertEqual(store.inbox.pending(), [log])
        XCTAssertEqual(store.snapshot(), snapshot(total: 0))
        XCTAssertEqual(store.snapshot()?.displayTotal(pending: store.inbox.pending(), now: morning), 250)
        XCTAssertEqual(reloads, 0)

        sync.importPending(into: context, now: morning)
        XCTAssertEqual(try stored().count, 1)
        XCTAssertEqual(store.inbox.pending(), [])
    }

    func testImportAfterMidnightMovesTheSnapshotToTheNewDay() throws {
        let tomorrow = morning.addingTimeInterval(86_400)
        store.write(snapshot(total: 500))
        store.inbox.append(WaterInbox.Log(id: UUID(), milliliters: 250, date: tomorrow))

        sync.importPending(into: context, now: tomorrow)

        let written = try XCTUnwrap(store.snapshot())
        XCTAssertEqual(written.day, Calendar.current.startOfDay(for: tomorrow))
        XCTAssertEqual(written.totalMl, 250)
        XCTAssertEqual(written.targetMl, 2_250)
    }

    func testImportRunsWithWaterOff() throws {
        store.write(snapshot(isEnabled: false, total: 0))
        store.inbox.append(WaterInbox.Log(id: UUID(), milliliters: 250, date: morning))

        sync.importPending(into: context, now: morning)

        XCTAssertEqual(try stored().count, 1)
        XCTAssertEqual(store.snapshot()?.isEnabled, false)
    }

    func testPublishReloadsOnlyWhenSomethingChanged() throws {
        let profile = UserProfile(
            age: 30, sexRawValue: "male", heightCm: 175, weightKg: 75,
            dailyCalorieTarget: 2_000, weeklyCalorieTarget: 14_000,
            hasCompletedQuickStart: true, useHealthSync: false, enableReminders: false
        )
        profile.tracksWater = true
        context.insert(profile)
        context.insert(WaterEntry(milliliters: 250, consumedAt: morning))
        context.insert(WaterEntry(milliliters: 999, consumedAt: morning.addingTimeInterval(-86_400)))

        sync.publish(from: context, profile: profile, activeCalories: 0, units: .metric, weather: nil, now: morning)
        sync.publish(from: context, profile: profile, activeCalories: 0, units: .metric, weather: nil, now: morning)

        XCTAssertEqual(reloads, 1)
        XCTAssertEqual(store.snapshot()?.totalMl, 250)
        XCTAssertEqual(store.snapshot()?.importedIDs.count, 1)

        profile.tracksWater = false
        sync.publish(from: context, profile: profile, activeCalories: 0, units: .metric, weather: nil, now: morning)

        XCTAssertEqual(reloads, 2)
        XCTAssertEqual(store.snapshot()?.isEnabled, false)
    }

    /// `.automatic` would open a new, empty store in the App Group and leave the history behind.
    func testStoreStaysInTheAppsOwnApplicationSupport() {
        let schema = Schema(SimplyTrackSchemaV8.models)
        let expected = URL.applicationSupportDirectory.appendingPathComponent("default.store")

        for database in [ModelConfiguration.CloudKitDatabase.none, .automatic] {
            let configuration = simply_trackApp.storeConfiguration(schema: schema, cloudKitDatabase: database)
            XCTAssertEqual(configuration.url.standardizedFileURL.path, expected.standardizedFileURL.path)
        }
    }

}
