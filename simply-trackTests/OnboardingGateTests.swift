import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class OnboardingGateTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var defaults: UserDefaults!
    private let suiteName = "OnboardingGateTests"

    override func setUp() async throws {
        let schema = Schema(SimplyTrackSchemaV10.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: schema, configurations: [configuration])
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func decision() -> OnboardingDecision {
        OnboardingGate.evaluate(context: context, defaults: defaults)
    }

    func testNewInstallShowsSetupAndRemembersItIsPending() {
        XCTAssertEqual(decision(), .show)
        XCTAssertTrue(defaults.bool(forKey: OnboardingGate.pendingKey))
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.doneKey))
    }

    func testEverySignalOfPastUseSkips() {
        let signals: [OnboardingSignals] = [
            OnboardingSignals(onboardingDone: true),
            OnboardingSignals(quickStartDone: true),
            OnboardingSignals(ranBefore: true),
            OnboardingSignals(hasEntries: true),
            OnboardingSignals(hasYourFoods: true),
            OnboardingSignals(hasWater: true)
        ]
        for signal in signals {
            XCTAssertEqual(OnboardingGate.decide(signal), .skip, "\(signal)")
        }
        XCTAssertEqual(OnboardingGate.decide(OnboardingSignals()), .show)
    }

    func testEveryKeyAnEarlierBuildWroteSkips() {
        for key in OnboardingGate.earlierBuildKeys {
            defaults.removePersistentDomain(forName: suiteName)
            defaults.set(false, forKey: key)

            XCTAssertEqual(decision(), .skip, key)
            XCTAssertTrue(defaults.bool(forKey: OnboardingGate.doneKey), key)
        }
    }

    /// An earlier build created a profile and seeded foods on its first launch, even if nothing was logged.
    func testStoreFromAnEarlierBuildSkips() {
        context.insert(UserProfile())
        XCTAssertEqual(decision(), .skip)
    }

    func testSeededCatalogAloneSkips() {
        CatalogSeeder.seedIfNeeded(in: context)
        XCTAssertEqual(decision(), .skip)
    }

    func testLoggedMealsOrSavedFoodsSkip() throws {
        context.insert(FoodEntry(foodName: "Pandesal", amountDescription: "2 pieces", calories: 240))
        XCTAssertEqual(try OnboardingGate.signals(in: context, defaults: defaults).hasEntries, true)
        XCTAssertEqual(decision(), .skip)

        context.insert(FoodCatalogItem(name: "Adobo", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 300, isUserAdded: true))
        XCTAssertEqual(try OnboardingGate.signals(in: context, defaults: defaults).hasYourFoods, true)
    }

    func testLoggedWaterSkips() throws {
        context.insert(WaterEntry(milliliters: 250))
        XCTAssertTrue(try OnboardingGate.signals(in: context, defaults: defaults).hasWater)
        XCTAssertEqual(decision(), .skip)
    }

    func testInterruptedSetupComesBackEvenAfterHealthWroteKeysAndMeals() {
        XCTAssertEqual(decision(), .show)
        defaults.set(true, forKey: "hasHealthKitAccess")
        context.insert(FoodEntry(foodName: "Health Entry", amountDescription: "Imported", calories: 300))

        XCTAssertEqual(decision(), .show)
    }

    func testAFinishedProfileEndsAnInterruptedSetup() {
        XCTAssertEqual(decision(), .show)
        context.insert(UserProfile(hasCompletedQuickStart: true))

        XCTAssertEqual(decision(), .skip)
        XCTAssertFalse(defaults.bool(forKey: OnboardingGate.pendingKey))
    }

    func testDoneStaysDoneAfterDataIsDeleted() {
        OnboardingGate.markDone(defaults: defaults)
        XCTAssertEqual(decision(), .skip)
    }
}
