import SwiftData
import UserNotifications
import XCTest
@testable import simply_track

private typealias FakeCenter = ReminderManagerTests.FakeCenter

private func gregorian(_ zone: String = "UTC") -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
}

private func date(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 6, calendar: Calendar = gregorian()) -> Date {
    calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
}

private func onSchedule(start: Int = 9 * 60, end: Int = 20 * 60, max: Int = 4) -> WaterReminderSchedule {
    var schedule = WaterReminderSchedule()
    schedule.isOn = true
    schedule.setStart(start)
    schedule.setEnd(end)
    schedule.setMaxPerDay(max)
    return schedule
}

final class WaterReminderScheduleTests: XCTestCase {
    func testDefaultsAreOffFromNineToEightFourTimes() {
        let schedule = WaterReminderSchedule(data: nil)

        XCTAssertFalse(schedule.isOn)
        XCTAssertEqual(schedule.startMinutes, 9 * 60)
        XCTAssertEqual(schedule.endMinutes, 20 * 60)
        XCTAssertEqual(schedule.maxPerDay, 4)
        // 11:10, 13:25, 15:35, 17:50
        XCTAssertEqual(schedule.checkpoints, [670, 805, 935, 1_070])
        XCTAssertEqual(WaterReminderSchedule(data: Data("junk".utf8)), WaterReminderSchedule())
    }

    func testTheWindowIsAtLeastTwoHoursAndStaysInTheDay() {
        var schedule = WaterReminderSchedule()
        schedule.setEnd(9 * 60 + 30)
        XCTAssertEqual(schedule.endMinutes, 11 * 60)

        schedule.setStart(15 * 60)
        XCTAssertEqual(schedule.endMinutes, 17 * 60)

        schedule.setStart(23 * 60)
        XCTAssertEqual(schedule.startMinutes, 24 * 60 - 1 - 120)
        XCTAssertEqual(schedule.endMinutes, 24 * 60 - 1)
    }

    func testMaxPerDayIsClampedAndCheckpointsStayInside() {
        var schedule = onSchedule(start: 600, end: 720, max: 20)
        XCTAssertEqual(schedule.maxPerDay, 6)
        XCTAssertEqual(schedule.checkpoints.count, 6)
        XCTAssertEqual(schedule.checkpoints, schedule.checkpoints.sorted())
        XCTAssertEqual(Set(schedule.checkpoints).count, 6)
        XCTAssertTrue(schedule.checkpoints.allSatisfy { $0 > 600 && $0 < 720 && $0 % 5 == 0 })

        schedule.setMaxPerDay(0)
        XCTAssertEqual(schedule.maxPerDay, 2)
    }

    func testItIsSaved() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WaterReminderScheduleTests"))
        defaults.removePersistentDomain(forName: "WaterReminderScheduleTests")
        let schedule = onSchedule(start: 480, end: 1_260, max: 6)

        schedule.save(to: defaults)

        XCTAssertEqual(WaterReminderSchedule.load(from: defaults), schedule)
    }
}

final class WaterReminderPlannerTests: XCTestCase {
    /// Checkpoints at 11:00, 13:00, 15:00 and 17:00, so 2,000 mL expects 400, 800, 1,200 and 1,600.
    private let schedule = onSchedule(start: 9 * 60, end: 19 * 60)

    private func plan(
        _ now: Date,
        _ drinks: [WaterDrink] = [],
        target: Double = 2_000,
        units: BodyUnits = .metric,
        schedule: WaterReminderSchedule? = nil,
        calendar: Calendar = gregorian()
    ) -> [PlannedWaterReminder] {
        WaterReminderPlanner.plan(
            schedule: schedule ?? self.schedule, now: now, drinks: drinks,
            target: target, units: units, calendar: calendar
        )
    }

    private func todayHours(_ reminders: [PlannedWaterReminder]) -> [Int] {
        reminders.filter { $0.dateComponents.day == 10 }.compactMap(\.dateComponents.hour)
    }

    private func drink(_ milliliters: Double, _ hour: Int, _ minute: Int = 0) -> WaterDrink {
        WaterDrink(milliliters: milliliters, date: date(10, hour, minute))
    }

    func testBehindKeepsEveryCheckpointThatIsFarEnoughBehind() {
        let reminders = plan(date(10, 8))

        XCTAssertEqual(todayHours(reminders), [11, 13, 15, 17])
        XCTAssertEqual(reminders.first?.title, "A glass of water would help")
        XCTAssertEqual(reminders.first?.body, "About 400 mL keeps you on pace.")
        XCTAssertEqual(reminders.first?.identifier, "water-reminder-20270610-0")
    }

    func testOnPaceSkipsTodaysEarlierCheckpoints() {
        XCTAssertEqual(todayHours(plan(date(10, 10), [drink(900, 8)])), [15, 17])
    }

    func testMetLeavesNothingToday() {
        let reminders = plan(date(10, 10), [drink(900, 7), drink(1_100, 9)], target: 2_000)

        XCTAssertEqual(todayHours(reminders), [])
        XCTAssertEqual(reminders.count, 8, "The next two days stay")
    }

    func testExactlyTheSlackBehindStaysQuiet() {
        XCTAssertEqual(todayHours(plan(date(10, 10), [drink(150, 8)])), [13, 15, 17])
        XCTAssertEqual(todayHours(plan(date(10, 10), [drink(149, 8)])), [11, 13, 15, 17])
    }

    func testPastCheckpointsAreLeftOut() {
        XCTAssertEqual(todayHours(plan(date(10, 13))), [15, 17])
        XCTAssertEqual(todayHours(plan(date(10, 18))), [])
    }

    func testALitreWithinAnHourPausesForAnHour() {
        let drinks = [drink(500, 10, 10), drink(500, 10, 40)]
        // Behind at 11:00 for a large target, but 11:00 is inside the hour after 10:40.
        XCTAssertEqual(todayHours(plan(date(10, 10, 45), drinks, target: 8_000)), [13, 15, 17])
    }

    func testDrinksMoreThanAnHourApartDoNotPause() {
        let drinks = [drink(500, 9, 30), drink(500, 10, 40)]

        XCTAssertEqual(todayHours(plan(date(10, 10, 45), drinks, target: 8_000)), [11, 13, 15, 17])
    }

    func testACheckpointExactlyAnHourAfterIsKept() {
        XCTAssertEqual(todayHours(plan(date(10, 10, 5), [drink(1_000, 10)], target: 8_000)), [11, 13, 15, 17])
    }

    func testTheNextTwoDaysHaveEveryCheckpoint() {
        let later = plan(date(10, 20)).filter { $0.dateComponents.day != 10 }

        XCTAssertEqual(later.compactMap(\.dateComponents.day), [11, 11, 11, 11, 12, 12, 12, 12])
        XCTAssertEqual(Set(later.map(\.body)), ["A glass now keeps you on pace."])
        XCTAssertEqual(later.last?.identifier, "water-reminder-20270612-3")
    }

    func testTheAmountIsRoundedAndCapped() {
        XCTAssertEqual(WaterReminderPlanner.amountText(420, units: .metric), "400 mL")
        XCTAssertEqual(WaterReminderPlanner.amountText(3_000, units: .metric), "500 mL")
        XCTAssertEqual(WaterReminderPlanner.amountText(400, units: .us), "14 fl oz")
        XCTAssertEqual(WaterReminderPlanner.amountText(3_000, units: .us), "16 fl oz")
        XCTAssertEqual(plan(date(10, 16)).first?.body, "About 500 mL keeps you on pace.")
    }

    func testOffSchedulesNothing() {
        XCTAssertTrue(plan(date(10, 8), schedule: WaterReminderSchedule()).isEmpty)
    }

    func testDaylightSavingKeepsWallClockTimes() {
        let calendar = gregorian("America/New_York")
        // Clocks go forward on March 14, 2027.
        let now = date(13, 21, month: 3, calendar: calendar)

        let reminders = plan(now, calendar: calendar)

        XCTAssertEqual(reminders.compactMap(\.dateComponents.hour), [11, 13, 15, 17, 11, 13, 15, 17])
        XCTAssertEqual(reminders.first?.fireDate, date(14, 11, month: 3, calendar: calendar))
    }

    func testASkippedHourDoesNotRepeatATime() {
        let calendar = gregorian("America/New_York")
        let night = onSchedule(start: 60, end: 240, max: 6)

        let times = plan(date(13, 21, month: 3, calendar: calendar), schedule: night, calendar: calendar)
            .filter { $0.dateComponents.day == 14 }
            .map(\.fireDate)

        XCTAssertEqual(Set(times).count, times.count)
        XCTAssertEqual(times, times.sorted())
    }
}

final class WaterReminderManagerTests: XCTestCase {
    private func input(on: Bool = true, drinks: [WaterDrink] = [], units: BodyUnits = .metric) -> WaterReminderInput {
        var schedule = onSchedule()
        schedule.isOn = on
        return WaterReminderInput(
            schedule: schedule, now: date(10, 8), drinks: drinks,
            target: 2_000, units: units, calendar: gregorian()
        )
    }

    private func meal(_ center: FakeCenter) async {
        _ = await ReminderManager(center: center, loadSchedule: { ReminderSchedule() })
            .updateReminderSchedule(enabled: true, promptIfNeeded: false)
    }

    private func water(_ center: FakeCenter) -> [String] {
        center.pending.filter { $0.hasPrefix("water-reminder-") }
    }

    func testItSchedulesOneShotsAndLeavesMealsAlone() async {
        let center = FakeCenter(.authorized)
        await meal(center)
        let manager = WaterReminderManager(center: center)

        await manager.update(input())

        XCTAssertEqual(water(center).count, 12)
        XCTAssertTrue(center.pending.contains("daily-calorie-log-reminder"))
        let request = center.requests.last
        XCTAssertEqual(request?.content.categoryIdentifier, "water-reminder")
        XCTAssertEqual((request?.trigger as? UNCalendarNotificationTrigger)?.repeats, false)
        XCTAssertEqual(center.categories.first?.actions.map(\.title), ["Log 250 mL", "Log 500 mL"])
    }

    func testUnchangedRemindersAreNotAddedAgainAndUnneededOnesGo() async {
        let center = FakeCenter(.authorized)
        let manager = WaterReminderManager(center: center)
        await manager.update(input())
        let adds = center.adds

        await manager.update(input())
        XCTAssertEqual(center.adds, adds)

        await manager.update(input(drinks: [WaterDrink(milliliters: 2_000, date: date(10, 7))]))
        XCTAssertEqual(water(center).count, 8)
    }

    func testOffAndNotTrackingRemoveWaterOnly() async {
        let center = FakeCenter(.authorized)
        await meal(center)
        let manager = WaterReminderManager(center: center)

        for off in [input(on: false), nil] {
            await manager.update(input())
            await manager.update(off)
            XCTAssertEqual(center.pending, ["daily-calorie-log-reminder"])
        }
    }

    func testRevokedPermissionRemovesThemWithoutPrompting() async {
        let center = FakeCenter(.authorized)
        let manager = WaterReminderManager(center: center)
        await manager.update(input())

        center.status = .denied
        await manager.update(input())

        XCTAssertTrue(center.pending.isEmpty)
        XCTAssertEqual(center.prompts, 0)
    }

    func testItPromptsOnlyWhenTold() async {
        let center = FakeCenter(.notDetermined)
        let manager = WaterReminderManager(center: center)

        let quiet = await manager.update(input())
        guard case .notDetermined = quiet else { return XCTFail("\(quiet)") }
        XCTAssertEqual(center.prompts, 0)
        XCTAssertTrue(center.pending.isEmpty)

        let asked = await manager.update(input(), promptIfNeeded: true)
        guard case .scheduled = asked else { return XCTFail("\(asked)") }
        XCTAssertEqual(center.prompts, 1)
    }

    func testOverlappingUpdatesEndWithTheNewest() async {
        let center = FakeCenter(.authorized)
        let manager = WaterReminderManager(center: center)
        let full = input()

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<10 {
                group.addTask { await manager.update(full) }
            }
        }
        async let first: WaterReminderManager.Status = manager.update(full)
        async let second: WaterReminderManager.Status = manager.update(nil)
        _ = await first
        _ = await second
        await manager.update(nil)

        XCTAssertTrue(center.pending.isEmpty)
    }

    func testActionIdentifiersCarryTheAmount() {
        for units in BodyUnits.allCases {
            let actions = WaterReminderAction.category(units: units).actions
            XCTAssertEqual(
                actions.map { WaterReminderAction.milliliters(fromIdentifier: $0.identifier) },
                WaterVolume.quickAmounts(units)
            )
            XCTAssertTrue(actions.allSatisfy { $0.options.isEmpty })
        }
        XCTAssertEqual(
            WaterReminderAction.category(units: .us).actions.map(\.title),
            ["Log 8 fl oz", "Log 16 fl oz"]
        )
        XCTAssertNil(WaterReminderAction.milliliters(fromIdentifier: UNNotificationDefaultActionIdentifier))
        XCTAssertNil(WaterReminderAction.milliliters(fromIdentifier: "water-log:abc"))
        XCTAssertNil(WaterReminderAction.milliliters(fromIdentifier: "water-log:-5"))
    }
}

@MainActor
final class WaterReminderActionTests: XCTestCase {
    private var container: ModelContainer!
    private var defaults: UserDefaults!
    private let now = Date.now

    override func setUp() async throws {
        let schema = Schema(SimplyTrackSchemaV8.models)
        container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        defaults = try XCTUnwrap(UserDefaults(suiteName: "WaterReminderActionTests"))
        defaults.removePersistentDomain(forName: "WaterReminderActionTests")
        onSchedule().save(to: defaults)
    }

    private func addProfile(tracksWater: Bool) {
        container.mainContext.insert(UserProfile(tracksWater: tracksWater))
    }

    private func entries() throws -> [WaterEntry] {
        try container.mainContext.fetch(FetchDescriptor<WaterEntry>())
    }

    private func handle(
        _ action: String,
        center: FakeCenter = FakeCenter(.authorized),
        widgetStore: WaterWidgetStore = WaterWidgetStore(directory: nil)
    ) async -> Bool {
        await WaterReminderRefresh.handleAction(
            action, context: container.mainContext,
            manager: WaterReminderManager(center: center),
            widgets: WaterWidgetSync(store: widgetStore, reload: {}),
            now: now, defaults: defaults
        )
    }

    func testAButtonCountsWaitingWidgetLogsAndUpdatesTheWidget() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WaterWidgetStore(directory: directory)
        addProfile(tracksWater: true)
        store.inbox.append(WaterInbox.Log(id: UUID(), milliliters: 250, date: now))

        _ = await handle(WaterReminderAction.identifier(milliliters: 500), widgetStore: store)

        XCTAssertEqual(try entries().map(\.milliliters).sorted(), [250, 500])
        XCTAssertTrue(store.inbox.pending().isEmpty)
        XCTAssertEqual(store.snapshot()?.totalMl, 750)
    }

    func testAButtonLogsItsAmountAndPlansAgain() async throws {
        addProfile(tracksWater: true)
        let center = FakeCenter(.authorized)

        let logged = await handle(WaterReminderAction.identifier(milliliters: 500), center: center)

        XCTAssertTrue(logged)
        XCTAssertEqual(try entries().map(\.milliliters), [500])
        XCTAssertEqual(try entries().first?.consumedAt, now)
        XCTAssertFalse(container.mainContext.hasChanges)
        XCTAssertFalse(center.pending.isEmpty)
        XCTAssertEqual(center.prompts, 0)
    }

    func testNothingIsLoggedWithWaterOffOrWithoutAProfile() async throws {
        let action = WaterReminderAction.identifier(milliliters: 250)

        let withoutProfile = await handle(action)
        addProfile(tracksWater: false)
        let off = await handle(action)

        XCTAssertFalse(withoutProfile)
        XCTAssertFalse(off)
        XCTAssertTrue(try entries().isEmpty)
    }

    func testAPlainTapLogsNothing() async throws {
        addProfile(tracksWater: true)

        let logged = await handle(UNNotificationDefaultActionIdentifier)

        XCTAssertFalse(logged)
        XCTAssertTrue(try entries().isEmpty)
    }

    func testTodaysActiveEnergyRaisesTheTargetUsedForPlanning() throws {
        let profile = UserProfile(tracksWater: true, adjustsWaterForActivity: true)
        container.mainContext.insert(profile)
        let before = try XCTUnwrap(WaterReminderRefresh.input(context: container.mainContext, now: now, defaults: defaults))

        WaterReminderRefresh.recordActiveCalories(1_500, now: now, defaults: defaults)
        let after = try XCTUnwrap(WaterReminderRefresh.input(context: container.mainContext, now: now, defaults: defaults))

        XCTAssertGreaterThan(after.target, before.target)
    }
}
