import Foundation

extension Dish {
    var ingredients: [DishIngredient]? { DishIngredients.decode(ingredientsData) }

    var caloriesPerServing: Double? {
        ingredients.flatMap { DishCalculator.caloriesPerServing($0, servings: servings) }
    }

    var recipeSteps: [String] { DishCalculator.recipeSteps(recipeText) }
}

enum DishCalculator {
    static let quickPortions: [Double] = [0.5, 1, 1.5, 2]

    static func totalCalories(_ ingredients: [DishIngredient]) -> Double {
        ingredients.reduce(0) { $0 + $1.totalCalories }
    }

    static func caloriesPerServing(_ ingredients: [DishIngredient], servings: Double) -> Double? {
        guard servings > 0 else { return nil }
        return totalCalories(ingredients) / servings
    }

    static func loggedCalories(perServing: Double, portion: Double) -> Double? {
        let calories = (perServing * portion).rounded()
        guard portion > 0, calories >= FoodEntryFormValidation.minCalories,
              calories <= FoodEntryFormValidation.maxCalories else { return nil }
        return calories
    }

    static func payload(for dish: Dish, portion: Double, consumedAt: Date) -> AddFoodEntryPayload? {
        guard let perServing = dish.caloriesPerServing,
              let calories = loggedCalories(perServing: perServing, portion: portion) else { return nil }
        return AddFoodEntryPayload(
            foodName: dish.name,
            amountDescription: servingsText(portion),
            calories: calories,
            consumedAt: consumedAt,
            saveToCatalog: false
        )
    }

    static func quantityText(_ value: Double, locale: Locale = .current) -> String {
        let whole = value.rounded(.down)
        let fractions: [Double: String] = [0.25: "¼", 0.5: "½", 0.75: "¾"]
        if let fraction = fractions[value - whole] {
            return whole == 0 ? fraction : whole.formatted(.number.locale(locale)) + fraction
        }
        return value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
    }

    static func servingsText(_ value: Double, locale: Locale = .current) -> String {
        let shown = (value * 100).rounded() / 100
        return "\(quantityText(shown, locale: locale)) \(shown <= 1 ? "serving" : "servings")"
    }

    static func amountText(for ingredient: DishIngredient, locale: Locale = .current) -> String {
        let amount = ingredient.amountDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ingredient.quantity != 1 else { return amount }
        return "\(quantityText(ingredient.quantity, locale: locale)) × \(amount)".trimmingCharacters(in: .whitespaces)
    }

    static func parsedQuantity(_ text: String) -> Double? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text), value.isFinite, value > 0 else { return nil }
        return value
    }

    static func recipeSteps(_ text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}
