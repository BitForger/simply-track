import UserNotifications
import XCTest
@testable import simply_track

final class ReminderManagerTests: XCTestCase {
    final class FakeCenter: ReminderNotificationCenter, @unchecked Sendable {
        var status: UNAuthorizationStatus
        var answer = true
        private(set) var prompts = 0
        var addError: Error?
        private(set) var requests: [UNNotificationRequest] = []
        var pending: [String] { requests.map(\.identifier) }

        init(_ status: UNAuthorizationStatus) {
            self.status = status
        }

        func authorizationStatus() async -> UNAuthorizationStatus { status }

        func requestAuthorization() async throws -> Bool {
            prompts += 1
            status = answer ? .authorized : .denied
            return answer
        }

        private(set) var adds = 0
        private(set) var categories: Set<UNNotificationCategory> = []

        func add(_ request: UNNotificationRequest) async throws {
            if let addError, !requests.isEmpty { throw addError }
            // Like iOS, the same identifier replaces.
            removePending(identifier: request.identifier)
            requests.append(request)
            adds += 1
        }

        func pendingRequests() async -> [UNNotificationRequest] { requests }

        func setCategories(_ categories: Set<UNNotificationCategory>) {
            self.categories = categories
        }

        func removePending(identifier: String) {
            requests.removeAll { $0.identifier == identifier }
        }
    }

    func testARestoredReminderIsScheduledWhenNotificationsAreAlreadyAllowed() async {
        let center = FakeCenter(.authorized)

        let status = await ReminderManager(center: center, loadSchedule: { ReminderSchedule() })
            .updateReminderSchedule(enabled: true, promptIfNeeded: false)

        guard case .scheduled = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.pending.count, 1)
        XCTAssertEqual(center.prompts, 0)
    }

    func testARestoredReminderNeverPromptsOnADeviceThatWasNotAsked() async {
        let center = FakeCenter(.notDetermined)
        let manager = ReminderManager(center: center, loadSchedule: { ReminderSchedule() })

        let status = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        guard case .notDetermined = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.prompts, 0)
        XCTAssertTrue(center.pending.isEmpty)
        let permission = await manager.permission()
        XCTAssertEqual(permission, .notAsked)
    }

    func testDeniedNotificationsScheduleNothingAndDoNotPrompt() async {
        let center = FakeCenter(.denied)

        let status = await ReminderManager(center: center, loadSchedule: { ReminderSchedule() })
            .updateReminderSchedule(enabled: true, promptIfNeeded: false)

        guard case .denied = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.prompts, 0)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testTheReminderSchedulesOnceNotificationsAreAllowedLater() async {
        let center = FakeCenter(.denied)
        let manager = ReminderManager(center: center, loadSchedule: { ReminderSchedule() })
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        center.status = .authorized
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        XCTAssertEqual(center.pending.count, 1, "Scheduling again replaces the request")
    }

    func testAskingPromptsAndSchedules() async {
        let center = FakeCenter(.notDetermined)

        let status = await ReminderManager(center: center, loadSchedule: { ReminderSchedule() }).updateReminderSchedule(enabled: true)

        guard case .scheduled = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.prompts, 1)
        XCTAssertEqual(center.pending.count, 1)
    }

    func testTurningTheReminderOffClearsItWithoutPrompting() async {
        let center = FakeCenter(.authorized)
        let manager = ReminderManager(center: center, loadSchedule: { ReminderSchedule() })
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        _ = await manager.updateReminderSchedule(enabled: false, promptIfNeeded: false)

        XCTAssertTrue(center.pending.isEmpty)
        XCTAssertEqual(center.prompts, 0)
    }

    func testEachMealThatIsOnIsScheduledAtItsTime() async throws {
        let center = FakeCenter(.authorized)
        var schedule = ReminderSchedule()
        schedule.setOn(true, for: .lunch)
        schedule.setTime(try time(13, 5), for: .lunch)
        let saved = schedule

        _ = await ReminderManager(center: center, loadSchedule: { saved }).updateReminderSchedule(enabled: true)

        let times = center.requests.map { ($0.trigger as? UNCalendarNotificationTrigger)?.dateComponents }
        XCTAssertEqual(center.pending, ["daily-calorie-log-reminder-lunch", "daily-calorie-log-reminder"])
        XCTAssertEqual(times.map { $0?.hour }, [13, 20])
        XCTAssertEqual(times.map { $0?.minute }, [5, 0])
    }

    func testAMealTurnedOffIsRemoved() async throws {
        let center = FakeCenter(.authorized)
        let defaults = try makeDefaults()
        let suite = suiteName
        let manager = ReminderManager(center: center, loadSchedule: {
            .load(from: UserDefaults(suiteName: suite) ?? .standard)
        })
        var schedule = ReminderSchedule()
        schedule.setOn(true, for: .breakfast)
        schedule.save(to: defaults)
        _ = await manager.updateReminderSchedule(enabled: true)
        XCTAssertEqual(center.pending.count, 2)

        schedule.setOn(false, for: .evening)
        schedule.save(to: defaults)
        _ = await manager.updateReminderSchedule(enabled: true)

        XCTAssertEqual(center.pending, ["daily-calorie-log-reminder-breakfast"])
    }

    func testAFailureLeavesNothingScheduled() async {
        let center = FakeCenter(.authorized)
        center.addError = CocoaError(.featureUnsupported)
        var schedule = ReminderSchedule()
        schedule.setOn(true, for: .lunch)
        let saved = schedule

        let status = await ReminderManager(center: center, loadSchedule: { saved })
            .updateReminderSchedule(enabled: true)

        guard case .error = status else { return XCTFail("\(status)") }
        XCTAssertTrue(center.pending.isEmpty)
    }

    // MARK: - Schedule

    func testScheduleStartsWithOnlyEveningAtEight() throws {
        let schedule = ReminderSchedule.load(from: try makeDefaults())

        XCTAssertEqual(schedule.enabledMeals, [.evening])
        XCTAssertEqual(schedule.minutes(for: .evening), 20 * 60)
        XCTAssertEqual(ReminderSchedule(data: Data("junk".utf8)), ReminderSchedule())
    }

    func testScheduleIsSavedAndKeepsTheTimeOfAMealThatIsOff() throws {
        let defaults = try makeDefaults()
        var schedule = ReminderSchedule()
        schedule.setTime(try time(21, 15), for: .evening)
        schedule.setOn(false, for: .evening)
        schedule.save(to: defaults)

        var loaded = ReminderSchedule.load(from: defaults)
        XCTAssertEqual(loaded.enabledMeals, [])
        loaded.ensureOneIsOn()
        XCTAssertEqual(loaded.enabledMeals, [.evening])
        XCTAssertEqual(loaded.minutes(for: .evening), 21 * 60 + 15)
        XCTAssertEqual(loaded.time(for: .evening), try time(21, 15))
    }

    func testTimesTextIsInTimeOrder() throws {
        var schedule = ReminderSchedule()
        schedule.setOn(true, for: .lunch)
        schedule.setTime(try time(7, 0), for: .evening)

        XCTAssertEqual(schedule.timesText(locale: Locale(identifier: "en_GB")), "7:00 and 12:30")
    }

    private let suiteName = "ReminderManagerTests"

    private func makeDefaults() throws -> UserDefaults {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private func time(_ hour: Int, _ minute: Int) throws -> Date {
        try XCTUnwrap(Calendar.current.date(
            bySettingHour: hour, minute: minute, second: 0, of: Date(timeIntervalSinceReferenceDate: 0)
        ))
    }
}
