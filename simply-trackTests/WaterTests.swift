import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class WaterTargetCalculatorTests: XCTestCase {
    private func turnover(_ temperature: Double, _ humidity: Double) -> Double {
        WaterTargetCalculator.waterTurnover(
            activityMultiplier: 1.75, weightKg: 70, sex: .male, age: 20,
            temperatureC: temperature, humidityPercent: humidity
        )
    }

    private func man() -> UserProfile { UserProfile() }

    private func target(_ profile: UserProfile, calories: Double = 0) -> WaterTarget {
        WaterTargetCalculator.target(for: profile, activeCaloriesToday: calories, weather: nil)
    }

    /// The kcal the activity level already implies.
    private func usualCalories(_ profile: UserProfile) -> Double {
        profile.estimatedBMR() * (profile.activityMultiplier - 1.1)
    }

    func testTurnoverMatchesThePaperExample() {
        XCTAssertEqual(turnover(10, 50), 3_184, accuracy: 1)
    }

    func testBaseForThePlanExamples() {
        XCTAssertEqual(target(man()).base, 2_250)
        XCTAssertEqual(target(UserProfile(sexRawValue: "female", weightKg: 60)).base, 1_850)
        XCTAssertEqual(target(UserProfile(sexRawValue: "female", weightKg: 60, activityMultiplier: 1.55)).base, 1_950)
        XCTAssertEqual(target(UserProfile(age: 25, weightKg: 85, activityMultiplier: 1.9)).base, 2_700)
    }

    func testHeatAddsTheDifferenceFromMild() {
        let profile = man()
        XCTAssertEqual(target(profile).heat, 0)

        profile.waterClimate = .warm
        XCTAssertEqual(target(profile), WaterTarget(base: 2_250, heat: 500, activity: 0, isCustom: false, total: 2_750))
    }

    func testSweatScalesTheAdditionsOnly() {
        let profile = man()
        profile.waterClimate = .warm

        profile.sweatLevel = .light
        XCTAssertEqual(target(profile).heat, 350)
        profile.sweatLevel = .heavy
        XCTAssertEqual(target(profile).heat, 750)
        XCTAssertEqual(target(profile).base, 2_250)
    }

    func testActivityCountsOnlyAboveTheUsualAmount() {
        let profile = man()
        let usual = usualCalories(profile)
        XCTAssertEqual(target(profile, calories: usual + 300).activity, 0, "switch off")

        profile.adjustsWaterForActivity = true
        XCTAssertEqual(target(profile, calories: usual).activity, 0)
        XCTAssertEqual(target(profile, calories: usual - 200).activity, 0)
        XCTAssertEqual(target(profile, calories: usual + 300).activity, 300)

        profile.sweatLevel = .heavy
        XCTAssertEqual(target(profile, calories: usual + 300).activity, 450)
    }

    func testAdditionsAreCappedAndActivityGivesWayFirst() {
        let profile = man()
        profile.waterClimate = .hotAndHumid
        profile.sweatLevel = .heavy
        profile.adjustsWaterForActivity = true

        let result = target(profile, calories: 4_000)
        let heatAlone = target(profile).heat

        XCTAssertEqual(result.heat, heatAlone)
        XCTAssertEqual(result.heat + result.activity, 1_500)
        XCTAssertEqual(result.total, result.base + 1_500)
    }

    func testBaseNeverDropsBelowOneLiter() {
        let profile = UserProfile(age: 90, sexRawValue: "female", weightKg: 35, activityMultiplier: 1.0)
        XCTAssertGreaterThanOrEqual(target(profile).base, 1_000)
    }

    func testOwnNumberWinsAndThePartsStayFilledIn() {
        let profile = man()
        profile.waterClimate = .warm
        profile.customWaterTargetMl = 1_800

        XCTAssertEqual(target(profile), WaterTarget(base: 2_250, heat: 500, activity: 0, isCustom: true, total: 1_800))
    }

    func testOwnNumberIsClampedInEitherUnit() {
        XCTAssertEqual(WaterTargetCalculator.customTarget(fromInput: "2,400", units: .metric), 2_400)
        XCTAssertEqual(WaterTargetCalculator.customTarget(fromInput: "200", units: .metric), 1_000)
        XCTAssertEqual(WaterTargetCalculator.customTarget(fromInput: "9000", units: .metric), 5_000)
        XCTAssertEqual(WaterTargetCalculator.customTarget(fromInput: "100", units: .us), 2_957.35)
        XCTAssertEqual(WaterTargetCalculator.customTarget(fromInput: "20", units: .us), 1_000)
        XCTAssertNil(WaterTargetCalculator.customTarget(fromInput: "", units: .metric))
    }

    func testDailyTotalStopsAtMidnight() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let midnight = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23))!
        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: midnight)!
        let entries = [
            WaterEntry(milliliters: 100, consumedAt: midnight.addingTimeInterval(-1)),
            WaterEntry(milliliters: 250, consumedAt: midnight),
            WaterEntry(milliliters: 500, consumedAt: nextMidnight.addingTimeInterval(-1)),
            WaterEntry(milliliters: 900, consumedAt: nextMidnight)
        ]

        XCTAssertEqual(WaterTargetCalculator.dailyTotal(from: entries, on: midnight, calendar: calendar), 750)
    }
}

final class WaterVolumeTests: XCTestCase {
    private let locale = Locale(identifier: "en_US")

    func testText() {
        XCTAssertEqual(WaterVolume.text(milliliters: 1_250, units: .metric, locale: locale), "1,250 mL")
        XCTAssertEqual(WaterVolume.text(milliliters: 1_250, units: .us, locale: locale), "42 fl oz")
        XCTAssertEqual(WaterVolume.numberText(milliliters: 1_250, units: .metric, locale: Locale(identifier: "de_DE")), "1.250")
        XCTAssertEqual(WaterVolume.spokenText(milliliters: 250, units: .metric, locale: locale), "250 milliliters")
    }

    func testConversionBothWays() {
        XCTAssertEqual(WaterVolume.milliliters(fromDisplayValue: 8, units: .us), 236.588, accuracy: 0.001)
        XCTAssertEqual(WaterVolume.milliliters(fromDisplayValue: 250, units: .metric), 250)
        for ounces in 1...170 {
            let milliliters = WaterVolume.milliliters(fromDisplayValue: Double(ounces), units: .us)
            XCTAssertEqual(WaterVolume.displayValue(milliliters: milliliters, units: .us), ounces)
        }
    }

    func testQuickAmounts() {
        XCTAssertEqual(WaterVolume.quickAmounts(.metric), [250, 500])
        XCTAssertEqual(WaterVolume.quickAmounts(.us).map { WaterVolume.displayValue(milliliters: $0, units: .us) }, [8, 16])
    }

    func testShownPartsAddUpToTheShownTotal() {
        let target = WaterTarget(base: 2_250, heat: 500, activity: 0, isCustom: false, total: 2_750)
        let parts = WaterVolume.displayParts(of: target, units: .us)

        XCTAssertEqual(parts.base + parts.heat + parts.activity, WaterVolume.displayValue(milliliters: 2_750, units: .us))
    }
}

/// An existing V7 store has to open as V8 the way the app opens it: same file, no migration plan.
@MainActor
final class WaterSchemaMigrationTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func container(_ models: [any PersistentModel.Type]) throws -> ModelContainer {
        let schema = Schema(models)
        let configuration = ModelConfiguration(
            schema: schema,
            url: directory.appendingPathComponent("default.store"),
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func writeV7Store() throws {
        let container = try container(SimplyTrackSchemaV7.models)
        let context = ModelContext(container)
        context.insert(SimplyTrackSchemaV7.FoodEntry(foodName: "Pandesal", amountDescription: "2 pieces", calories: 240))
        context.insert(SimplyTrackSchemaV7.FoodCatalogItem(
            name: "Adobo", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 300, isUserAdded: true
        ))
        context.insert(SimplyTrackSchemaV7.UserProfile(
            age: 34, sexRawValue: "female", heightCm: 163, weightKg: 68,
            dailyCalorieTarget: 1_880, weeklyCalorieTarget: 13_160,
            hasCompletedQuickStart: true, useHealthSync: false, enableReminders: true
        ))
        try context.save()
    }

    func testV7StoreOpensAsV8WithNothingLost() throws {
        try writeV7Store()

        let container = try container(SimplyTrackSchemaV8.models)
        let context = ModelContext(container)

        let entry = try XCTUnwrap(context.fetch(FetchDescriptor<FoodEntry>()).first)
        XCTAssertEqual(entry.foodName, "Pandesal")
        XCTAssertEqual(entry.calories, 240)
        let food = try XCTUnwrap(context.fetch(FetchDescriptor<FoodCatalogItem>()).first)
        XCTAssertEqual(food.name, "Adobo")
        XCTAssertTrue(food.isUserAdded)

        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        XCTAssertEqual(profiles.count, 1)
        let profile = try XCTUnwrap(profiles.first)
        XCTAssertEqual(profile.age, 34)
        XCTAssertEqual(profile.weightKg, 68)
        XCTAssertEqual(profile.dailyCalorieTarget, 1_880)
        XCTAssertTrue(profile.enableReminders)
        XCTAssertFalse(profile.tracksWater)
        XCTAssertNil(profile.customWaterTargetMl)
        XCTAssertEqual(profile.waterClimate, .mild)
        XCTAssertEqual(profile.sweatLevel, .typical)
        XCTAssertFalse(profile.adjustsWaterForActivity)
        XCTAssertFalse(profile.adjustsWaterForWeather)

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WaterEntry>()), 0)
        context.insert(WaterEntry(milliliters: 250))
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WaterEntry>()), 1)
    }

    func testDayEntriesAreThatDaysNewestFirst() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 23)))
        func entry(_ milliliters: Double, hour: Double) -> WaterEntry {
            WaterEntry(milliliters: milliliters, consumedAt: day.addingTimeInterval(hour * 3_600))
        }
        let entries = [entry(250, hour: 8), entry(500, hour: -1), entry(300, hour: 13), entry(400, hour: 24)]

        let result = WaterTargetCalculator.entries(entries, on: day, calendar: calendar)

        XCTAssertEqual(result.map(\.milliliters), [300, 250])
    }
}
