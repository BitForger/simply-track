import UserNotifications
import XCTest
@testable import simply_track

final class ReminderManagerTests: XCTestCase {
    private final class FakeCenter: ReminderNotificationCenter, @unchecked Sendable {
        var status: UNAuthorizationStatus
        var answer = true
        private(set) var prompts = 0
        private(set) var pending: [String] = []

        init(_ status: UNAuthorizationStatus) {
            self.status = status
        }

        func authorizationStatus() async -> UNAuthorizationStatus { status }

        func requestAuthorization() async throws -> Bool {
            prompts += 1
            status = answer ? .authorized : .denied
            return answer
        }

        func add(_ request: UNNotificationRequest) async throws {
            pending.append(request.identifier)
        }

        func removePending(identifier: String) {
            pending.removeAll { $0 == identifier }
        }
    }

    func testARestoredReminderIsScheduledWhenNotificationsAreAlreadyAllowed() async {
        let center = FakeCenter(.authorized)

        let status = await ReminderManager(center: center)
            .updateReminderSchedule(enabled: true, promptIfNeeded: false)

        guard case .scheduled = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.pending.count, 1)
        XCTAssertEqual(center.prompts, 0)
    }

    func testARestoredReminderNeverPromptsOnADeviceThatWasNotAsked() async {
        let center = FakeCenter(.notDetermined)
        let manager = ReminderManager(center: center)

        let status = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        guard case .notDetermined = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.prompts, 0)
        XCTAssertTrue(center.pending.isEmpty)
        let permission = await manager.permission()
        XCTAssertEqual(permission, .notAsked)
    }

    func testDeniedNotificationsScheduleNothingAndDoNotPrompt() async {
        let center = FakeCenter(.denied)

        let status = await ReminderManager(center: center)
            .updateReminderSchedule(enabled: true, promptIfNeeded: false)

        guard case .denied = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.prompts, 0)
        XCTAssertTrue(center.pending.isEmpty)
    }

    func testTheReminderSchedulesOnceNotificationsAreAllowedLater() async {
        let center = FakeCenter(.denied)
        let manager = ReminderManager(center: center)
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        center.status = .authorized
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        XCTAssertEqual(center.pending.count, 1, "Scheduling again replaces the request")
    }

    func testAskingPromptsAndSchedules() async {
        let center = FakeCenter(.notDetermined)

        let status = await ReminderManager(center: center).updateReminderSchedule(enabled: true)

        guard case .scheduled = status else { return XCTFail("\(status)") }
        XCTAssertEqual(center.prompts, 1)
        XCTAssertEqual(center.pending.count, 1)
    }

    func testTurningTheReminderOffClearsItWithoutPrompting() async {
        let center = FakeCenter(.authorized)
        let manager = ReminderManager(center: center)
        _ = await manager.updateReminderSchedule(enabled: true, promptIfNeeded: false)

        _ = await manager.updateReminderSchedule(enabled: false, promptIfNeeded: false)

        XCTAssertTrue(center.pending.isEmpty)
        XCTAssertEqual(center.prompts, 0)
    }
}
