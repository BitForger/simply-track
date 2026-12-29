import SwiftData
import XCTest
@testable import simply_track

@MainActor
final class DishDraftTests: XCTestCase {
    private func typed(_ name: String, _ calories: String, amount: String = "") -> IngredientDraft {
        var entry = IngredientDraft()
        entry.name = name
        entry.amount = amount
        entry.caloriesText = calories
        return entry
    }

    private func validDraft() -> DishDraft {
        var draft = DishDraft()
        draft.name = "Adobo"
        draft.servings = 2
        draft.ingredients = [DishIngredient(name: "Chicken", amountDescription: "1 kg", calories: 1_900)]
        return draft
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema(SimplyTrackSchemaV11.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    func testIngredientNeedsANameAndCalories() {
        XCTAssertNil(typed("", "100").ingredient())
        XCTAssertNil(typed("  ", "100").ingredient())
        XCTAssertNil(typed("Rice", "").ingredient())
        XCTAssertEqual(typed("", "").missingFieldsMessage, "Add a name and calories to save.")
        XCTAssertEqual(typed("", "1").missingFieldsMessage, "Add a name to save.")
        XCTAssertEqual(typed("Rice", "").missingFieldsMessage, "Add calories to save.")
        XCTAssertNil(typed("Rice", "1").missingFieldsMessage)
    }

    func testZeroCaloriesWithoutAnAmountIsAnIngredient() {
        let water = typed(" Water ", "0").ingredient()
        XCTAssertEqual(water?.name, "Water")
        XCTAssertEqual(water?.calories, 0)
        XCTAssertEqual(water?.amountDescription, "")
        XCTAssertEqual(water?.quantity, 1)
    }

    func testCalorieLimitsAndMessages() {
        let cases: [(String, String?)] = [
            ("", nil), ("0", nil), ("10000", nil),
            ("abc", "Enter a numeric calorie value."),
            ("nan", "Enter a numeric calorie value."),
            ("-1", "Calories must be zero or more."),
            ("10001", "Calories must be 10000 or less.")
        ]
        for (text, message) in cases {
            let entry = typed("Rice", text)
            XCTAssertEqual(entry.caloriesMessage, message, text)
            XCTAssertEqual(entry.ingredient() != nil, message == nil && !text.isEmpty, text)
        }
    }

    func testCaloriesTakeACommaOrAPoint() {
        XCTAssertEqual(typed("Rice", "12,5").validCalories, 12.5)
        XCTAssertEqual(typed("Rice", " 12.5 ").validCalories, 12.5)
    }

    func testEditingAnIngredientKeepsItsValues() {
        let oil = DishIngredient(name: "Oil", amountDescription: "1 tbsp", calories: 119.5, quantity: 2.5)
        XCTAssertEqual(IngredientDraft(oil).ingredient(id: oil.id), oil)
    }

    func testSaveMessages() {
        var draft = DishDraft()
        XCTAssertEqual(draft.saveMessage, "Add a name and an ingredient to save.")
        draft.name = "  "
        draft.ingredients = [DishIngredient(name: "Rice", amountDescription: "", calories: 200)]
        XCTAssertEqual(draft.saveMessage, "Add a name to save.")
        draft.name = "Rice"
        XCTAssertNil(draft.saveMessage)
        draft.ingredients = []
        XCTAssertEqual(draft.saveMessage, "Add an ingredient to save.")
    }

    func testServingNeedsBetweenOneAndTenThousandCalories() {
        var draft = validDraft()
        draft.ingredients = [DishIngredient(name: "Water", amountDescription: "", calories: 0)]
        XCTAssertEqual(draft.saveMessage, "Calories a serving must be at least 1.")
        draft.ingredients = [DishIngredient(name: "Feast", amountDescription: "", calories: 10_000, quantity: 3)]
        XCTAssertEqual(draft.saveMessage, "Calories a serving must be 10000 or less.")
        draft.servings = 3
        XCTAssertNil(draft.saveMessage)
    }

    func testHalfTypedIngredientBlocksSave() {
        for keyPath: WritableKeyPath<IngredientDraft, String> in [\.name, \.amount, \.caloriesText] {
            var draft = validDraft()
            draft.entry[keyPath: keyPath] = "1"
            XCTAssertEqual(draft.saveMessage, "Add or clear the ingredient you're typing.")
        }
        var draft = validDraft()
        draft.entry.quantity = 2
        XCTAssertNil(draft.saveMessage)
    }

    func testAddingClearsWhatWasTyped() {
        var draft = validDraft()
        draft.entry = typed("Rice", "")
        XCTAssertFalse(draft.addEntry())
        XCTAssertEqual(draft.entry.name, "Rice")

        draft.entry.caloriesText = "206"
        XCTAssertTrue(draft.addEntry())
        XCTAssertEqual(draft.ingredients.map(\.name), ["Chicken", "Rice"])
        XCTAssertEqual(draft.entry, IngredientDraft())
    }

    func testIsChanged() {
        let original = validDraft()
        var draft = original
        XCTAssertFalse(draft.isChanged(from: original))
        draft.entry.quantity = 2
        XCTAssertFalse(draft.isChanged(from: original))

        let changes: [(inout DishDraft) -> Void] = [
            { $0.name = "Sinigang" },
            { $0.servings = 3 },
            { $0.ingredients[0].quantity = 2 },
            { $0.recipeText = "Boil." },
            { $0.entry.name = "R" }
        ]
        for change in changes {
            var draft = original
            change(&draft)
            XCTAssertTrue(draft.isChanged(from: original))
        }
    }

    private typealias Follower = DishAddButtonFollower
    private let open = Follower.Layout(visibleHeight: 690, contentHeight: 580)
    private let withKeyboard = Follower.Layout(visibleHeight: 390, contentHeight: 580)
    private let withSuggestions = Follower.Layout(visibleHeight: 390, contentHeight: 760)

    func testAddButtonIsFollowedWhileTheKeyboardOpens() {
        var follower = Follower()
        XCTAssertFalse(follower.scrolls(afterLayoutChangeFrom: open, to: withKeyboard))
        XCTAssertTrue(follower.scrolls(afterFormChangeFrom: .init(), to: .init(focus: .name)))
        XCTAssertTrue(follower.scrolls(afterLayoutChangeFrom: open, to: withKeyboard))
        XCTAssertTrue(follower.scrolls(afterFormChangeFrom: .init(focus: .name), to: .init(focus: .name, ingredientCount: 1)))
        XCTAssertFalse(follower.scrolls(afterFormChangeFrom: .init(focus: .name), to: .init()))
        XCTAssertFalse(follower.scrolls(afterLayoutChangeFrom: withKeyboard, to: open))
    }

    func testSuggestionsDoNotScrollTheFieldAway() {
        var follower = Follower()
        XCTAssertTrue(follower.scrolls(afterFormChangeFrom: .init(), to: .init(focus: .name)))
        XCTAssertFalse(follower.scrolls(afterFormChangeFrom: .init(focus: .name), to: .init(focus: .name, entry: typed("R", ""))))
        XCTAssertFalse(follower.scrolls(afterLayoutChangeFrom: withKeyboard, to: withSuggestions))
        XCTAssertTrue(follower.scrolls(afterLayoutChangeFrom: open, to: withKeyboard))
    }

    func testDraggingTheFormStopsFollowing() {
        var follower = Follower()
        XCTAssertTrue(follower.scrolls(afterFormChangeFrom: .init(), to: .init(focus: .name)))
        follower.userScrolled()
        XCTAssertFalse(follower.scrolls(afterLayoutChangeFrom: withKeyboard, to: open))
        XCTAssertTrue(follower.scrolls(afterFormChangeFrom: .init(focus: .name), to: .init(focus: .amount)))
    }

    func testNewDishIsInserted() throws {
        let context = try makeContext()
        var draft = validDraft()
        draft.name = " Adobo "
        draft.recipeText = "Brown.\nSimmer.\n"
        try draft.save(to: nil, in: context)

        let dish = try XCTUnwrap(context.fetch(FetchDescriptor<Dish>()).first)
        XCTAssertEqual(dish.name, "Adobo")
        XCTAssertEqual(dish.servings, 2)
        XCTAssertEqual(dish.ingredients, draft.ingredients)
        XCTAssertEqual(dish.recipeText, "Brown.\nSimmer.")
        XCTAssertFalse(context.hasChanges)
    }

    func testEditingKeepsIdentityAndIngredientIDs() throws {
        let context = try makeContext()
        let id = UUID()
        let created = Date(timeIntervalSince1970: 1_000)
        let later = Date(timeIntervalSince1970: 2_000)
        let ingredients = validDraft().ingredients
        let dish = Dish(
            id: id,
            name: "Adobo",
            servings: 2,
            ingredientsData: try DishIngredients.encode(ingredients),
            recipeText: "Brown.",
            createdAt: created,
            updatedAt: created
        )
        context.insert(dish)
        try context.save()

        var draft = try XCTUnwrap(DishDraft(dish: dish))
        XCTAssertEqual(draft.ingredients, ingredients)
        draft.servings = 4
        XCTAssertEqual(dish.servings, 2)
        try draft.save(to: id, in: context, now: later)

        XCTAssertEqual(dish.id, id)
        XCTAssertEqual(dish.createdAt, created)
        XCTAssertEqual(dish.updatedAt, later)
        XCTAssertEqual(dish.name, "Adobo")
        XCTAssertEqual(dish.servings, 4)
        XCTAssertEqual(dish.recipeText, "Brown.")
        XCTAssertEqual(dish.ingredients?.map(\.id), ingredients.map(\.id))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Dish>()), 1)
    }

    func testUnreadableDishIsNeverWritten() throws {
        let context = try makeContext()
        let data = Data("nonsense".utf8)
        let dish = Dish(name: "From the future", servings: 2, ingredientsData: data)
        context.insert(dish)
        try context.save()

        XCTAssertNil(DishDraft(dish: dish))
        XCTAssertNil(DishEditorTarget(editing: dish))
        XCTAssertThrowsError(try validDraft().save(to: dish.id, in: context))
        XCTAssertEqual(dish.ingredientsData, data)
        XCTAssertEqual(dish.name, "From the future")
    }

    func testADishDeletedWhileItIsEditedIsNotBroughtBack() throws {
        let context = try makeContext()
        try validDraft().save(to: nil, in: context)
        let dish = try XCTUnwrap(context.fetch(FetchDescriptor<Dish>()).first)
        let target = try XCTUnwrap(DishEditorTarget(editing: dish))
        try context.deleteAndSave(dish)

        XCTAssertNil(dish.modelContext)
        XCTAssertEqual(target.draft.name, "Adobo")
        XCTAssertThrowsError(try target.draft.save(to: target.dishID, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Dish>()), 0)
    }
}
