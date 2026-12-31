import XCTest
@testable import simply_track

@MainActor
final class HealthSourceTests: XCTestCase {
    private let sampleUUID = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func payload(metadata: [String: Any]) -> CalorieEntryPayload {
        HealthKitService.payload(
            sampleUUID: sampleUUID,
            start: start,
            end: start.addingTimeInterval(60),
            kilocalories: 270,
            metadata: metadata
        )
    }

    private func entry(
        id: UUID = UUID(),
        source: String,
        sampleID: String?,
        name: String = "Sinangag",
        amount: String = "1 cup"
    ) -> FoodEntry {
        FoodEntry(id: id, foodName: name, amountDescription: amount, calories: 270, source: source, healthKitSampleIdentifier: sampleID)
    }

    func testPasaSampleMapsToManualEntryWithItsOwnID() {
        let localID = UUID()
        let updatedAt = start.addingTimeInterval(-500)
        let result = payload(metadata: [
            "localEntryID": localID.uuidString,
            "foodName": "Sinangag",
            "amount": "1 cup",
            "updatedAt": updatedAt
        ])

        XCTAssertEqual(result.source, FoodEntrySource.manual)
        XCTAssertEqual(result.id, localID)
        XCTAssertEqual(result.healthKitSampleIdentifier, sampleUUID.uuidString)
        XCTAssertEqual(result.foodName, "Sinangag")
        XCTAssertEqual(result.amountDescription, "1 cup")
        XCTAssertEqual(result.updatedAt, updatedAt)
        XCTAssertEqual(result.consumedAt, start)
    }

    func testSampleWithoutMetadataMapsToHealthEntry() {
        let result = payload(metadata: [:])

        XCTAssertEqual(result.source, FoodEntrySource.healthKit)
        XCTAssertEqual(result.id, sampleUUID)
        XCTAssertEqual(result.foodName, "Health Entry")
        XCTAssertEqual(result.amountDescription, "Imported")
        XCTAssertEqual(result.updatedAt, start.addingTimeInterval(60))
    }

    func testAnUnnamedSampleIsNeverSuggestedOrImported() {
        let unnamed = payload(metadata: [:])
        let stored = entry(source: FoodEntrySource.healthKit, sampleID: UUID().uuidString, name: unnamed.foodName, amount: unnamed.amountDescription)
        stored.consumedAt = start

        XCTAssertTrue(FoodSuggestionService.recents(from: [stored], now: start).isEmpty)
        XCTAssertTrue(HealthImportCandidateService.importedCandidates(from: [unnamed], existingCatalog: []).isEmpty)
        XCTAssertTrue(HealthImportCandidateService.localFallbackCandidates(from: [stored], existingCatalog: []).isEmpty)
    }

    func testInvalidLocalEntryIDIsTreatedAsForeign() {
        let result = payload(metadata: ["localEntryID": "not-a-uuid", "foodName": "Rice"])

        XCTAssertEqual(result.source, FoodEntrySource.healthKit)
        XCTAssertEqual(result.id, sampleUUID)
        XCTAssertEqual(result.foodName, "Rice")
    }

    func testEqualUpdatedAtMergeKeepsManualLabelOnMislabeledEntry() {
        let id = UUID()
        let stamp = start
        let mislabeled = entry(id: id, source: FoodEntrySource.healthKit, sampleID: UUID().uuidString)
        mislabeled.updatedAt = stamp

        let remote = CalorieEntryPayload(
            id: id, foodName: "Sinangag", amountDescription: "1 cup", calories: 270,
            consumedAt: start, updatedAt: stamp, source: FoodEntrySource.manual,
            healthKitSampleIdentifier: mislabeled.healthKitSampleIdentifier
        )
        FoodEntryMergeService.upsert([remote], into: [mislabeled]) { _ in XCTFail("should update, not insert") }
        XCTAssertEqual(mislabeled.source, FoodEntrySource.manual)
    }

    func testUpsertKeepsPayloadSourceForNewEntries() {
        let remote = payload(metadata: [:])
        var inserted: [FoodEntry] = []
        FoodEntryMergeService.upsert([remote], into: []) { inserted.append($0) }

        XCTAssertEqual(inserted.count, 1)
        XCTAssertTrue(inserted[0].isFromAppleHealth)
    }

    func testRepairRelabelsPasaEntriesAndLeavesTheRestAlone() {
        let mislabeled = entry(source: FoodEntrySource.healthKit, sampleID: UUID().uuidString)
        let foreignID = UUID()
        let foreign = entry(id: foreignID, source: FoodEntrySource.healthKit, sampleID: foreignID.uuidString, name: "Health Entry", amount: "Imported")
        let manualNoSample = entry(source: FoodEntrySource.manual, sampleID: nil)
        let healthNoSample = entry(source: FoodEntrySource.healthKit, sampleID: nil)
        let all = [mislabeled, foreign, manualNoSample, healthNoSample]

        XCTAssertEqual(FoodEntrySourceRepair.repair(all), 1)
        XCTAssertEqual(mislabeled.source, FoodEntrySource.manual)
        XCTAssertEqual(foreign.source, FoodEntrySource.healthKit)
        XCTAssertEqual(manualNoSample.source, FoodEntrySource.manual)
        XCTAssertEqual(healthNoSample.source, FoodEntrySource.healthKit)

        XCTAssertEqual(FoodEntrySourceRepair.repair(all), 0)
    }

    func testIsFromAppleHealthFollowsSource() {
        XCTAssertTrue(entry(source: FoodEntrySource.healthKit, sampleID: nil).isFromAppleHealth)
        XCTAssertFalse(entry(source: FoodEntrySource.manual, sampleID: nil).isFromAppleHealth)
    }

    func testLocalFallbackCandidatesIgnoreManualEntriesAndPlaceholders() {
        let foreignID = UUID()
        let entries = [
            entry(source: FoodEntrySource.manual, sampleID: UUID().uuidString, name: "Sinangag"),
            entry(id: foreignID, source: FoodEntrySource.healthKit, sampleID: foreignID.uuidString, name: "Health Entry", amount: "Imported"),
            entry(source: FoodEntrySource.healthKit, sampleID: nil, name: "Oatmeal", amount: "1 bowl")
        ]

        let candidates = HealthImportCandidateService.localFallbackCandidates(from: entries, existingCatalog: [])

        XCTAssertEqual(candidates.map(\.name), ["Oatmeal"])
    }

    func testImportedCandidatesSkipPlaceholders() {
        let placeholder = payload(metadata: [:])
        let real = payload(metadata: ["foodName": "Oatmeal", "amount": "1 bowl"])

        let candidates = HealthImportCandidateService.importedCandidates(from: [placeholder, real], existingCatalog: [])

        XCTAssertEqual(candidates.map(\.name), ["Oatmeal"])
    }
}
