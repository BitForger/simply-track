import Foundation
import SQLite3
import SwiftData

enum StoreLayout {
    static let localStoreName = "default.store"
    static let syncedStoreName = "synced.store"
    static let lockWaitMilliseconds: Int32 = 2_000

    enum SplitError: Error {
        case copyIncomplete
    }

    static func localConfiguration(in directory: URL) -> ModelConfiguration {
        ModelConfiguration(
            "Local",
            schema: Schema(SimplyTrackSchemaV11.localModels),
            url: directory.appendingPathComponent(localStoreName),
            cloudKitDatabase: .none
        )
    }

    static func syncedConfiguration(
        in directory: URL,
        cloudKitDatabase: ModelConfiguration.CloudKitDatabase
    ) -> ModelConfiguration {
        ModelConfiguration(
            "Synced",
            schema: Schema(SimplyTrackSchemaV11.syncedModels),
            url: directory.appendingPathComponent(syncedStoreName),
            cloudKitDatabase: cloudKitDatabase
        )
    }

    static func container(
        in directory: URL,
        cloudKitDatabase: ModelConfiguration.CloudKitDatabase
    ) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(SimplyTrackSchemaV11.models),
            configurations: [
                localConfiguration(in: directory),
                syncedConfiguration(in: directory, cloudKitDatabase: cloudKitDatabase)
            ]
        )
    }

    static func unsplitContainer(in directory: URL) throws -> ModelContainer {
        let schema = Schema(SimplyTrackSchemaV11.models)
        return try ModelContainer(
            for: schema,
            configurations: [
                ModelConfiguration(
                    schema: schema,
                    url: directory.appendingPathComponent(localStoreName),
                    cloudKitDatabase: .none
                )
            ]
        )
    }

    static func opensAlone(_ storeName: String, in directory: URL) -> Bool {
        let isLocal = storeName == localStoreName
        let configuration = isLocal
            ? localConfiguration(in: directory)
            : syncedConfiguration(in: directory, cloudKitDatabase: .none)
        let models = isLocal ? SimplyTrackSchemaV11.localModels : SimplyTrackSchemaV11.syncedModels
        return (try? ModelContainer(for: Schema(models), configurations: [configuration])) != nil
    }

    static func needsSplit(in directory: URL) -> Bool {
        let url = directory.appendingPathComponent(localStoreName)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }

        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let database else {
            return true
        }
        sqlite3_busy_timeout(database, lockWaitMilliseconds)
        return ["ZFOODCATALOGITEM", "ZDISH"].contains { hasRows(in: $0, of: database) }
    }

    private static func hasRows(in table: String, of database: OpaquePointer) -> Bool {
        func firstStep(_ query: String) -> Int32 {
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            let prepared = sqlite3_prepare_v2(database, query, -1, &statement, nil)
            return prepared == SQLITE_OK ? sqlite3_step(statement) : prepared
        }
        guard firstStep("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = '\(table)'") != SQLITE_DONE else {
            return false
        }
        return firstStep("SELECT 1 FROM \(table) LIMIT 1") != SQLITE_DONE
    }

    static func split(in directory: URL) throws {
        let source = ModelContext(try unsplitContainer(in: directory))
        source.autosaveEnabled = false
        let stored = try source.fetch(FetchDescriptor<FoodCatalogItem>())
        let stayingIDs = foodsToKeepOnDevice(stored, entries: try source.fetch(FetchDescriptor<FoodEntry>()))
        let foods = stored.filter { !stayingIDs.contains($0.id) }
        let dishes = try source.fetch(FetchDescriptor<Dish>())

        try insertMissing(foods: foods, dishes: dishes, in: directory)

        let check = ModelContext(try syncedOnlyContainer(in: directory))
        let foodIDs = Set(try check.fetch(FetchDescriptor<FoodCatalogItem>()).map(\.id))
        let copies = Dictionary(
            try check.fetch(FetchDescriptor<Dish>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        guard foods.allSatisfy({ foodIDs.contains($0.id) }),
              dishes.allSatisfy({ copies[$0.id]?.ingredientsData == $0.ingredientsData })
        else { throw SplitError.copyIncomplete }

        for food in stored where stayingIDs.contains(food.id) {
            source.insert(
                OnDeviceFood(
                    id: food.id,
                    name: food.name,
                    defaultAmountDescription: food.defaultAmountDescription,
                    caloriesPerDefaultAmount: food.caloriesPerDefaultAmount
                )
            )
        }
        stored.forEach(source.delete)
        dishes.forEach(source.delete)
        try source.save()
    }

    private static func foodsToKeepOnDevice(_ foods: [FoodCatalogItem], entries: [FoodEntry]) -> Set<UUID> {
        var logged = Set<String>()
        var fromHealth = Set<String>()
        for entry in entries {
            let name = YourFoods.key(entry.foodName)
            if FoodEntrySourceRepair.isMislabeled(entry) || !entry.isFromAppleHealth {
                logged.insert(name)
            } else {
                fromHealth.insert(name)
            }
        }
        let staying = foods.filter {
            let name = YourFoods.key($0.name)
            return $0.isUserAdded && (fromHealth.contains(name) || !logged.contains(name))
        }
        return Set(staying.map(\.id))
    }

    private static func insertMissing(foods: [FoodCatalogItem], dishes: [Dish], in directory: URL) throws {
        let context = ModelContext(try syncedOnlyContainer(in: directory))
        context.autosaveEnabled = false

        var foodIDs = Set(try context.fetch(FetchDescriptor<FoodCatalogItem>()).map(\.id))
        for food in foods where foodIDs.insert(food.id).inserted {
            context.insert(
                FoodCatalogItem(
                    id: food.id,
                    name: food.name,
                    defaultAmountDescription: food.defaultAmountDescription,
                    caloriesPerDefaultAmount: food.caloriesPerDefaultAmount,
                    isUserAdded: food.isUserAdded
                )
            )
        }

        var copies = Dictionary(
            try context.fetch(FetchDescriptor<Dish>()).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        for dish in dishes {
            if let copy = copies[dish.id] {
                guard copy.ingredientsData != dish.ingredientsData || dish.updatedAt > copy.updatedAt else { continue }
                context.delete(copy)
            }
            let copy = Dish(
                id: dish.id,
                name: dish.name,
                servings: dish.servings,
                ingredientsData: dish.ingredientsData,
                recipeText: dish.recipeText,
                createdAt: dish.createdAt,
                updatedAt: dish.updatedAt
            )
            context.insert(copy)
            copies[dish.id] = copy
        }
        try context.save()
    }

    private static func syncedOnlyContainer(in directory: URL) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(SimplyTrackSchemaV11.syncedModels),
            configurations: [syncedConfiguration(in: directory, cloudKitDatabase: .none)]
        )
    }
}
