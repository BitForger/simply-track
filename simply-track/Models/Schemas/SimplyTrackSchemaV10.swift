import Foundation
import SwiftData

enum SimplyTrackSchemaV10: VersionedSchema {
    static var versionIdentifier = Schema.Version(10, 0, 0)

    static var models: [any PersistentModel.Type] { localModels + syncedModels }

    static var localModels: [any PersistentModel.Type] {
        [FoodEntry.self, WaterEntry.self, SimplyTrackSchemaV8.UserProfile.self, OnDeviceFood.self]
    }

    static var syncedModels: [any PersistentModel.Type] {
        [FoodCatalogItem.self, Dish.self, SyncedSettings.self]
    }

    @Model
    final class OnDeviceFood {
        var id: UUID = UUID()
        var name: String = ""
        var defaultAmountDescription: String = ""
        var caloriesPerDefaultAmount: Double = 0

        init(id: UUID = UUID(), name: String, defaultAmountDescription: String, caloriesPerDefaultAmount: Double) {
            self.id = id
            self.name = name
            self.defaultAmountDescription = defaultAmountDescription
            self.caloriesPerDefaultAmount = caloriesPerDefaultAmount
        }
    }

    @Model
    final class SyncedSettings {
        var id: UUID = UUID()
        var createdAt: Date = Foundation.Date.distantPast
        var updatedAt: Date = Foundation.Date.distantPast
        var dailyCalorieTarget: Double = 0
        var weeklyCalorieTarget: Double = 0
        var activityMultiplier: Double = 1.375
        var nutritionGoalRawValue: String = "maintain"
        var weightLossPaceRawValue: String = "onePoundPerWeek"
        var tdeeEquationRawValue: String = "mifflinStJeor"
        var includeActiveCaloriesInMax: Bool = false
        var autoSaveToCatalog: Bool = true
        var enableReminders: Bool = false
        var tracksWater: Bool = false
        var customWaterTargetMl: Double?
        var waterClimateRawValue: String = "mild"
        var sweatLevelRawValue: String = "typical"
        var adjustsWaterForActivity: Bool = false
        var adjustsWaterForWeather: Bool = false

        init(id: UUID = UUID(), createdAt: Date, updatedAt: Date) {
            self.id = id
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }
}
