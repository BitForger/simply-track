import Foundation
import SwiftData

/// Adds `Dish`. The other models are V8's, unchanged, so the store migrates without a plan.
enum SimplyTrackSchemaV9: VersionedSchema {
    static var versionIdentifier = Schema.Version(9, 0, 0)

    static var models: [any PersistentModel.Type] {
        SimplyTrackSchemaV8.models + [Dish.self]
    }

    /// Something cooked or put together from ingredients, logged by the serving.
    @Model
    final class Dish {
        var id: UUID = UUID()
        var name: String = ""
        /// How many servings the whole dish makes.
        var servings: Double = 1
        /// The ingredients as JSON (`DishIngredients`). Kept inside the dish so iCloud can't deliver a dish with
        /// only some of them, which would show too few calories.
        var ingredientsData: Data = Data()
        /// One step per line. Empty when there's no recipe.
        var recipeText: String = ""
        var createdAt: Date = Foundation.Date.distantPast
        var updatedAt: Date = Foundation.Date.distantPast

        init(
            id: UUID = UUID(),
            name: String,
            servings: Double,
            ingredientsData: Data,
            recipeText: String = "",
            createdAt: Date = .now,
            updatedAt: Date = .now
        ) {
            self.id = id
            self.name = name
            self.servings = servings
            self.ingredientsData = ingredientsData
            self.recipeText = recipeText
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }
}
