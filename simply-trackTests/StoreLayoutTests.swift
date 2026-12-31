import XCTest
import SQLite3
import SwiftData
@testable import simply_track

@MainActor
final class StoreLayoutTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func earlierContainer(
        _ models: [any PersistentModel.Type],
        cloudKitDatabase: ModelConfiguration.CloudKitDatabase = .none
    ) throws -> ModelContainer {
        let schema = Schema(models)
        let url = directory.appendingPathComponent("default.store")
        return try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, url: url, cloudKitDatabase: cloudKitDatabase)]
        )
    }

    private let mealID = UUID()
    private let waterID = UUID()
    private let foodID = UUID()
    private let dishID = UUID()

    private func fillEarlier(_ context: ModelContext, withDish: Bool = true) throws {
        let profile = SimplyTrackSchemaV8.UserProfile(age: 34, weightKg: 68, dailyCalorieTarget: 1_880, tracksWater: true)
        try fill(context, withDish: withDish, profile: profile)
    }

    private func fill(
        _ context: ModelContext,
        withDish: Bool = true,
        profile: any PersistentModel = UserProfile(age: 34, weightKg: 68, dailyCalorieTarget: 1_880, tracksWater: true)
    ) throws {
        context.insert(FoodEntry(id: mealID, foodName: "Pandesal", amountDescription: "2 pieces", calories: 240))
        context.insert(FoodEntry(foodName: "turon ", amountDescription: "2 pieces", calories: 380, consumedAt: .distantPast))
        context.insert(WaterEntry(id: waterID, milliliters: 500))
        context.insert(profile)
        context.insert(FoodCatalogItem(id: foodID, name: "Turon", defaultAmountDescription: "2 pieces", caloriesPerDefaultAmount: 380, isUserAdded: true))
        context.insert(FoodCatalogItem(name: "Rice", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 205))
        if withDish {
            context.insert(Dish(id: dishID, name: "Adobo", servings: 6, ingredientsData: Data("unreadable".utf8), recipeText: "Simmer."))
        }
        try context.save()
    }

    private func openSplit(cloudKitDatabase: ModelConfiguration.CloudKitDatabase = .none) throws -> ModelContext {
        if StoreLayout.needsSplit(in: directory) {
            try StoreLayout.split(in: directory)
        }
        return ModelContext(try StoreLayout.container(in: directory, cloudKitDatabase: cloudKitDatabase))
    }

    private func assertNothingLost(_ context: ModelContext, withDish: Bool = true, line: UInt = #line) throws {
        let meals = try context.fetch(FetchDescriptor<FoodEntry>())
        XCTAssertEqual(meals.count, 2, line: line)
        let meal = try XCTUnwrap(meals.first { $0.id == mealID }, line: line)
        XCTAssertEqual(meal.calories, 240, line: line)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WaterEntry>()).map(\.id), [waterID], line: line)

        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        XCTAssertEqual(profiles.map(\.age), [34], line: line)
        XCTAssertEqual(profiles.map(\.weightKg), [68], line: line)
        XCTAssertEqual(profiles.map(\.dailyCalorieTarget), [1_880], line: line)
        XCTAssertEqual(profiles.map(\.tracksWater), [true], line: line)

        let foods = try context.fetch(FetchDescriptor<FoodCatalogItem>(sortBy: [SortDescriptor(\.name)]))
        XCTAssertEqual(foods.map(\.name), ["Rice", "Turon"], line: line)
        XCTAssertEqual(foods.last?.id, foodID, line: line)
        XCTAssertEqual(foods.map(\.isUserAdded), [false, true], line: line)

        let dishes = try context.fetch(FetchDescriptor<Dish>())
        XCTAssertEqual(dishes.map(\.id), withDish ? [dishID] : [], line: line)
        if withDish {
            XCTAssertEqual(dishes.first?.ingredientsData, Data("unreadable".utf8), line: line)
            XCTAssertEqual(dishes.first?.recipeText, "Simmer.", line: line)
        }
    }

    func testANewInstallHasNothingToSplit() throws {
        XCTAssertFalse(StoreLayout.needsSplit(in: directory))
        try fill(openSplit())

        XCTAssertFalse(StoreLayout.needsSplit(in: directory))
        try assertNothingLost(openSplit())
    }

    func testV9StoreSplitsWithNothingLost() throws {
        try fillEarlier(ModelContext(earlierContainer(SimplyTrackSchemaV9.models)))
        XCTAssertTrue(StoreLayout.needsSplit(in: directory))

        try assertNothingLost(openSplit())
        XCTAssertFalse(StoreLayout.needsSplit(in: directory))
        try assertNothingLost(openSplit())
    }

    func testV8StoreSplitsWithNothingLost() throws {
        try fillEarlier(ModelContext(earlierContainer(SimplyTrackSchemaV8.models)), withDish: false)
        try assertNothingLost(openSplit(), withDish: false)
    }

    func testV10StoresOpenWithNothingLost() throws {
        try {
            let container = try ModelContainer(
                for: Schema(SimplyTrackSchemaV10.models),
                configurations: [
                    ModelConfiguration(
                        "Local", schema: Schema(SimplyTrackSchemaV10.localModels),
                        url: directory.appendingPathComponent("default.store"), cloudKitDatabase: .none
                    ),
                    ModelConfiguration(
                        "Synced", schema: Schema(SimplyTrackSchemaV10.syncedModels),
                        url: directory.appendingPathComponent("synced.store"), cloudKitDatabase: .none
                    )
                ]
            )
            try fillEarlier(ModelContext(container))
        }()

        XCTAssertFalse(StoreLayout.needsSplit(in: directory))
        let context = try openSplit()
        try assertNothingLost(context)
        let profile = try XCTUnwrap(context.fetch(FetchDescriptor<UserProfile>()).first)
        XCTAssertFalse(profile.hasEnteredBody)
        XCTAssertTrue(ProfileStore.hasBody(profile))
    }

    func testStoreThatWasSyncingSplitsWithNothingLost() throws {
        try fillEarlier(ModelContext(earlierContainer(SimplyTrackSchemaV9.models, cloudKitDatabase: .private("iCloud.dev.bitforger.simplytrack"))))

        let context = try openSplit()
        try assertNothingLost(context)
        context.insert(FoodEntry(foodName: "Lugaw", amountDescription: "1 bowl", calories: 180))
        try context.save()
        XCTAssertEqual(try openSplit().fetchCount(FetchDescriptor<FoodEntry>()), 3)
    }

    func testASplitThatWasCutShortRunsAgainWithoutDuplicates() throws {
        let foods = directory.appendingPathComponent("default.store")
        try fillEarlier(ModelContext(earlierContainer(SimplyTrackSchemaV9.models)))
        let before = directory.appendingPathComponent("before.sqlite")
        try simply_trackApp.createSQLiteSnapshot(from: foods, to: before)
        try StoreLayout.split(in: directory)
        for name in ["default.store", "default.store-wal", "default.store-shm"] {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
        try FileManager.default.moveItem(at: before, to: foods)

        XCTAssertTrue(StoreLayout.needsSplit(in: directory))
        try assertNothingLost(openSplit())
    }

    func testFoodsThatMayHaveComeFromHealthStayOnThisDevice() throws {
        let context = ModelContext(try earlierContainer(SimplyTrackSchemaV9.models))
        let sample = UUID()
        let imported = UUID()
        for name in ["Imported", "Also Logged Elsewhere", "Typed", "Relabeled"] {
            context.insert(FoodCatalogItem(id: name == "Imported" ? imported : UUID(), name: name, defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 150, isUserAdded: true))
        }
        context.insert(FoodCatalogItem(name: "Rice", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 205))
        for name in ["Also Logged Elsewhere", "Typed"] {
            context.insert(FoodEntry(foodName: name, amountDescription: "1 cup", calories: 150))
        }
        context.insert(FoodEntry(id: sample, foodName: "Also Logged Elsewhere", amountDescription: "1 cup", calories: 150, source: FoodEntrySource.healthKit, healthKitSampleIdentifier: sample.uuidString))
        context.insert(FoodEntry(foodName: "Relabeled", amountDescription: "1 cup", calories: 150, source: FoodEntrySource.healthKit, healthKitSampleIdentifier: UUID().uuidString))
        try context.save()

        let split = try openSplit()
        XCTAssertEqual(try split.fetch(FetchDescriptor<FoodCatalogItem>()).map(\.name).sorted(), ["Relabeled", "Rice", "Typed"])
        let staying = try split.fetch(FetchDescriptor<OnDeviceFood>(sortBy: [SortDescriptor(\.name)]))
        XCTAssertEqual(staying.map(\.name), ["Also Logged Elsewhere", "Imported"])
        XCTAssertEqual(staying.last?.id, imported)
        XCTAssertEqual(staying.map(\.caloriesPerDefaultAmount), [150, 150])
        XCTAssertEqual(try rows("ZONDEVICEFOOD", in: "synced.store"), 0)
        XCTAssertFalse(StoreLayout.needsSplit(in: directory))
    }

    func testDeletedFoodStaysDeleted() throws {
        try fillEarlier(ModelContext(earlierContainer(SimplyTrackSchemaV9.models)))
        let context = try openSplit()
        try context.fetch(FetchDescriptor<FoodCatalogItem>()).forEach(context.delete)
        try context.save()

        XCTAssertEqual(try openSplit().fetchCount(FetchDescriptor<FoodCatalogItem>()), 0)
    }

    func testStoreThatCannotBeSplitStillOpensWhole() throws {
        try fillEarlier(ModelContext(earlierContainer(SimplyTrackSchemaV9.models)))
        let blocked = directory.appendingPathComponent(StoreLayout.syncedStoreName)
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)

        XCTAssertThrowsError(try StoreLayout.split(in: directory))
        try assertNothingLost(ModelContext(StoreLayout.unsplitContainer(in: directory)))

        try FileManager.default.removeItem(at: blocked)
        try assertNothingLost(openSplit())
    }

    func testTurningICloudOnAndOffKeepsEverything() throws {
        try fill(openSplit())
        try assertNothingLost(openSplit(cloudKitDatabase: .private("iCloud.dev.bitforger.simplytrack")))
        try assertNothingLost(openSplit())
    }

    func testMealsWaterAndBodyDetailsAreNeverInTheSyncedStore() throws {
        XCTAssertNil(StoreLayout.localConfiguration(in: directory).cloudKitContainerIdentifier)
        try fill(openSplit(cloudKitDatabase: .private("iCloud.dev.bitforger.simplytrack")))

        XCTAssertEqual(try rows("ZFOODCATALOGITEM", in: "synced.store"), 2)
        XCTAssertEqual(try rows("ZDISH", in: "synced.store"), 1)
        for table in ["ZFOODENTRY", "ZWATERENTRY", "ZUSERPROFILE"] {
            XCTAssertEqual(try rows(table, in: "synced.store"), 0, table)
            XCTAssertEqual(try rows(table, in: "default.store"), table == "ZFOODENTRY" ? 2 : 1, table)
        }

        let settings = try XCTUnwrap(Schema(SimplyTrackSchemaV11.syncedModels).entities.first { $0.name == "SyncedSettings" })
        for name in ["age", "sexRawValue", "heightCm", "weightKg", "leanBodyMassKg", "hasEnteredBody"] {
            XCTAssertFalse(settings.attributes.contains { $0.name == name }, name)
        }
    }

    private func rows(_ table: String, in store: String) throws -> Int {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        XCTAssertEqual(sqlite3_open(directory.appendingPathComponent(store).path, &database), SQLITE_OK)
        sqlite3_busy_timeout(database, 5_000)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        XCTAssertEqual(sqlite3_prepare_v2(database, "SELECT COUNT(*) FROM \(table)", -1, &statement, nil), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(statement), SQLITE_ROW)
        return Int(sqlite3_column_int(statement, 0))
    }

    func testALockedStoreIsWaitedForInsteadOfSplitAgain() throws {
        let unlocked = try lockEmptyStoreBriefly()
        XCTAssertFalse(StoreLayout.needsSplit(in: directory))
        wait(for: [unlocked], timeout: 5)
    }

    func testALockedStoreIsStillBackedUp() throws {
        let unlocked = try lockEmptyStoreBriefly()
        try simply_trackApp.createSQLiteSnapshot(
            from: directory.appendingPathComponent(StoreLayout.localStoreName),
            to: directory.appendingPathComponent("backup.sqlite")
        )
        XCTAssertEqual(try rows("ZFOODCATALOGITEM", in: "backup.sqlite"), 0)
        wait(for: [unlocked], timeout: 5)
    }

    private func lockEmptyStoreBriefly() throws -> XCTestExpectation {
        var opened: OpaquePointer?
        let path = directory.appendingPathComponent(StoreLayout.localStoreName).path
        XCTAssertEqual(sqlite3_open(path, &opened), SQLITE_OK)
        nonisolated(unsafe) let database = try XCTUnwrap(opened)
        let lock = "CREATE TABLE ZFOODCATALOGITEM (Z_PK INTEGER); BEGIN EXCLUSIVE"
        XCTAssertEqual(sqlite3_exec(database, lock, nil, nil, nil), SQLITE_OK)

        let unlocked = expectation(description: "The store is unlocked")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) {
            sqlite3_exec(database, "COMMIT", nil, nil, nil)
            sqlite3_close(database)
            unlocked.fulfill()
        }
        return unlocked
    }

    func testStoresStayInTheDirectoryTheyAreGiven() {
        let support = URL.applicationSupportDirectory
        XCTAssertEqual(StoreLayout.localConfiguration(in: support).url, support.appendingPathComponent("default.store"))
        for database in [ModelConfiguration.CloudKitDatabase.none, .automatic] {
            XCTAssertEqual(
                StoreLayout.syncedConfiguration(in: support, cloudKitDatabase: database).url,
                support.appendingPathComponent("synced.store")
            )
        }
    }
}
