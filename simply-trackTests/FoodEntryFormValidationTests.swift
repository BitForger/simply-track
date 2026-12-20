import XCTest
@testable import simply_track

@MainActor
final class FoodEntryFormValidationTests: XCTestCase {
    private func validation(_ name: String, _ amount: String, _ calories: String, blankHint: Bool = false) -> FoodEntryFormValidation {
        FoodEntryFormValidation(name: name, amount: amount, caloriesText: calories, allowsBlankHint: blankHint)
    }

    func testMissingFieldsAreNamedInOrder() {
        let cases: [(String, String, String, String)] = [
            ("", "", "", "Add a name, amount and calories to save."),
            ("", "", "270", "Add a name and amount to save."),
            ("", "1 cup", "", "Add a name and calories to save."),
            ("Sinangag", "", "", "Add an amount and calories to save."),
            ("", "1 cup", "270", "Add a name to save."),
            ("Sinangag", "", "270", "Add an amount to save."),
            ("Sinangag", "1 cup", "", "Add calories to save.")
        ]

        for (name, amount, calories, expected) in cases {
            let form = validation(name, amount, calories, blankHint: true)
            XCTAssertEqual(form.missingFieldsMessage, expected)
            XCTAssertFalse(form.isValid)
        }
    }

    func testBlankAddFormShowsNoHint() {
        XCTAssertNil(validation("", "  ", "").missingFieldsMessage)
    }

    func testNonNumericCaloriesKeepTheInlineMessageOnly() {
        let form = validation("Sinangag", "1 cup", "abc")

        XCTAssertEqual(form.caloriesMessage, "Enter a numeric calorie value.")
        XCTAssertNil(form.missingFieldsMessage)
        XCTAssertFalse(form.isValid)
    }

    func testCalorieLimits() {
        XCTAssertEqual(validation("a", "b", "0").caloriesMessage, "Calories must be greater than zero.")
        XCTAssertEqual(validation("a", "b", "10001").caloriesMessage, "Calories must be 10000 or less.")
        XCTAssertFalse(validation("a", "b", "0").isValid)
        XCTAssertFalse(validation("a", "b", "10001").isValid)

        XCTAssertEqual(validation("a", "b", "1").validCalories, 1)
        XCTAssertEqual(validation("a", "b", " 10000 ").validCalories, 10000)
        XCTAssertTrue(validation("a", "b", "1").isValid)
        XCTAssertNil(validation("a", "b", "1").missingFieldsMessage)
    }

    func testImportBlockReason() {
        XCTAssertEqual(ImportBlockReason.make(useHealthSync: false, hasAccess: false), .syncOff)
        XCTAssertEqual(ImportBlockReason.make(useHealthSync: false, hasAccess: true), .syncOff)
        XCTAssertEqual(ImportBlockReason.make(useHealthSync: true, hasAccess: false), .noAccess)
        XCTAssertNil(ImportBlockReason.make(useHealthSync: true, hasAccess: true))
    }
}
