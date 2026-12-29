import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class SettingsSyncTests: XCTestCase {
    /// One phone or iPad: its own store and defaults.
    private struct Device {
        let context: ModelContext
        let defaults: UserDefaults

        @MainActor var profile: UserProfile { ProfileStore.current(in: context) }
        @MainActor var records: [SyncedSettings] { (try? context.fetch(FetchDescriptor<SyncedSettings>())) ?? [] }

        @MainActor func sync(at date: Date) {
            _ = profile // Launch makes one before anything syncs.
            SettingsSync.reconcile(in: context, defaults: defaults, now: date)
        }
    }

    private var suites: [String] = []
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    override func tearDown() async throws {
        suites.forEach { UserDefaults().removePersistentDomain(forName: $0) }
    }

    private func makeDevice() throws -> Device {
        let schema = Schema(SimplyTrackSchemaV10.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let suite = "SettingsSyncTests-\(UUID().uuidString)"
        suites.append(suite)
        return Device(
            context: ModelContext(try ModelContainer(for: schema, configurations: [configuration])),
            defaults: UserDefaults(suiteName: suite)!
        )
    }

    /// What iCloud does: each record ends up the same on both, the newer version winning.
    private func exchange(_ a: Device, _ b: Device) throws {
        func copy(from source: Device, to target: Device) throws {
            for record in source.records {
                let existing = target.records.first { $0.id == record.id }
                if let existing, existing.updatedAt >= record.updatedAt { continue }
                let copy = existing ?? SyncedSettings(id: record.id, createdAt: record.createdAt, updatedAt: record.updatedAt)
                SharedSettingsValues(record).write(to: copy)
                copy.updatedAt = record.updatedAt
                if existing == nil { target.context.insert(copy) }
            }
            try target.context.save()
        }
        try copy(from: a, to: b)
        try copy(from: b, to: a)
    }

    func testANewDeviceTakesTheSettingsButNoBodyDetails() throws {
        let old = try makeDevice()
        old.profile.age = 34
        old.profile.weightKg = 68
        old.profile.dailyCalorieTarget = 1_880
        old.profile.tracksWater = true
        old.profile.customWaterTargetMl = 2_100
        old.sync(at: start)

        let new = try makeDevice()
        new.profile.useHealthSync = false
        try exchange(old, new)
        new.sync(at: start + 60)

        XCTAssertEqual(new.profile.dailyCalorieTarget, 1_880)
        XCTAssertEqual(new.profile.customWaterTargetMl, 2_100)
        XCTAssertTrue(new.profile.tracksWater)
        XCTAssertTrue(new.profile.hasCompletedQuickStart)
        XCTAssertTrue(ProfileStore.hasDefaultBody(new.profile))
        XCTAssertFalse(new.profile.useHealthSync)
        XCTAssertEqual(old.profile.age, 34)
    }

    func testChangesGoBothWaysAndDifferentSettingsBothSurvive() throws {
        let a = try makeDevice(), b = try makeDevice()
        a.profile.dailyCalorieTarget = 1_880
        a.sync(at: start)
        try exchange(a, b)
        b.sync(at: start + 1)

        // Changed on both before either synced.
        a.profile.dailyCalorieTarget = 2_100
        b.profile.tracksWater = true
        a.sync(at: start + 10)
        try exchange(a, b)
        b.sync(at: start + 20)
        try exchange(a, b)
        a.sync(at: start + 30)

        for device in [a, b] {
            XCTAssertEqual(device.profile.dailyCalorieTarget, 2_100)
            XCTAssertTrue(device.profile.tracksWater)
        }
    }

    func testAnOwnWaterTargetCanBeClearedFromAnotherDevice() throws {
        let a = try makeDevice(), b = try makeDevice()
        a.profile.customWaterTargetMl = 2_100
        a.sync(at: start)
        try exchange(a, b)
        b.sync(at: start + 1)
        XCTAssertEqual(b.profile.customWaterTargetMl, 2_100)

        b.profile.customWaterTargetMl = nil
        b.sync(at: start + 2)
        try exchange(a, b)
        a.sync(at: start + 3)
        XCTAssertNil(a.profile.customWaterTargetMl)
    }

    func testAPlaceholderIsNeverSentAndNeverWins() throws {
        let skipped = try makeDevice()
        OnboardingFlowModel(mode: .firstRun, units: .metric).commitSkip(to: skipped.profile)
        skipped.defaults.set(true, forKey: OnboardingGate.startingTargetKey)
        skipped.sync(at: start)
        XCTAssertTrue(skipped.records.isEmpty)

        let old = try makeDevice()
        old.profile.dailyCalorieTarget = 1_880
        old.sync(at: start)
        try exchange(old, skipped)
        skipped.sync(at: start + 60)

        XCTAssertEqual(skipped.profile.dailyCalorieTarget, 1_880)
        XCTAssertFalse(skipped.defaults.bool(forKey: OnboardingGate.startingTargetKey))
    }

    func testTwoDevicesThatTurnSyncOnApartEndUpTheSame() throws {
        let first = try makeDevice(), second = try makeDevice()
        first.profile.dailyCalorieTarget = 1_880
        second.profile.dailyCalorieTarget = 2_400
        first.sync(at: start)
        second.sync(at: start + 5)

        for round in 1...3 {
            try exchange(first, second)
            first.sync(at: start + Double(round) * 10)
            second.sync(at: start + Double(round) * 10 + 1)
        }
        XCTAssertEqual(first.profile.dailyCalorieTarget, 1_880)
        XCTAssertEqual(second.profile.dailyCalorieTarget, 1_880)
    }

    func testAnswersFromANewSetupWinOverOlderSettings() throws {
        let old = try makeDevice(), new = try makeDevice()
        old.profile.dailyCalorieTarget = 1_880
        old.sync(at: start)

        new.profile.dailyCalorieTarget = 2_250
        SettingsSync.recordSetup(at: start + 100, defaults: new.defaults)
        try exchange(old, new)
        new.sync(at: start + 101)
        try exchange(old, new)
        old.sync(at: start + 102)

        XCTAssertEqual(new.profile.dailyCalorieTarget, 2_250)
        XCTAssertEqual(old.profile.dailyCalorieTarget, 2_250)
    }

    func testSyncingAgainWritesNothing() throws {
        let device = try makeDevice()
        device.profile.dailyCalorieTarget = 1_880
        device.sync(at: start)
        let date = device.records.first?.updatedAt
        device.sync(at: start + 60)

        XCTAssertEqual(device.records.count, 1)
        XCTAssertEqual(device.records.first?.updatedAt, date)
    }

    /// Turned off, changed, and turned on again later.
    func testChangesMadeWhileSyncWasOffAreKept() throws {
        let a = try makeDevice(), b = try makeDevice()
        a.profile.dailyCalorieTarget = 1_880
        a.sync(at: start)
        try exchange(a, b)
        b.sync(at: start + 1)

        a.profile.dailyCalorieTarget = 2_000
        b.profile.nutritionGoal = .loseWeight
        b.sync(at: start + 2)
        try exchange(a, b)
        a.sync(at: start + 3)

        XCTAssertEqual(a.profile.dailyCalorieTarget, 2_000)
        XCTAssertEqual(a.profile.nutritionGoal, .loseWeight)
    }
}
