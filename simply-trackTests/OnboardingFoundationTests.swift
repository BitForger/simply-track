import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class OnboardingFoundationTests: XCTestCase {
    private let posix = Locale(identifier: "en_US")

    // MARK: - Units

    func testUnitsFollowTheLocaleUnlessOverridden() {
        XCTAssertEqual(BodyUnits.resolve(nil, locale: Locale(identifier: "en_US")), .us)
        XCTAssertEqual(BodyUnits.resolve("", locale: Locale(identifier: "de_DE")), .metric)
        XCTAssertEqual(BodyUnits.resolve("metric", locale: Locale(identifier: "en_US")), .metric)
        XCTAssertEqual(BodyUnits.resolve("us", locale: Locale(identifier: "de_DE")), .us)
    }

    func testUSValuesSurviveTheRoundTripThroughMetricStorage() {
        for inches in BodyUnits.usHeightRange {
            XCTAssertEqual(BodyUnits.inches(fromCentimeters: BodyUnits.centimeters(fromInches: inches)), inches)
        }
        for pounds in BodyUnits.usWeightRange {
            XCTAssertEqual(BodyUnits.pounds(fromKilograms: BodyUnits.kilograms(fromPounds: pounds)), pounds)
        }
    }

    func testHeightAndWeightText() {
        XCTAssertEqual(BodyUnits.metric.heightText(centimeters: 163), "163 cm")
        XCTAssertEqual(BodyUnits.metric.weightText(kilograms: 68), "68 kg")
        XCTAssertEqual(BodyUnits.us.heightText(centimeters: 163), "5 ft 4 in")
        XCTAssertEqual(BodyUnits.us.weightText(kilograms: 68), "150 lb")
        XCTAssertEqual(
            SettingsSummary.profileValue(age: 34, heightCm: 163, weightKg: 68, units: .us, locale: posix),
            "34 · 5 ft 4 in · 150 lb"
        )
    }

    func testPaceLabelsFollowUnitsAndDeficitsDoNot() {
        XCTAssertEqual(WeightLossPace.onePoundPerWeek.title(for: .metric), "Moderate (0.5 kg a week)")
        XCTAssertEqual(WeightLossPace.onePoundPerWeek.title(for: .us), "Moderate (1 lb a week)")
        XCTAssertEqual(WeightLossPace.allCases.map(\.dailyCalorieDeficit), [250, 500, 750, 1_000])
    }

    // MARK: - First use day

    private var calendar: Calendar {
        var calendar = Calendar.gregorianSundayStart
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 9, minute: 24))!
    }

    func testFirstTrackedIndex() {
        let wednesday = date(23).timeIntervalSince1970
        func index(_ first: TimeInterval, now: Date) -> Int {
            FirstUseDay.trackedIndex(firstUseDay: first, now: now, calendar: calendar)
        }

        XCTAssertEqual(index(0, now: date(23)), 0, "no first day recorded")
        XCTAssertEqual(index(wednesday, now: date(23)), 3)
        XCTAssertEqual(index(wednesday, now: date(26)), 3)
        XCTAssertEqual(index(wednesday, now: date(28)), 0, "the next week is tracked in full")
        XCTAssertEqual(index(date(25).timeIntervalSince1970, now: date(23)), 3, "a clock moved back")
    }

    func testDaysBeforeFirstUseAreNotCountedAsMissed() {
        let summary = WeekConsistencyCalculator.summarize(
            dayTotals: [0, 0, 0, 0, 0, 0, 0],
            loggedDays: [],
            todayIndex: 3,
            dailyTarget: 1_880,
            weeklyTarget: 13_160,
            dayBonuses: [],
            firstTrackedIndex: 3
        )

        XCTAssertEqual(summary.notLoggedDays, [])
        XCTAssertEqual(summary.dayStatuses, [nil, nil, nil, nil, nil, nil, nil])
        XCTAssertEqual(summary.loggedCompletedDays, 0)
        XCTAssertEqual(summary.weekState, .fine)
    }

    func testAMealLoggedBeforeFirstUseIsStillJudged() {
        let summary = WeekConsistencyCalculator.summarize(
            dayTotals: [0, 0, 1_700, 0, 0, 0, 0],
            loggedDays: [2],
            todayIndex: 4,
            dailyTarget: 1_880,
            weeklyTarget: 13_160,
            dayBonuses: [],
            firstTrackedIndex: 3
        )

        XCTAssertEqual(summary.dayStatuses[2], .onTarget)
        XCTAssertEqual(summary.notLoggedDays, [3])
        XCTAssertEqual(summary.onTargetDays, 1)
    }

    func testBowlDescriptionLeavesOutDaysBeforeFirstUse() {
        let text = SteamTallyWeekView.accessibilityDescription(
            dailyTotals: [0, 0, 0, 0, nil, nil, nil],
            dailyLimits: Array(repeating: 1_880, count: 7),
            loggedDays: [],
            todayIndex: 3,
            firstTrackedIndex: 3,
            weekdayNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        )

        XCTAssertEqual(text, "Wednesday 0 calories")
    }

    // MARK: - Suggested foods

    private func makeContext() throws -> ModelContext {
        let schema = Schema(SimplyTrackSchemaV7.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    private func food(_ name: String, _ calories: Double, userAdded: Bool = false) -> FoodCatalogItem {
        FoodCatalogItem(name: name, defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: calories, isUserAdded: userAdded)
    }

    func testSeedsOnceAndOnlyWhenNoSuggestedFoodExists() throws {
        let context = try makeContext()
        context.insert(food("Adobo", 300, userAdded: true))

        CatalogSeeder.seedIfNeeded(in: context)
        CatalogSeeder.seedIfNeeded(in: context)

        let items = try context.fetch(FetchDescriptor<FoodCatalogItem>())
        XCTAssertEqual(items.count, FoodCatalogSeed.defaults.count + 1)
    }

    func testDuplicateSuggestionsAreRemovedAndYourFoodsAreNot() throws {
        let context = try makeContext()
        [food("Rice", 200), food("rice", 200), food("Rice", 250), food("Rice", 200, userAdded: true), food("Rice", 200, userAdded: true)]
            .forEach(context.insert)

        CatalogSeeder.removeDuplicateSuggestions(in: context)

        let items = try context.fetch(FetchDescriptor<FoodCatalogItem>())
        XCTAssertEqual(items.filter { !$0.isUserAdded }.count, 2)
        XCTAssertEqual(items.filter(\.isUserAdded).count, 2)
    }

    // MARK: - iCloud check

    func testSlowICloudCheckCountsAsNotFound() async {
        let started = Date.now
        let found = await ICloudRestoreDetector.firstAnswer(within: .milliseconds(100)) {
            try? await Task.sleep(for: .seconds(5))
            return true
        }

        XCTAssertFalse(found)
        XCTAssertLessThan(Date.now.timeIntervalSince(started), 2)
    }

    func testQuickICloudCheckAnswers() async {
        let found = await ICloudRestoreDetector.firstAnswer(within: .seconds(2)) { true }
        XCTAssertTrue(found)
    }

    func testReminderTimeFollowsTheLocale() {
        XCTAssertEqual(ReminderManager.reminderTimeText(locale: Locale(identifier: "de_DE")), "20:00")
        XCTAssertTrue(ReminderManager.reminderTimeText(locale: posix).hasPrefix("8:00"))
    }
}
