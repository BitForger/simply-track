import XCTest
@testable import simply_track

@MainActor
final class SyncStatusTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()
    private let locale = Locale(identifier: "en_GB")

    private func date(day: Int, hour: Int = 9, minute: Int = 24) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private var now: Date { date(day: 20, hour: 15, minute: 0) }

    private func makeDefaults() -> UserDefaults {
        let name = "SyncStatusTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    // MARK: - Phase precedence

    private func phase(
        useSync: Bool = true,
        access: Bool = true,
        operations: Int = 0,
        success: Date? = nil,
        error: String? = nil
    ) -> HealthSyncPhase {
        HealthKitSyncCoordinator.phase(
            useHealthSync: useSync,
            hasAccess: access,
            activeOperations: operations,
            lastSuccess: success,
            lastError: error
        )
    }

    func testPhaseIsOffWhenSyncIsOffWhateverElseIsTrue() {
        XCTAssertEqual(phase(useSync: false, access: false, operations: 2, success: now, error: "x"), .off)
    }

    func testPhaseNeedsAccessBeatsSyncingFailedAndSynced() {
        XCTAssertEqual(phase(access: false, operations: 1, success: now, error: "x"), .needsAccess)
    }

    func testPhaseSyncingBeatsFailedAndSynced() {
        XCTAssertEqual(phase(operations: 1, success: now, error: "x"), .syncing)
    }

    func testPhaseFailedKeepsLastSuccess() {
        XCTAssertEqual(phase(success: now, error: "x"), .failed(lastSuccess: now))
        XCTAssertEqual(phase(error: "x"), .failed(lastSuccess: nil))
    }

    func testPhaseSyncedAndNeverSynced() {
        XCTAssertEqual(phase(success: now), .synced(now))
        XCTAssertEqual(phase(), .neverSynced)
    }

    // MARK: - Coordinator state

    func testLastSuccessfulSyncPersistsAcrossCoordinators() {
        let defaults = makeDefaults()
        let stamp = Date(timeIntervalSince1970: 1_800_000_000)

        let first = HealthKitSyncCoordinator(defaults: defaults)
        XCTAssertNil(first.lastSuccessfulSyncAt)
        first.recordSuccess(at: stamp)

        let second = HealthKitSyncCoordinator(defaults: defaults)
        XCTAssertEqual(second.lastSuccessfulSyncAt, stamp)
        XCTAssertNil(second.lastErrorDescription)
    }

    func testErrorPersistsAndClearsOnNextSuccess() {
        let defaults = makeDefaults()
        let first = HealthKitSyncCoordinator(defaults: defaults)
        first.recordFailure("Health is locked")

        XCTAssertEqual(HealthKitSyncCoordinator(defaults: defaults).lastErrorDescription, "Health is locked")

        first.recordSuccess(at: now)
        XCTAssertNil(first.lastErrorDescription)
        XCTAssertNil(HealthKitSyncCoordinator(defaults: defaults).lastErrorDescription)
    }

    func testInitRemovesTheRetiredStatusMessage() {
        let defaults = makeDefaults()
        defaults.set("Last sync: 9:41 AM", forKey: "lastHealthKitSyncMessage")

        _ = HealthKitSyncCoordinator(defaults: defaults)

        XCTAssertNil(defaults.string(forKey: "lastHealthKitSyncMessage"))
    }

    func testCoordinatorPhaseOffWhenSyncIsOff() {
        let coordinator = HealthKitSyncCoordinator(defaults: makeDefaults())
        XCTAssertEqual(coordinator.phase(useHealthSync: false), .off)
    }

    // MARK: - Text

    private func home(_ phase: HealthSyncPhase) -> String {
        SyncStatusFormatter.homeValue(for: phase, now: now, calendar: calendar, locale: locale)
    }

    func testHomeValueForEachPhase() {
        XCTAssertEqual(home(.off), "Off")
        XCTAssertEqual(home(.needsAccess), "Needs access")
        XCTAssertEqual(home(.syncing), "Syncing…")
        XCTAssertEqual(home(.neverSynced), "Not yet")
        XCTAssertEqual(home(.failed(lastSuccess: now)), "Couldn't sync")
    }

    func testHomeValueForSyncedTodayYesterdayAndEarlier() {
        XCTAssertEqual(home(.synced(date(day: 20))), "09:24")
        XCTAssertEqual(home(.synced(date(day: 19, hour: 23, minute: 59))), "Yesterday")
        XCTAssertEqual(home(.synced(date(day: 18))), "18 Dec")
    }

    func testLastSyncedText() {
        func text(_ date: Date?) -> String {
            SyncStatusFormatter.lastSyncedText(date, now: now, calendar: calendar, locale: locale)
        }
        XCTAssertEqual(text(date(day: 20)), "Today, 09:24")
        XCTAssertEqual(text(date(day: 19, hour: 21, minute: 10)), "Yesterday, 21:10")
        XCTAssertEqual(text(date(day: 18, hour: 21, minute: 10)), "18 Dec, 21:10")
        XCTAssertEqual(text(nil), "Never")
    }
}
