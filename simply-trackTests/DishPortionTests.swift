import XCTest
@testable import simply_track

@MainActor
final class DishPortionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func dish(caloriesInAll: Double = 2_262) throws -> Dish {
        let ingredients = [DishIngredient(name: "Chicken Thighs", amountDescription: "1 kg", calories: caloriesInAll)]
        return Dish(name: "Chicken Adobo", servings: 6, ingredientsData: try DishIngredients.encode(ingredients))
    }

    private func portion(caloriesInAll: Double = 2_262) throws -> DishPortion {
        DishPortion(dish: try XCTUnwrap(DishPortionSnapshot(dish(caloriesInAll: caloriesInAll))))
    }

    func testStartsAtOneServing() throws {
        let portion = try portion()
        XCTAssertEqual(portion.choice, .quick(1))
        XCTAssertEqual(portion.calories, 377)
        XCTAssertEqual(portion.buttonTitle, "Log 1 Serving")
        XCTAssertNil(portion.reason)
    }

    func testEveryQuickPortionLogsAPlainEntryThatIsNotSavedToYourFoods() throws {
        var portion = try portion()
        let expected: [(amount: String, calories: Double)] = [
            ("½ serving", 189), ("1 serving", 377), ("1½ servings", 566), ("2 servings", 754)
        ]
        XCTAssertEqual(DishCalculator.quickPortions.count, expected.count)
        for (value, logged) in zip(DishCalculator.quickPortions, expected) {
            portion.choice = .quick(value)
            XCTAssertEqual(
                portion.payload(now: now),
                AddFoodEntryPayload(
                    foodName: "Chicken Adobo",
                    amountDescription: logged.amount,
                    calories: logged.calories,
                    consumedAt: now,
                    saveToCatalog: false
                )
            )
        }
        portion.choice = .quick(1.5)
        XCTAssertEqual(portion.calories, 566)
        XCTAssertEqual(portion.buttonTitle, "Log 1½ Servings")
    }

    func testOtherTakesAComma() throws {
        var portion = try portion()
        portion.choice = .other
        portion.otherText = "2,5"
        XCTAssertEqual(portion.servings, 2.5)
        XCTAssertEqual(portion.calories, 943)
        XCTAssertNil(portion.reason)
    }

    func testOtherThatIsEmptyOrNotANumber() throws {
        var portion = try portion()
        portion.choice = .other
        XCTAssertNil(portion.payload(now: now))
        XCTAssertNil(portion.reason)
        XCTAssertEqual(portion.buttonTitle, "Log")

        for text in ["abc", "0", "-1"] {
            portion.otherText = text
            XCTAssertNil(portion.payload(now: now), text)
            XCTAssertEqual(portion.reason, "Enter a number of servings above zero.", text)
        }
    }

    func testTooLargeAndTooSmall() throws {
        var portion = try portion()
        portion.choice = .other
        portion.otherText = "100"
        XCTAssertNil(portion.payload(now: now))
        XCTAssertEqual(portion.reason, "One entry can hold 10,000 calories at most.")

        portion.otherText = "0.001"
        XCTAssertNil(portion.payload(now: now))
        XCTAssertEqual(portion.reason, "That's less than 1 calorie.")
    }

    func testNowIsResolvedWhenLogging() throws {
        let portion = try portion()
        XCTAssertEqual(portion.payload(now: now)?.consumedAt, now)
        XCTAssertEqual(portion.payload(now: now + 600)?.consumedAt, now + 600)
    }

    func testAChosenTimeIsKeptButNeverInTheFuture() throws {
        var portion = try portion()
        portion.chosenTime = now - 3_600
        XCTAssertEqual(portion.payload(now: now)?.consumedAt, now - 3_600)

        portion.chosenTime = now + 3_600
        XCTAssertEqual(portion.payload(now: now)?.consumedAt, now)
    }

    func testAnUnreadableDishHasNothingToLog() {
        XCTAssertNil(DishPortionSnapshot(Dish(name: "From the future", servings: 2, ingredientsData: Data())))
    }

    func testHealthImportLeavesOutFoodsNamedLikeADish() {
        let entries = ["Chicken Adobo", "Oatmeal"].map { name in
            FoodEntry(
                foodName: name,
                amountDescription: "1 serving",
                calories: 300,
                consumedAt: now,
                source: FoodEntrySource.healthKit
            )
        }
        let payloads = entries.map(CalorieEntryPayload.init)

        let imported = HealthImportCandidateService.importedCandidates(
            from: payloads, existingCatalog: [], dishNames: [" chicken adobo "])
        let local = HealthImportCandidateService.localFallbackCandidates(
            from: entries, existingCatalog: [], dishNames: ["CHICKEN ADOBO"])

        XCTAssertEqual(imported.map(\.name), ["Oatmeal"])
        XCTAssertEqual(local.map(\.name), ["Oatmeal"])
    }
}
