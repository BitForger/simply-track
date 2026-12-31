import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class OnboardingFlowTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var defaults: UserDefaults!
    private let suiteName = "OnboardingFlowTests"

    override func setUp() async throws {
        let schema = Schema(SimplyTrackSchemaV11.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: [configuration])
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func stored() throws -> [UserProfile] {
        try context.fetch(FetchDescriptor<UserProfile>())
    }

    private func filledModel(units: BodyUnits = .metric) -> OnboardingFlowModel {
        let model = OnboardingFlowModel(mode: .firstRun, units: units)
        model.sex = .female
        model.age = 34
        model.heightCm = 163
        model.weightKg = 68
        return model
    }

    func testEstimateRoundsToTheNearestTen() throws {
        let model = filledModel()

        XCTAssertEqual(try XCTUnwrap(model.estimatedBMR), 1_367.75, accuracy: 0.001)
        XCTAssertEqual(model.dailyTarget, 1_880)
        XCTAssertEqual(model.weeklyTarget, 13_160)

        model.goal = .loseWeight
        XCTAssertEqual(model.dailyTarget, 1_380)
        XCTAssertEqual(model.weeklyTarget, 9_660)

        model.pace = .halfPoundPerWeek
        XCTAssertEqual(model.dailyTarget, 1_630)
        XCTAssertEqual(model.weeklyTarget, 11_410)
    }

    func testEstimateStaysInTheRangeSettingsAccepts() {
        let model = filledModel()
        model.age = 100
        model.heightCm = 120
        model.weightKg = 35
        XCTAssertEqual(model.dailyTarget, 800)
    }

    func testNothingIsChosenAtFirstAndTheFooterNamesWhatIsMissing() {
        let model = OnboardingFlowModel(mode: .firstRun, units: .metric)

        XCTAssertNil(model.dailyTarget)
        XCTAssertFalse(model.canContinueFromAboutYou)
        XCTAssertEqual(model.missingMessage, "Choose sex, age, height and weight to continue.")

        model.sex = .female
        model.age = 34
        model.heightCm = 163
        XCTAssertEqual(model.missingMessage, "Choose weight to continue.")

        model.weightKg = 68
        XCTAssertNil(model.missingMessage)
        XCTAssertTrue(model.canContinueFromAboutYou)
    }

    func testOwnNumberIsClampedAndSurvivesBodyChanges() {
        let model = filledModel()
        model.useOwnNumber()
        XCTAssertEqual(model.ownNumberText, "1880")

        model.ownNumberText = "1700"
        model.weightKg = 90
        XCTAssertEqual(model.dailyTarget, 1_700)

        model.ownNumberText = "90000"
        XCTAssertEqual(model.dailyTarget, 6_000)
        model.ownNumberText = ""
        XCTAssertNil(model.dailyTarget)

        model.useEstimate()
        XCTAssertNotNil(model.dailyTarget)
    }

    func testFinishingWritesOneProfileAndMarksSetupDone() throws {
        let model = filledModel(units: .us)
        model.health = .on
        model.includeActiveCalories = true
        model.reminder = .on

        try OnboardingCompletion.finishFirstRun(model, skipped: false, context: context, defaults: defaults)

        XCTAssertEqual(try stored().count, 1)
        let profile = try XCTUnwrap(stored().first)
        XCTAssertEqual(profile.biologicalSex, .female)
        XCTAssertEqual(profile.age, 34)
        XCTAssertEqual(profile.heightCm, 163)
        XCTAssertEqual(profile.weightKg, 68)
        XCTAssertEqual(profile.dailyCalorieTarget, 1_880)
        XCTAssertEqual(profile.weeklyCalorieTarget, 13_160)
        XCTAssertTrue(profile.hasCompletedQuickStart)
        XCTAssertTrue(profile.useHealthSync)
        XCTAssertTrue(profile.includeActiveCaloriesInMax)
        XCTAssertTrue(profile.enableReminders)
        XCTAssertEqual(defaults.string(forKey: BodyUnits.defaultsKey), "us")
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.doneKey))
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.startingTargetKey))
        XCTAssertGreaterThan(defaults.double(forKey: FirstUseDay.defaultsKey), 0)
    }

    func testSkippingWritesTheStartingTargetAndNothingAboutThePerson() throws {
        try OnboardingCompletion.finishFirstRun(filledModel(), skipped: true, context: context, defaults: defaults)

        let profile = try XCTUnwrap(stored().first)
        XCTAssertEqual(profile.dailyCalorieTarget, 2_000)
        XCTAssertEqual(profile.weeklyCalorieTarget, 14_000)
        XCTAssertFalse(ProfileStore.hasBody(profile))
        XCTAssertTrue(profile.hasCompletedQuickStart)
        XCTAssertFalse(profile.useHealthSync)
        XCTAssertFalse(profile.enableReminders)
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.startingTargetKey))
        XCTAssertEqual(OnboardingGate.evaluate(context: context, defaults: defaults), .skip)
    }

    func testSkippingNeverOverwritesAProfileThatArrivedDuringSetup() throws {
        context.insert(UserProfile(weightKg: 90, dailyCalorieTarget: 1_500, weeklyCalorieTarget: 10_500))

        try OnboardingCompletion.finishFirstRun(filledModel(), skipped: true, context: context, defaults: defaults)

        XCTAssertEqual(try stored().count, 1)
        XCTAssertEqual(try XCTUnwrap(stored().first).dailyCalorieTarget, 1_500)
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.startingTargetKey))
    }

    func testFinishingKeepsAProfileThatArrivedDuringSetup() throws {
        context.insert(UserProfile(weightKg: 90, dailyCalorieTarget: 1_500, weeklyCalorieTarget: 10_500))

        try OnboardingCompletion.finishFirstRun(filledModel(), skipped: false, context: context, defaults: defaults)

        XCTAssertEqual(try stored().count, 2)
        XCTAssertTrue(try stored().contains { $0.dailyCalorieTarget == 1_500 && $0.weightKg == 90 })
        XCTAssertEqual(ProfileStore.best(in: try stored())?.dailyCalorieTarget, 1_880)
    }

    private func existingProfile(daily: Double, weekly: Double, weightKg: Double = 68) -> UserProfile {
        let profile = UserProfile(
            age: 34, sexRawValue: "female", heightCm: 163, weightKg: weightKg,
            activityMultiplier: 1.375, dailyCalorieTarget: daily, weeklyCalorieTarget: weekly,
            useHealthSync: true, enableReminders: true, includeActiveCaloriesInMax: true,
            autoSaveToCatalog: false
        )
        context.insert(profile)
        return profile
    }

    private func assertUnchanged(by daily: Double, _ weekly: Double, file: StaticString = #filePath, line: UInt = #line) throws {
        let profile = existingProfile(daily: daily, weekly: weekly)
        let model = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric, hasHealthAccess: true)

        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)

        XCTAssertEqual(profile.dailyCalorieTarget, daily, file: file, line: line)
        XCTAssertEqual(profile.weeklyCalorieTarget, weekly, file: file, line: line)
        XCTAssertEqual(profile.weightKg, 68, file: file, line: line)
        XCTAssertTrue(profile.useHealthSync && profile.enableReminders, file: file, line: line)
        XCTAssertTrue(profile.includeActiveCaloriesInMax, file: file, line: line)
        XCTAssertFalse(profile.autoSaveToCatalog, file: file, line: line)
        XCTAssertNil(defaults.object(forKey: FirstUseDay.defaultsKey), file: file, line: line)
        context.delete(profile)
    }

    func testRunningSetupAgainWithoutChangesResetsNothing() throws {
        try assertUnchanged(by: 1_700, 15_000)
        try assertUnchanged(by: 1_880.66, 13_164.62)
        try assertUnchanged(by: 1_880, 12_000)
        try assertUnchanged(by: 700, 4_900)
    }

    func testRunningSetupAgainKeepsAnOwnNumberWhenTheBodyChanges() throws {
        let profile = existingProfile(daily: 1_700, weekly: 15_000)
        let model = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric)
        XCTAssertTrue(model.showsOwnNumber)
        model.weightKg = 80

        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)

        XCTAssertEqual(profile.weightKg, 80)
        XCTAssertEqual(profile.dailyCalorieTarget, 1_700)
        XCTAssertEqual(profile.weeklyCalorieTarget, 15_000)
    }

    func testRunningSetupAgainMovesATargetThatFollowedTheEstimate() throws {
        let profile = existingProfile(daily: 1_880, weekly: 13_160)
        let model = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric)
        XCTAssertFalse(model.showsOwnNumber)
        model.goal = .loseWeight

        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)

        XCTAssertEqual(profile.dailyCalorieTarget, 1_380)
        XCTAssertEqual(profile.weeklyCalorieTarget, 9_660)
    }

    func testRunningSetupAgainWithoutBodyAnswersKeepsThemAndTheTarget() throws {
        let profile = UserProfile(useHealthSync: true)
        context.insert(profile)
        let model = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric)

        XCTAssertNil(model.sex)
        XCTAssertNil(model.weightKg)
        XCTAssertTrue(model.canContinueFromAboutYou)
        XCTAssertTrue(model.showsOwnNumber)

        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)

        XCTAssertFalse(ProfileStore.hasBody(profile))
        XCTAssertEqual(profile.dailyCalorieTarget, ProfileStore.factoryDailyTarget)
    }

    func testPersonalizingNeedsTheBodyAnswersAndReplacesTheStartingTarget() throws {
        try OnboardingCompletion.finishFirstRun(filledModel(), skipped: true, context: context, defaults: defaults)
        let profile = try XCTUnwrap(stored().first)
        let model = OnboardingFlowModel(mode: .personalize, profile: profile, units: .metric)
        XCTAssertFalse(model.canContinueFromAboutYou)

        model.sex = .female
        model.age = 34
        model.heightCm = 163
        model.weightKg = 68
        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)

        XCTAssertEqual(profile.dailyCalorieTarget, 1_880)
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.startingTargetKey))
    }

    private struct SaveFailure: Error {}

    private func failing(at call: Int) -> OnboardingCompletion.Save {
        var calls = 0
        return { context in
            calls += 1
            if calls == call { throw SaveFailure() }
            try context.save()
        }
    }

    func testASetupThatCannotBeSavedIsNotFinishedAndCanBeTriedAgain() throws {
        for call in [1, 2] {
            for skipped in [false, true] {
                try stored().forEach(context.delete)
                try context.save()
                defaults.removePersistentDomain(forName: suiteName)
                XCTAssertEqual(OnboardingGate.evaluate(context: context, defaults: defaults), .show)
                let model = filledModel()

                XCTAssertThrowsError(try OnboardingCompletion.finishFirstRun(
                    model, skipped: skipped, context: context, defaults: defaults, save: failing(at: call)
                ))
                XCTAssertFalse(try stored().contains { $0.hasCompletedQuickStart })
                XCTAssertFalse(context.hasChanges && call == 2)
                XCTAssertFalse(defaults.bool(forKey: OnboardingGate.doneKey))
                XCTAssertNil(defaults.object(forKey: OnboardingGate.startingTargetKey))
                XCTAssertNil(defaults.object(forKey: FirstUseDay.defaultsKey))
                XCTAssertEqual(OnboardingGate.evaluate(context: context, defaults: defaults), .show)

                try OnboardingCompletion.finishFirstRun(model, skipped: skipped, context: context, defaults: defaults)
                XCTAssertEqual(try stored().map(\.dailyCalorieTarget), [skipped ? 2_000 : 1_880])
                XCTAssertEqual(OnboardingGate.evaluate(context: context, defaults: defaults), .skip)
            }
        }
    }

    func testAnswersBesideAnEarlierProfileAreAddedOnceWhenTheFirstSaveFails() throws {
        context.insert(UserProfile(weightKg: 90, dailyCalorieTarget: 1_500, weeklyCalorieTarget: 10_500))
        let model = filledModel()

        XCTAssertThrowsError(try OnboardingCompletion.finishFirstRun(
            model, skipped: false, context: context, defaults: defaults, save: failing(at: 2)
        ))
        XCTAssertEqual(try stored().map(\.dailyCalorieTarget), [1_500])

        try OnboardingCompletion.finishFirstRun(model, skipped: false, context: context, defaults: defaults)
        XCTAssertEqual(try stored().map(\.dailyCalorieTarget).sorted(), [1_500, 1_880])
    }

    func testRunningSetupAgainThatCannotBeSavedChangesNothingButKeepsWhatWasWaiting() throws {
        let profile = existingProfile(daily: 1_880, weekly: 13_160)
        try context.save()
        let model = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric)
        model.goal = .loseWeight
        profile.tracksWater = true

        XCTAssertThrowsError(try OnboardingCompletion.finishAgain(
            model, context: context, defaults: defaults, save: failing(at: 2)
        ))
        XCTAssertEqual(profile.dailyCalorieTarget, 1_880)
        XCTAssertEqual(profile.nutritionGoal, .maintain)
        XCTAssertTrue(profile.tracksWater)
        XCTAssertNil(defaults.object(forKey: BodyUnits.defaultsKey))

        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)
        XCTAssertEqual(profile.dailyCalorieTarget, 1_380)
    }

    func testARestoreThatCannotBeSavedIsNotFinished() throws {
        XCTAssertThrowsError(try OnboardingCompletion.finishRestore(
            nil, context: context, defaults: defaults, save: failing(at: 2)
        ))
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.doneKey))
        XCTAssertNil(defaults.object(forKey: OnboardingGate.asksForBodyKey))
        XCTAssertFalse(try stored().contains { $0.hasCompletedQuickStart })

        try OnboardingCompletion.finishRestore(nil, context: context, defaults: defaults)
        XCTAssertEqual(try stored().map(\.dailyCalorieTarget), [2_000])
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.doneKey))
    }

    private func modelMatchingTheDefaults(_ mode: OnboardingFlowModel.Mode = .firstRun, profile: UserProfile? = nil) -> OnboardingFlowModel {
        let model = OnboardingFlowModel(mode: mode, profile: profile, units: .metric)
        model.fill(from: HealthBodyValues(sex: .male, age: 30, heightCm: 175, weightKg: 75))
        return model
    }

    func testSomeoneWhoMatchesTheDefaultsHasEnteredTheirBody() throws {
        try OnboardingCompletion.finishFirstRun(modelMatchingTheDefaults(), skipped: false, context: context, defaults: defaults)

        let profile = try XCTUnwrap(stored().first)
        XCTAssertTrue(ProfileStore.hasBody(profile))
        XCTAssertTrue(ProfileStore.hasOwnData(profile))
        let again = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric)
        XCTAssertTrue(again.missingFields.isEmpty)
        XCTAssertEqual(again.sex, .male)
        XCTAssertEqual(again.age, 30)
    }

    func testARestoreEndsForSomeoneWhoMatchesTheDefaults() throws {
        try arrive()
        let restored = OnboardingCompletion.adoptRestoredSettings(context: context, defaults: defaults)
        XCTAssertFalse(ProfileStore.hasBody(restored))

        try OnboardingCompletion.finishRestore(modelMatchingTheDefaults(.restored, profile: restored), context: context, defaults: defaults)

        XCTAssertTrue(ProfileStore.hasBody(try XCTUnwrap(stored().first)))
    }

    func testOneAnswerThatMatchesTheDefaultsIsNotAWholeBody() throws {
        let profile = UserProfile(useHealthSync: true)
        context.insert(profile)
        let model = OnboardingFlowModel(mode: .rerun, profile: profile, units: .metric)
        model.sex = .male

        try OnboardingCompletion.finishAgain(model, context: context, defaults: defaults)

        XCTAssertFalse(ProfileStore.hasBody(profile))
    }

    private func arrive() throws {
        let record = SyncedSettings(createdAt: .now, updatedAt: .now)
        record.dailyCalorieTarget = 1_880
        record.weeklyCalorieTarget = 13_160
        record.nutritionGoalRawValue = NutritionGoal.loseWeight.rawValue
        record.tracksWater = true
        context.insert(record)
        try context.save()
    }

    func testRestoreKeepsTheTargetAndAddsThisDevicesBodyDetails() throws {
        try arrive()
        let restored = OnboardingCompletion.adoptRestoredSettings(context: context, defaults: defaults)
        let model = OnboardingFlowModel(mode: .restored, profile: restored, units: .metric)
        XCTAssertNil(model.age)
        XCTAssertTrue(model.canContinueFromAboutYou)

        model.fill(from: HealthBodyValues(sex: .female, age: 34, heightCm: 163, weightKg: 68))
        try OnboardingCompletion.finishRestore(model, context: context, defaults: defaults)

        let profile = try XCTUnwrap(stored().first)
        XCTAssertEqual(try stored().count, 1)
        XCTAssertEqual(profile.dailyCalorieTarget, 1_880)
        XCTAssertEqual(profile.weeklyCalorieTarget, 13_160)
        XCTAssertEqual(profile.nutritionGoal, .loseWeight)
        XCTAssertTrue(profile.tracksWater)
        XCTAssertEqual(profile.age, 34)
        XCTAssertEqual(profile.weightKg, 68)
        XCTAssertFalse(profile.useHealthSync)
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.doneKey))
    }

    func testRestoreWithoutBodyAnswersKeepsTheTarget() throws {
        try arrive()
        let restored = OnboardingCompletion.adoptRestoredSettings(context: context, defaults: defaults)
        try OnboardingCompletion.finishRestore(OnboardingFlowModel(mode: .restored, profile: restored, units: .metric), context: context, defaults: defaults)

        XCTAssertEqual(try stored().first?.dailyCalorieTarget, 1_880)
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.asksForBodyKey))
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.startingTargetKey))
    }

    func testGoingOnBeforeARestoreArrivesUsesAPlaceholderThatGivesWay() throws {
        try OnboardingCompletion.finishRestore(nil, context: context, defaults: defaults)
        XCTAssertEqual(try stored().first?.dailyCalorieTarget, 2_000)
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.startingTargetKey))

        try arrive()
        SettingsSync.reconcile(in: context, defaults: defaults)
        XCTAssertEqual(try stored().map(\.dailyCalorieTarget), [1_880])
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.startingTargetKey))
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.asksForBodyKey))
    }
}
