import XCTest
@testable import simply_track

@MainActor
final class FoodEntryDraftTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let earlier = Date(timeIntervalSince1970: 1_799_990_000)

    private func draft(_ name: String = "Turon", _ amount: String = "2 pieces", _ calories: String = "380") -> FoodEntryDraft {
        FoodEntryDraft(name: name, amount: amount, caloriesText: calories)
    }

    func testBlankDraftIsBlankEvenWithWhitespace() {
        XCTAssertTrue(FoodEntryDraft().isBlank)
        XCTAssertTrue(draft("  ", "\n", " ").isBlank)
        XCTAssertFalse(draft("Turon", "", "").isBlank)
        XCTAssertFalse(draft("", "", "100").isBlank)
    }

    func testFillKeepsChosenTimeAndSaveChoice() {
        var value = FoodEntryDraft(consumedAt: earlier, saveToCatalog: false)
        value.fill(with: FoodSuggestion(name: "Pandesal", amountDescription: "1 piece", calories: 240, origin: .recent))

        XCTAssertEqual(value.name, "Pandesal")
        XCTAssertEqual(value.amount, "1 piece")
        XCTAssertEqual(value.caloriesText, "240")
        XCTAssertEqual(value.consumedAt, earlier)
        XCTAssertEqual(value.saveToCatalog, false)
    }

    func testPayloadUsesNowWhenNoTimeWasChosen() {
        XCTAssertEqual(draft().payload(now: now, savesByDefault: true)?.consumedAt, now)
    }

    func testPayloadUsesChosenTime() {
        var value = draft()
        value.consumedAt = earlier
        XCTAssertEqual(value.payload(now: now, savesByDefault: true)?.consumedAt, earlier)
    }

    func testPayloadTrimsText() {
        let payload = draft("  Turon \n", " 2 pieces ", " 380 ").payload(now: now, savesByDefault: true)
        XCTAssertEqual(payload?.foodName, "Turon")
        XCTAssertEqual(payload?.amountDescription, "2 pieces")
        XCTAssertEqual(payload?.calories, 380)
    }

    func testInvalidDraftHasNoPayload() {
        XCTAssertNil(FoodEntryDraft().payload(now: now, savesByDefault: true))
        XCTAssertNil(draft("", "1", "100").payload(now: now, savesByDefault: true))
        XCTAssertNil(draft("Turon", "  ", "100").payload(now: now, savesByDefault: true))
        XCTAssertNil(draft("Turon", "1", "abc").payload(now: now, savesByDefault: true))
        XCTAssertNil(draft("Turon", "1", "0").payload(now: now, savesByDefault: true))
        XCTAssertNil(draft("Turon", "1", "10001").payload(now: now, savesByDefault: true))
    }

    func testSaveToCatalogFollowsDefaultUnlessOverridden() {
        var value = draft()
        XCTAssertEqual(value.payload(now: now, savesByDefault: true)?.saveToCatalog, true)
        XCTAssertEqual(value.payload(now: now, savesByDefault: false)?.saveToCatalog, false)

        value.saveToCatalog = false
        XCTAssertEqual(value.payload(now: now, savesByDefault: true)?.saveToCatalog, false)
        value.saveToCatalog = true
        XCTAssertEqual(value.payload(now: now, savesByDefault: false)?.saveToCatalog, true)
    }

    func testIsNewFoodIgnoresCaseAndWhitespace() {
        let catalog = [
            FoodCatalogItem(name: "Pandesal", defaultAmountDescription: "1 piece", caloriesPerDefaultAmount: 240)
        ]
        XCTAssertFalse(FoodSuggestionService.isNewFood("  pandesal ", catalog: catalog))
        XCTAssertFalse(FoodSuggestionService.isNewFood("PANDESAL", catalog: catalog))
        XCTAssertTrue(FoodSuggestionService.isNewFood("Turon", catalog: catalog))
        XCTAssertTrue(FoodSuggestionService.isNewFood("Turon", catalog: []))
        XCTAssertFalse(FoodSuggestionService.isNewFood("   ", catalog: catalog))
        XCTAssertFalse(FoodSuggestionService.isNewFood("", catalog: []))
    }
}
