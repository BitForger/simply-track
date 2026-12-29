import XCTest
import SwiftData
@testable import simply_track

/// Food data from Apple Health stays out of the store iCloud syncs until the user moves it there.
@MainActor
final class YourFoodsTests: XCTestCase {
    private var directory: URL!
    private var context: ModelContext!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        context = ModelContext(try StoreLayout.container(in: directory, cloudKitDatabase: .none))
    }

    override func tearDown() async throws {
        context = nil
        try? FileManager.default.removeItem(at: directory)
    }

    private func synced() throws -> [FoodCatalogItem] { try context.fetch(FetchDescriptor<FoodCatalogItem>()) }
    private func onDevice() throws -> [OnDeviceFood] { try context.fetch(FetchDescriptor<OnDeviceFood>()) }

    private func candidate(_ name: String) -> HealthImportCandidate {
        HealthImportCandidate(HealthImportCandidateRecord(name: name, amountDescription: "1 cup", calories: 150))
    }

    func testImportedFoodsStayOnThisDevice() throws {
        let added = HealthFoodImportModel().importItems([candidate("Yogurt")], existingCatalog: [], into: context)
        try context.save()

        XCTAssertEqual(added, 1)
        XCTAssertEqual(try onDevice().map(\.name), ["Yogurt"])
        XCTAssertTrue(try synced().isEmpty)
        XCTAssertFalse(SimplyTrackSchemaV10.syncedModels.contains { $0 == OnDeviceFood.self })
    }

    func testImportSkipsFoodsAlreadyOnThisDevice() throws {
        context.insert(OnDeviceFood(name: "yogurt ", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 150))
        let added = HealthFoodImportModel().importItems([candidate("Yogurt")], existingCatalog: try onDevice(), into: context)
        XCTAssertEqual(added, 0)
    }

    func testTypedFoodIsSavedWithTheSyncedOnes() throws {
        YourFoods.addIfNew(name: "Lugaw", amount: "1 bowl", calories: 180, in: context)
        XCTAssertEqual(try synced().map(\.name), ["Lugaw"])
        XCTAssertTrue(try synced().allSatisfy(\.isUserAdded))
        XCTAssertTrue(try onDevice().isEmpty)
    }

    func testLoggingAnotherAppsMealAgainKeepsItOnThisDevice() throws {
        context.insert(FoodEntry(foodName: "Yogurt", amountDescription: "1 cup", calories: 150, source: FoodEntrySource.healthKit))
        YourFoods.addIfNew(name: " yogurt", amount: "1 cup", calories: 150, in: context)
        YourFoods.addIfNew(name: "Yogurt", amount: "1 cup", calories: 150, in: context)

        XCTAssertEqual(try onDevice().count, 1)
        XCTAssertTrue(try synced().isEmpty)
    }

    func testEditingKeepsAFoodOnThisDeviceUnlessICloudIsChosen() throws {
        let id = UUID()
        context.insert(OnDeviceFood(id: id, name: "Yogurt", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 150))
        try context.save()

        YourFoods.update(id: id, name: "Greek Yogurt", amount: "2 cups", calories: 300, savesToICloud: false, in: context)
        try context.save()
        XCTAssertEqual(try onDevice().map(\.name), ["Greek Yogurt"])
        XCTAssertEqual(try onDevice().map(\.caloriesPerDefaultAmount), [300])
        XCTAssertTrue(try synced().isEmpty)

        YourFoods.update(id: id, name: "Skyr", amount: "1 cup", calories: 130, savesToICloud: true, in: context)
        try context.save()
        XCTAssertTrue(try onDevice().isEmpty)
        let food = try XCTUnwrap(synced().first)
        XCTAssertEqual(food.id, id)
        XCTAssertEqual(food.name, "Skyr")
        XCTAssertEqual(food.caloriesPerDefaultAmount, 130)
        XCTAssertTrue(food.isUserAdded)

        // Gone in the meantime: nothing comes back.
        YourFoods.delete(ids: [id], in: context)
        YourFoods.update(id: id, name: "Skyr", amount: "1 cup", calories: 130, savesToICloud: true, in: context)
        XCTAssertTrue(try synced().isEmpty)
    }

    func testDeleteTakesBothKindsButNotSuggestedFoods() throws {
        let foods = [
            FoodCatalogItem(name: "Rice", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 205),
            FoodCatalogItem(name: "Turon", defaultAmountDescription: "1", caloriesPerDefaultAmount: 190, isUserAdded: true)
        ]
        let yogurt = OnDeviceFood(name: "Yogurt", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 150)
        foods.forEach(context.insert)
        context.insert(yogurt)

        YourFoods.delete(ids: Set(foods.map(\.id) + [yogurt.id]), in: context)
        XCTAssertEqual(try synced().map(\.name), ["Rice"])
        XCTAssertTrue(try onDevice().isEmpty)
    }

    func testOnDeviceFoodsAreOfferedLikeTheRest() {
        let catalog: [any SavedFood] = [
            FoodCatalogItem(name: "Yogurt Drink", defaultAmountDescription: "1 bottle", caloriesPerDefaultAmount: 90),
            OnDeviceFood(name: "Yogurt", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 150)
        ]
        XCTAssertEqual(FoodSuggestionService.catalogSections(catalog, query: "").yours.map(\.name), ["Yogurt"])
        XCTAssertEqual(
            FoodSuggestionService.inlineMatches(query: "yog", recents: [], catalog: catalog).map(\.name),
            ["Yogurt", "Yogurt Drink"]
        )
        XCTAssertFalse(FoodSuggestionService.isNewFood("yogurt", catalog: catalog))
    }
}
