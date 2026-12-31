import Foundation
import SwiftData

enum SimplyTrackSchemaV9: VersionedSchema {
    static var versionIdentifier = Schema.Version(9, 0, 0)

    static var models: [any PersistentModel.Type] {
        SimplyTrackSchemaV8.models + [Dish.self]
    }

    @Model
    final class Dish {
        var id: UUID = UUID()
        var name: String = ""
        var servings: Double = 1
        var ingredientsData: Data = Data()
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
