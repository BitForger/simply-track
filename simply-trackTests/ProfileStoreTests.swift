import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class ProfileStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }

    override func setUp() async throws {
        let schema = Schema(SimplyTrackSchemaV11.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: [configuration])
    }

    private func oldDefault() -> UserProfile { UserProfile() }

    private func freshDefault() -> UserProfile { UserProfile(useHealthSync: false) }

    private func finished() -> UserProfile {
        UserProfile(
            age: 34, sexRawValue: "female", heightCm: 163, weightKg: 68,
            dailyCalorieTarget: 1_880, weeklyCalorieTarget: 13_160,
            hasCompletedQuickStart: true, useHealthSync: false
        )
    }

    private func stored() throws -> [UserProfile] {
        try context.fetch(FetchDescriptor<UserProfile>())
    }

    func testCreatesOneProfileWithHealthSyncOff() throws {
        let profile = ProfileStore.current(in: context)

        XCTAssertFalse(profile.useHealthSync)
        XCTAssertEqual(try stored().count, 1)
        XCTAssertTrue(ProfileStore.current(in: context) === profile)
        XCTAssertEqual(try stored().count, 1)
    }

    func testDeduplicateNeverCreatesAProfile() throws {
        XCTAssertNil(ProfileStore.deduplicate(in: context))
        XCTAssertEqual(try stored().count, 0)
    }

    func testFinishedProfileArrivingBesideAFreshDefaultWins() throws {
        context.insert(freshDefault())
        try context.save()
        context.insert(finished())
        try context.save()

        let winner = ProfileStore.current(in: context)

        XCTAssertEqual(winner.dailyCalorieTarget, 1_880)
        XCTAssertEqual(winner.age, 34)
        XCTAssertEqual(try stored().count, 1)
    }

    func testOwnLowTargetBeatsTheLargerFactoryTarget() throws {
        context.insert(freshDefault())
        context.insert(UserProfile(dailyCalorieTarget: 1_400, weeklyCalorieTarget: 9_800, useHealthSync: false))

        let winner = ProfileStore.current(in: context)

        XCTAssertEqual(winner.dailyCalorieTarget, 1_400)
        XCTAssertEqual(try stored().count, 1)
    }

    func testEditedProfileOutranksAFinishedButEmptyOne() throws {
        let edited = UserProfile(weightKg: 90, useHealthSync: true)
        context.insert(UserProfile(
            dailyCalorieTarget: 2_000, weeklyCalorieTarget: 14_000,
            hasCompletedQuickStart: true, useHealthSync: false
        ))
        context.insert(edited)

        XCTAssertTrue(ProfileStore.current(in: context) === edited)
        XCTAssertEqual(try stored().count, 2)
    }

    func testIdenticalOldDefaultsCollapseToOne() throws {
        for _ in 0..<4 { context.insert(oldDefault()) }

        ProfileStore.current(in: context)

        XCTAssertEqual(try stored().count, 1)
        XCTAssertTrue(try XCTUnwrap(stored().first).useHealthSync)
    }

    func testTwoEditedProfilesAreBothKept() throws {
        context.insert(UserProfile(weightKg: 80))
        context.insert(finished())

        let winner = ProfileStore.current(in: context)

        XCTAssertTrue(winner.hasCompletedQuickStart)
        XCTAssertEqual(try stored().count, 2)
    }

    func testHealthTurnedOffOnTheShownProfileStaysOff() {
        let shown = freshDefault()
        let duplicate = oldDefault()

        XCTAssertTrue(ProfileStore.best(in: [shown, duplicate]) === shown)
        XCTAssertFalse(ProfileStore.isRedundant(duplicate, keeping: shown))
    }

    func testASwitchedSettingIsNeverDeleted() {
        let winner = finished()
        let changes: [(UserProfile) -> Void] = [
            { $0.enableReminders = true },
            { $0.includeActiveCaloriesInMax = true },
            { $0.autoSaveToCatalog = false },
            { $0.useHealthSync = true },
            { $0.age = 41 },
            { $0.enterBody(30, \.age) },
            { $0.activityMultiplier = 1.55 },
            { $0.nutritionGoal = .loseWeight },
            { $0.weightLossPace = .halfPoundPerWeek },
            { $0.tdeeEquation = .harrisBenedict },
            { $0.leanBodyMassKg = 55 },
            { $0.dailyCalorieTarget = 1_700 },
            { $0.weeklyCalorieTarget = 15_000 },
            { $0.tracksWater = true },
            { $0.customWaterTargetMl = 2_400 },
            { $0.waterClimate = .hot },
            { $0.sweatLevel = .heavy },
            { $0.adjustsWaterForActivity = true },
            { $0.adjustsWaterForWeather = true }
        ]
        for (index, change) in changes.enumerated() {
            let loser = freshDefault()
            change(loser)
            XCTAssertFalse(ProfileStore.isRedundant(loser, keeping: winner), "change \(index)")
        }
        XCTAssertTrue(ProfileStore.isRedundant(freshDefault(), keeping: winner))
    }

    func testAWaterChoiceTheWinnerAlsoHoldsIsRedundant() {
        let winner = finished()
        winner.tracksWater = true
        winner.customWaterTargetMl = 2_400
        winner.waterClimate = .warm
        let loser = freshDefault()
        loser.tracksWater = true
        loser.customWaterTargetMl = 2_400
        loser.waterClimate = .warm

        XCTAssertTrue(ProfileStore.isRedundant(loser, keeping: winner))

        loser.customWaterTargetMl = 2_600
        XCTAssertFalse(ProfileStore.isRedundant(loser, keeping: winner))
    }

    func testWaterTrackingIsChosenOverAPlainDuplicate() {
        let plain = oldDefault()
        let tracking = oldDefault()
        tracking.tracksWater = true

        XCTAssertTrue(ProfileStore.best(in: [plain, tracking]) === tracking)
    }

    func testRemindersOnIsChosenOverAPlainDuplicate() {
        let plain = oldDefault()
        let reminded = oldDefault()
        reminded.enableReminders = true

        XCTAssertTrue(ProfileStore.best(in: [plain, reminded]) === reminded)
    }

    func testTwoFinishedProfilesResolveTheSameWayInEitherOrder() {
        let first = finished()
        let second = finished()

        XCTAssertTrue(ProfileStore.best(in: [first, second]) === ProfileStore.best(in: [second, first]))
    }

    func testABodyDetailEnteredByHandCountsEvenWhenItMatchesTheDefault() {
        let profile = freshDefault()
        XCTAssertFalse(ProfileStore.hasBody(profile))

        profile.enterBody(nil, \.weightKg)
        XCTAssertFalse(ProfileStore.hasBody(profile))

        profile.enterBody(75, \.weightKg)
        XCTAssertTrue(ProfileStore.hasBody(profile))
        XCTAssertTrue(ProfileStore.best(in: [oldDefault(), profile]) === profile)
    }

    func testABodyFromAnEarlierBuildCountsWhenItDiffersFromTheDefaults() {
        XCTAssertTrue(ProfileStore.hasBody(UserProfile(weightKg: 90)))
        XCTAssertFalse(UserProfile(weightKg: 90).hasEnteredBody)
    }

    func testFactoryTargetMatchesTheModelDefaults() {
        XCTAssertEqual(UserProfile().dailyCalorieTarget, ProfileStore.factoryDailyTarget, accuracy: 0.001)
        XCTAssertFalse(ProfileStore.hasOwnData(UserProfile()))
    }
}
