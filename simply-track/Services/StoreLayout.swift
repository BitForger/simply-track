import Foundation
import SQLite3
import SwiftData

/// Where Pasa's two stores are and how the single store of earlier builds becomes two.
///
/// - `default.store` holds meals, water, the profile and foods that came from Apple Health. It is never opened with iCloud.
/// - `synced.store` holds dishes, foods and `SyncedSettings`. iCloud can sync it, and it's an ordinary
///   local file when iCloud sync is off.
///
/// Both URLs are given in full. Without one, SwiftData puts a store in the App Group once the app has one,
/// which would open an empty store in place of the user's history.
enum StoreLayout {
    static let localStoreName = "default.store"
    static let syncedStoreName = "synced.store"
    static let lockWaitMilliseconds: Int32 = 2_000

    enum SplitError: Error {
        case copyIncomplete
    }

    // MARK: - Opening

    static func localConfiguration(in directory: URL) -> ModelConfiguration {
        ModelConfiguration(
            "Local",
            schema: Schema(SimplyTrackSchemaV10.localModels),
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
            schema: Schema(SimplyTrackSchemaV10.syncedModels),
            url: directory.appendingPathComponent(syncedStoreName),
            cloudKitDatabase: cloudKitDatabase
        )
    }

    /// Both stores. SwiftData makes every table in both files, but writes and reads each model only in the
    /// store its configuration names, so iCloud never sees a meal, a drink or a profile. Dishes and foods an
    /// earlier build left in `default.store` don't show here, so call `split(in:)` first.
    static func container(
        in directory: URL,
        cloudKitDatabase: ModelConfiguration.CloudKitDatabase
    ) throws -> ModelContainer {
        try ModelContainer(
            for: Schema(SimplyTrackSchemaV10.models),
            configurations: [
                localConfiguration(in: directory),
                syncedConfiguration(in: directory, cloudKitDatabase: cloudKitDatabase)
            ]
        )
    }

    /// Everything in `default.store`, as earlier builds had it. Used on this device only, when the split
    /// couldn't be made, so nothing is out of reach. The split is tried again at the next launch.
    static func unsplitContainer(in directory: URL) throws -> ModelContainer {
        let schema = Schema(SimplyTrackSchemaV10.models)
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

    /// Whether one of the split stores can be opened by itself.
    static func opensAlone(_ storeName: String, in directory: URL) -> Bool {
        let isLocal = storeName == localStoreName
        let configuration = isLocal
            ? localConfiguration(in: directory)
            : syncedConfiguration(in: directory, cloudKitDatabase: .none)
        let models = isLocal ? SimplyTrackSchemaV10.localModels : SimplyTrackSchemaV10.syncedModels
        return (try? ModelContainer(for: Schema(models), configurations: [configuration])) != nil
    }

    // MARK: - Splitting

    /// True while `default.store` still holds foods or dishes, as every earlier build left it. The file itself
    /// answers, so nothing can get out of step with it, not even after restoring a backup.
    static func needsSplit(in directory: URL) -> Bool {
        let url = directory.appendingPathComponent(localStoreName)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }

        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        // Read-write, because a store that wasn't closed cleanly can't be read otherwise.
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let database else {
            return true
        }
        sqlite3_busy_timeout(database, lockWaitMilliseconds)
        return ["ZFOODCATALOGITEM", "ZDISH"].contains { hasRows(in: $0, of: database) }
    }

    /// True as well when the table can't be read. Older stores have no table for dishes.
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

    /// Moves dishes and foods into `synced.store`, except foods that may have come from Apple Health: copies them, checks on disk that they arrived, and only
    /// then removes them from `default.store`. One that was cut short can run again, because what is already
    /// there is matched by ID.
    static func split(in directory: URL) throws {
        let source = ModelContext(try unsplitContainer(in: directory))
        source.autosaveEnabled = false
        let stored = try source.fetch(FetchDescriptor<FoodCatalogItem>())
        let stayingIDs = foodsToKeepOnDevice(stored, entries: try source.fetch(FetchDescriptor<FoodEntry>()))
        let foods = stored.filter { !stayingIDs.contains($0.id) }
        let dishes = try source.fetch(FetchDescriptor<Dish>())

        try insertMissing(foods: foods, dishes: dishes, in: directory)

        // Read back through a new container, so this sees what is on disk.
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

    /// Earlier builds didn't record which of Your Foods were imported from Apple Health. One that was typed in
    /// was saved while logging it, so it needs a meal logged in Pasa under its name, and none from another app.
    /// Any other stays on this device.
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
            // Edited after an attempt that was cut short.
            if let copy = copies[dish.id] {
                guard copy.ingredientsData != dish.ingredientsData || dish.updatedAt > copy.updatedAt else { continue }
                context.delete(copy)
            }
            // The data as it is, so ingredients this build can't read are carried over too.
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
            for: Schema(SimplyTrackSchemaV10.syncedModels),
            configurations: [syncedConfiguration(in: directory, cloudKitDatabase: .none)]
        )
    }
}
