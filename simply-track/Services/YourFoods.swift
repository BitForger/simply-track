import Foundation
import SwiftData

protocol SavedFood {
    var id: UUID { get }
    var name: String { get }
    var defaultAmountDescription: String { get }
    var caloriesPerDefaultAmount: Double { get }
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

enum YourFoods {
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func addIfNew(name: String, amount: String, calories: Double, in context: ModelContext) {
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
