import Foundation
import SwiftData

struct IngredientDraft: Equatable {
    static let calorieRange = 0.0...FoodEntryFormValidation.maxCalories
    static let quantityRange = 0.5...99.0
    static let quantityStep = 0.5

    var name = ""
    var amount = ""
    var caloriesText = ""
    var quantity = 1.0

    init() {}

    init(_ ingredient: DishIngredient) {
        name = ingredient.name
        amount = ingredient.amountDescription
        let calories = ingredient.calories
        caloriesText = Int(exactly: calories).map(String.init) ?? String(calories)
        quantity = ingredient.quantity
    }

    var hasText: Bool { !name.isEmpty || !amount.isEmpty || !caloriesText.isEmpty }

    var parsedCalories: Double? {
        guard let value = Double(trimmed(caloriesText).replacingOccurrences(of: ",", with: ".")),
              value.isFinite else { return nil }
        return value
    }

    var validCalories: Double? {
        parsedCalories.flatMap { Self.calorieRange.contains($0) ? $0 : nil }
    }

    var caloriesMessage: String? {
        guard !trimmed(caloriesText).isEmpty else { return nil }
        guard let calories = parsedCalories else { return "Enter a numeric calorie value." }
        guard calories >= Self.calorieRange.lowerBound else { return "Calories must be zero or more." }
        guard calories <= Self.calorieRange.upperBound else {
            return "Calories must be \(Int(Self.calorieRange.upperBound)) or less."
        }
        return nil
    }

    var missingFieldsMessage: String? {
        switch (trimmed(name).isEmpty, trimmed(caloriesText).isEmpty) {
        case (true, true): "Add a name and calories to save."
        case (true, false): "Add a name to save."
        case (false, true): "Add calories to save."
        case (false, false): nil
        }
    }

    func ingredient(id: UUID = UUID()) -> DishIngredient? {
        guard !trimmed(name).isEmpty, let calories = validCalories else { return nil }
        return DishIngredient(
            id: id,
            name: trimmed(name),
            amountDescription: trimmed(amount),
            calories: calories,
            quantity: quantity
        )
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct DishDraft: Equatable {
    enum SaveError: Error {
        case notEditable
    }

    static let servingsRange = 1...100
    static let perServingRange = 1.0...FoodEntryFormValidation.maxCalories

    var name = ""
    var servings = 1
    var ingredients: [DishIngredient] = []
    var recipeText = ""
    var entry = IngredientDraft()

    init() {}

    init?(dish: Dish) {
        guard let ingredients = dish.ingredients else { return nil }
        name = dish.name
        let servings = dish.servings.rounded()
        self.servings = servings.isFinite
            ? Int(min(max(servings, Double(Self.servingsRange.lowerBound)), Double(Self.servingsRange.upperBound)))
            : Self.servingsRange.lowerBound
        self.ingredients = ingredients
        recipeText = dish.recipeText
    }

    var totalCalories: Double { DishCalculator.totalCalories(ingredients) }

    var caloriesPerServing: Double? {
        guard !ingredients.isEmpty else { return nil }
        return DishCalculator.caloriesPerServing(ingredients, servings: Double(servings))
    }

    var saveMessage: String? {
        if entry.hasText { return "Add or clear the ingredient you're typing." }
        switch (trimmedName.isEmpty, ingredients.isEmpty) {
        case (true, true): return "Add a name and an ingredient to save."
        case (true, false): return "Add a name to save."
        case (false, true): return "Add an ingredient to save."
        case (false, false): break
        }
        let perServing = caloriesPerServing ?? 0
        if perServing < Self.perServingRange.lowerBound { return "Calories a serving must be at least 1." }
        if perServing > Self.perServingRange.upperBound {
            return "Calories a serving must be \(Int(Self.perServingRange.upperBound)) or less."
        }
        return nil
    }

    func isChanged(from original: DishDraft) -> Bool {
        name != original.name
            || servings != original.servings
            || ingredients != original.ingredients
            || recipeText != original.recipeText
            || entry.hasText
    }

    @discardableResult
    mutating func addEntry() -> Bool {
        guard let ingredient = entry.ingredient() else { return false }
        ingredients.append(ingredient)
        entry = IngredientDraft()
        return true
    }

    mutating func replace(_ ingredient: DishIngredient) {
        guard let index = ingredients.firstIndex(where: { $0.id == ingredient.id }) else { return }
        ingredients[index] = ingredient
    }

    func makeDish(now: Date = .now) throws -> Dish {
        Dish(
            name: trimmedName,
            servings: Double(servings),
            ingredientsData: try DishIngredients.encode(ingredients),
            recipeText: trimmedRecipe,
            createdAt: now,
            updatedAt: now
        )
    }

    func apply(to dish: Dish, now: Date = .now) throws {
        let data = try DishIngredients.encode(ingredients)
        dish.name = trimmedName
        dish.servings = Double(servings)
        dish.ingredientsData = data
        dish.recipeText = trimmedRecipe
        dish.updatedAt = now
    }

    func save(to dishID: UUID?, in context: ModelContext, now: Date = .now) throws {
        guard let dishID else {
            let new = try makeDish(now: now)
            context.insert(new)
            do {
                try context.save()
            } catch {
                context.delete(new)
                throw error
            }
            return
        }

        guard let dish = try context.dish(dishID), dish.ingredients != nil else { throw SaveError.notEditable }
        let old = (dish.name, dish.servings, dish.ingredientsData, dish.recipeText, dish.updatedAt)
        try apply(to: dish, now: now)
        do {
            try context.save()
        } catch {
            (dish.name, dish.servings, dish.ingredientsData, dish.recipeText, dish.updatedAt) = old
            throw error
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var trimmedRecipe: String { recipeText.trimmingCharacters(in: .whitespacesAndNewlines) }
}
