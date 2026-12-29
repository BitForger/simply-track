import Foundation
import SwiftData

/// A food offered while logging: a `FoodCatalogItem`, which iCloud can sync, or an `OnDeviceFood`, which it can't.
protocol SavedFood {
    var id: UUID { get }
    var name: String { get }
    var defaultAmountDescription: String { get }
    var caloriesPerDefaultAmount: Double { get }
    /// One of Your Foods, not a suggested one.
    var isUserAdded: Bool { get }
    var staysOnDevice: Bool { get }
}

extension FoodCatalogItem: SavedFood {
    var staysOnDevice: Bool { false }
}

extension OnDeviceFood: SavedFood {
    var isUserAdded: Bool { true }
    var staysOnDevice: Bool { true }
}

/// Changes to Your Foods. **Food data from Apple Health is only ever saved as an `OnDeviceFood`.** The one way out
/// is `update` with `savesToICloud`, which the user chooses while editing the food.
enum YourFoods {
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Saves a food that was just logged, unless a food or dish has its name. Logging a recent from another app
    /// again must not send it to iCloud, so a name that Health has given Pasa stays on this device.
    static func addIfNew(name: String, amount: String, calories: Double, in context: ModelContext) {
        // A dish logged again from a recent chip would otherwise land in Your Foods as a second copy.
        let dishes = (try? context.fetch(FetchDescriptor<Dish>())) ?? []
        guard FoodSuggestionService.isNewFood(name, catalog: all(in: context), dishes: dishes) else { return }

        if isFromHealth(name, in: context) {
            context.insert(
                OnDeviceFood(name: name, defaultAmountDescription: amount, caloriesPerDefaultAmount: calories)
            )
        } else {
            context.insert(
                FoodCatalogItem(
                    name: name,
                    defaultAmountDescription: amount,
                    caloriesPerDefaultAmount: calories,
                    isUserAdded: true
                )
            )
        }
    }

    /// Changes one of Your Foods. `savesToICloud` moves a food that was only on this device in with the ones
    /// iCloud syncs, under the same ID. Does nothing if the food is gone.
    static func update(
        id: UUID,
        name: String,
        amount: String,
        calories: Double,
        savesToICloud: Bool,
        in context: ModelContext
    ) {
        if let food = try? context.fetch(FetchDescriptor<FoodCatalogItem>(predicate: #Predicate { $0.id == id })).first {
            food.name = name
            food.defaultAmountDescription = amount
            food.caloriesPerDefaultAmount = calories
            return
        }
        guard let food = try? context.fetch(FetchDescriptor<OnDeviceFood>(predicate: #Predicate { $0.id == id })).first else {
            return
        }
        guard savesToICloud else {
            food.name = name
            food.defaultAmountDescription = amount
            food.caloriesPerDefaultAmount = calories
            return
        }
        context.insert(
            FoodCatalogItem(
                id: id,
                name: name,
                defaultAmountDescription: amount,
                caloriesPerDefaultAmount: calories,
                isUserAdded: true
            )
        )
        context.delete(food)
    }

    static func delete(ids: Set<UUID>, in context: ModelContext) {
        let synced = (try? context.fetch(FetchDescriptor<FoodCatalogItem>())) ?? []
        synced.filter { $0.isUserAdded && ids.contains($0.id) }.forEach(context.delete)
        let onDevice = (try? context.fetch(FetchDescriptor<OnDeviceFood>())) ?? []
        onDevice.filter { ids.contains($0.id) }.forEach(context.delete)
    }

    private static func all(in context: ModelContext) -> [any SavedFood] {
        let synced = (try? context.fetch(FetchDescriptor<FoodCatalogItem>())) ?? []
        let onDevice = (try? context.fetch(FetchDescriptor<OnDeviceFood>())) ?? []
        return synced + onDevice
    }

    private static func isFromHealth(_ name: String, in context: ModelContext) -> Bool {
        let healthKit = FoodEntrySource.healthKit
        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.source == healthKit }))) ?? []
        return entries.contains { key($0.foodName) == key(name) }
    }
}
