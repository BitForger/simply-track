import Foundation
import SwiftData

/// Splits the models over two stores and adds `OnDeviceFood` and `SyncedSettings`. The other models are V8's and V9's, unchanged.
///
/// Meals, water and the profile, which holds age, sex, height and weight, never go to iCloud. Apple Health
/// carries meals and water between devices.
enum SimplyTrackSchemaV10: VersionedSchema {
    static var versionIdentifier = Schema.Version(10, 0, 0)

    static var models: [any PersistentModel.Type] { localModels + syncedModels }

    /// `default.store`. Never opened with iCloud.
    static var localModels: [any PersistentModel.Type] {
        [FoodEntry.self, WaterEntry.self, UserProfile.self, OnDeviceFood.self]
    }

    /// `synced.store`. A plain local file until iCloud sync is on.
    static var syncedModels: [any PersistentModel.Type] {
        [FoodCatalogItem.self, Dish.self, SyncedSettings.self]
    }

    /// One of Your Foods that came from Apple Health, or may have. It never goes to iCloud unless the user edits
    /// it and chooses to save it there, which makes it a `FoodCatalogItem` (`YourFoods.update`).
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

    /// The targets and settings of a `UserProfile` as they travel through iCloud (`SettingsSync`). Written only
    /// while iCloud sync is on. **Never add body details, meals or water here.**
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
