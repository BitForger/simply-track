import SwiftData
import XCTest
@testable import simply_track

@MainActor
final class DishTests: XCTestCase {
    private let us = Locale(identifier: "en_US")

    private let adobo = [
        DishIngredient(name: "Chicken Thighs", amountDescription: "1 kg", calories: 1_900),
        DishIngredient(name: "Cooking Oil", amountDescription: "1 tbsp", calories: 120, quantity: 2),
        DishIngredient(name: "Soy Sauce", amountDescription: "120 mL", calories: 64),
        DishIngredient(name: "Garlic", amountDescription: "8 cloves", calories: 36),
        DishIngredient(name: "Cane Vinegar", amountDescription: "120 mL", calories: 22),
        DishIngredient(name: "Water", amountDescription: "", calories: 0)
    ]

    private func dish(_ name: String = "Chicken Adobo", servings: Double = 6) throws -> Dish {
        Dish(name: name, servings: servings, ingredientsData: try DishIngredients.encode(adobo))
    }

    // MARK: Calories

    func testCaloriesComeFromIngredientsAndServings() throws {
        XCTAssertEqual(DishCalculator.totalCalories(adobo), 2_262)
        XCTAssertEqual(try dish().caloriesPerServing, 377)
        XCTAssertNil(DishCalculator.caloriesPerServing(adobo, servings: 0))
    }

    func testPortionIsRoundedOnceAfterMultiplying() {
        // 100.4 a serving: rounding first would give 300.
        XCTAssertEqual(DishCalculator.loggedCalories(perServing: 100.4, portion: 3), 301)
        XCTAssertNil(DishCalculator.loggedCalories(perServing: 0, portion: 1))
        XCTAssertNil(DishCalculator.loggedCalories(perServing: 6_000, portion: 2))
        XCTAssertNil(DishCalculator.loggedCalories(perServing: 300, portion: 0))
    }

    func testPayloadIsAPlainEntryThatIsNotSavedToYourFoods() throws {
        let time = Date(timeIntervalSince1970: 1_000)
        let payload = try XCTUnwrap(DishCalculator.payload(for: dish(), portion: 1.5, consumedAt: time))
        XCTAssertEqual(payload.foodName, "Chicken Adobo")
        XCTAssertEqual(payload.amountDescription, "1½ servings")
        XCTAssertEqual(payload.calories, 566)
        XCTAssertEqual(payload.consumedAt, time)
        XCTAssertFalse(payload.saveToCatalog)
    }

    // MARK: Stored ingredients

    func testIngredientsRoundTrip() throws {
        XCTAssertEqual(DishIngredients.decode(try DishIngredients.encode(adobo)), adobo)
        XCTAssertEqual(DishIngredients.decode(try DishIngredients.encode([])), [])
    }

    func testUnreadableIngredientsAreNotZeroCalories() {
        for data in [Data(), Data("nonsense".utf8), Data(#"{"version":2,"ingredients":[]}"#.utf8), Data(#"{"version":1}"#.utf8)] {
            let dish = Dish(name: "From the future", servings: 2, ingredientsData: data)
            XCTAssertNil(dish.ingredients)
            XCTAssertNil(dish.caloriesPerServing)
            XCTAssertNil(DishCalculator.payload(for: dish, portion: 1, consumedAt: .now))
            XCTAssertTrue(FoodSuggestionService.dishMatches([dish], query: "").isEmpty)
        }
    }

    // MARK: Text

    func testServingsText() {
        let expected: [(Double, String)] = [
            (0.25, "¼ serving"), (0.5, "½ serving"), (1, "1 serving"), (1.5, "1½ servings"),
            (2, "2 servings"), (2.75, "2¾ servings"), (1.3, "1.3 servings"), (1.001, "1 serving")
        ]
        for (value, text) in expected {
            XCTAssertEqual(DishCalculator.servingsText(value, locale: us), text)
        }
    }

    func testAmountText() {
        XCTAssertEqual(DishCalculator.amountText(for: adobo[0], locale: us), "1 kg")
        XCTAssertEqual(DishCalculator.amountText(for: adobo[1], locale: us), "2 × 1 tbsp")
        XCTAssertEqual(DishCalculator.amountText(for: adobo[5], locale: us), "")
    }

    func testParsedQuantityTakesEitherSeparator() {
        XCTAssertEqual(DishCalculator.parsedQuantity("1.25"), 1.25)
        XCTAssertEqual(DishCalculator.parsedQuantity(" 1,25 "), 1.25)
        for text in ["", "0", "-1", "abc", "inf", "nan"] {
            XCTAssertNil(DishCalculator.parsedQuantity(text), text)
        }
    }

    func testRecipeStepsSkipBlankLines() {
        XCTAssertEqual(DishCalculator.recipeSteps("Marinate.\n\n  Brown. \nSimmer.\n"), ["Marinate.", "Brown.", "Simmer."])
        XCTAssertEqual(DishCalculator.recipeSteps("  \n"), [])
    }

    // MARK: Suggestions

    func testADishReplacesItsOwnRecentAndComesFirst() throws {
        let adobo = try dish()
        let recents = [
            FoodSuggestion(name: "Chicken Adobo", amountDescription: "2 servings", calories: 754, origin: .recent),
            FoodSuggestion(name: "Adobo Flakes", amountDescription: "1 cup", calories: 200, origin: .recent)
        ]
        let matches = FoodSuggestionService.inlineMatches(query: "adobo", recents: recents, catalog: [], dishes: [adobo])
        XCTAssertEqual(matches.map(\.name), ["Adobo Flakes", "Chicken Adobo"])
        XCTAssertEqual(matches.last?.origin, .dish(adobo.id))
        XCTAssertEqual(matches.last?.calories, 377)

        let prefixed = FoodSuggestionService.inlineMatches(query: "chick", recents: recents, catalog: [], dishes: [adobo])
        XCTAssertEqual(prefixed.map(\.origin), [.dish(adobo.id)])
    }

    func testTwoDishesWithOneNameAreBothOffered() throws {
        let dishes = [try dish(), try dish(servings: 4)]
        let matches = FoodSuggestionService.inlineMatches(query: "adobo", recents: [], catalog: [], dishes: dishes)
        XCTAssertEqual(Set(matches.map(\.id)).count, 2)
    }

    func testADishNameIsNotANewFood() throws {
        XCTAssertFalse(FoodSuggestionService.isNewFood(" chicken adobo ", catalog: [], dishes: [try dish()]))
        XCTAssertTrue(FoodSuggestionService.isNewFood("Turon", catalog: [], dishes: [try dish()]))
    }

    // MARK: Store

    func testV8StoreOpensAsV9WithNothingLost() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        func container(_ models: [any PersistentModel.Type]) throws -> ModelContainer {
            let schema = Schema(models)
            let url = directory.appendingPathComponent("default.store")
            return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)])
        }

        try {
            let context = ModelContext(try container(SimplyTrackSchemaV8.models))
            context.insert(FoodEntry(foodName: "Pandesal", amountDescription: "2 pieces", calories: 240))
            context.insert(FoodCatalogItem(name: "Turon", defaultAmountDescription: "2 pieces", caloriesPerDefaultAmount: 380, isUserAdded: true))
            context.insert(UserProfile(age: 34, dailyCalorieTarget: 1_880, tracksWater: true, customWaterTargetMl: 2_100))
            context.insert(WaterEntry(milliliters: 500))
            try context.save()
        }()

        let context = ModelContext(try container(SimplyTrackSchemaV9.models))
        XCTAssertEqual(try context.fetch(FetchDescriptor<FoodEntry>()).map(\.calories), [240])
        XCTAssertEqual(try context.fetch(FetchDescriptor<FoodCatalogItem>()).map(\.name), ["Turon"])
        let profile = try XCTUnwrap(context.fetch(FetchDescriptor<UserProfile>()).first)
        XCTAssertEqual(profile.age, 34)
        XCTAssertEqual(profile.dailyCalorieTarget, 1_880)
        XCTAssertEqual(profile.customWaterTargetMl, 2_100)
        XCTAssertTrue(profile.tracksWater)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.milliliters), [500])

        context.insert(try dish())
        try context.save()
        let reopened = ModelContext(try container(SimplyTrackSchemaV9.models))
        XCTAssertEqual(try reopened.fetch(FetchDescriptor<Dish>()).first?.ingredients, adobo)
    }

    func testADishCountsAsEarlierUse() {
        XCTAssertEqual(OnboardingGate.decide(OnboardingSignals(hasDishes: true)), .skip)
    }
}
