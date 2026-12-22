import XCTest
@testable import simply_track

@MainActor
final class FoodSuggestionServiceTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private var now: Date { date(day: 23, hour: 12, minute: 45) }

    private func date(month: Int = 12, day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func entry(_ name: String, _ amount: String = "1 cup", _ calories: Double = 100, at consumedAt: Date? = nil) -> FoodEntry {
        FoodEntry(foodName: name, amountDescription: amount, calories: calories, consumedAt: consumedAt ?? date(day: 22))
    }

    private func item(_ name: String, _ amount: String = "1 cup", _ calories: Double = 100, userAdded: Bool = false) -> FoodCatalogItem {
        FoodCatalogItem(name: name, defaultAmountDescription: amount, caloriesPerDefaultAmount: calories, isUserAdded: userAdded)
    }

    private func recents(_ entries: [FoodEntry]) -> [FoodSuggestion] {
        FoodSuggestionService.recents(from: entries, now: now, calendar: calendar)
    }

    private var history: [FoodEntry] {
        func repeated(_ name: String, _ count: Int, lastDay: Int) -> [FoodEntry] {
            (0..<count).map { entry(name, at: date(day: lastDay - $0)) }
        }
        return repeated("Banana", 1, lastDay: 22)
            + repeated("Kape't gatas", 3, lastDay: 20)
            + repeated("Sinigang na baboy", 2, lastDay: 22)
            + repeated("Pandesal", 3, lastDay: 23)
            + repeated("Chicken adobo", 5, lastDay: 22)
            + repeated("Sinangag", 6, lastDay: 22)
            + repeated("Turon", 1, lastDay: 10)
    }

    func testRecentsRankByCountThenRecencyAndStopAtSix() {
        XCTAssertEqual(
            recents(history).map(\.name),
            ["Sinangag", "Chicken adobo", "Pandesal", "Kape't gatas", "Sinigang na baboy", "Banana"]
        )
    }

    func testPayloadCarriesTheFoodAndTheChosenTimeAndSaveFlag() {
        let food = FoodSuggestion(name: "Turon", amountDescription: "1 piece", calories: 180, origin: .recent)
        let payload = food.payload(consumedAt: now, saveToCatalog: false)
        XCTAssertEqual(payload, AddFoodEntryPayload(
            foodName: "Turon",
            amountDescription: "1 piece",
            calories: 180,
            consumedAt: now,
            saveToCatalog: false
        ))
    }

    func testRecentsExcludeHealthPlaceholders() {
        let placeholders = (0..<10).map { _ in entry("Health Entry", "Imported") }
        XCTAssertEqual(recents(placeholders + [entry("Banana")]).map(\.name), ["Banana"])
    }

    func testRecentsCoverThirtyDaysUpToNow() {
        let result = recents([
            entry("Thirty days", at: date(month: 11, day: 23, hour: 0)),
            entry("Thirty-one days", at: date(month: 11, day: 22, hour: 23)),
            entry("Later today", at: date(day: 23, hour: 18))
        ])
        XCTAssertEqual(result.map(\.name), ["Thirty days"])
    }

    func testRecentsGroupIgnoringCaseAndSpacingAndUseNewestValues() {
        let result = recents([
            entry("Sinangag", "1 cup", 270, at: date(day: 22)),
            entry(" sinangag ", "1 Cup ", 250, at: date(day: 20)),
            entry("Sinangag", "2 cups", 540, at: date(day: 21))
        ])

        XCTAssertEqual(result.map(\.name), ["Sinangag", "Sinangag"])
        XCTAssertEqual(result.map(\.amountDescription), ["1 cup", "2 cups"])
        XCTAssertEqual(result.first?.calories, 270)
    }

    func testInlineMatchesNeedTwoCharactersAndPreferPrefixes() {
        let recentFoods = recents(history)
        let catalog = [item("Sisig", userAdded: true), item("Sili"), item("Kamatis with sili")]

        func names(_ query: String) -> [String] {
            FoodSuggestionService.inlineMatches(query: query, recents: recentFoods, catalog: catalog).map(\.name)
        }

        XCTAssertEqual(
            FoodSuggestionService.inlineMatches(query: "si", recents: recentFoods, catalog: []).map(\.name),
            ["Sinangag", "Sinigang na baboy"]
        )
        XCTAssertEqual(names("s"), [])
        XCTAssertEqual(names("  "), [])
        XCTAssertEqual(names("si"), ["Sinangag", "Sinigang na baboy", "Sisig"])
        XCTAssertEqual(names("sili"), ["Sili", "Kamatis with sili"])
    }

    func testInlineMatchesShowARecentFoodOnceWithItsRecentValues() {
        let recentFoods = recents([entry("Sinangag", "1 cup", 270)])
        let matches = FoodSuggestionService.inlineMatches(
            query: "sin",
            recents: recentFoods,
            catalog: [item("sinangag", "1 plate", 400, userAdded: true)]
        )

        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.calories, 270)
        XCTAssertEqual(matches.first?.origin, .recent)
    }

    func testInlineMatchesDropAFoodThatAlreadyFillsTheForm() {
        let catalog = [item("Banana", "1 medium", 105)]

        XCTAssertTrue(FoodSuggestionService.inlineMatches(query: "banana", recents: [], catalog: catalog, amount: "1 medium", calories: 105).isEmpty)
        XCTAssertEqual(FoodSuggestionService.inlineMatches(query: "banana", recents: [], catalog: catalog, amount: "", calories: nil).count, 1)
    }

    func testCatalogSectionsSplitAndFilter() {
        let catalog = [item("Banana"), item("Turon", userAdded: true), item("Adobo", userAdded: true), item("Cooked Rice")]

        let all = FoodSuggestionService.catalogSections(catalog, query: "")
        XCTAssertEqual(all.yours.map(\.name), ["Adobo", "Turon"])
        XCTAssertEqual(all.suggested.map(\.name), ["Banana", "Cooked Rice"])

        let filtered = FoodSuggestionService.catalogSections(catalog, query: "BAN")
        XCTAssertEqual(filtered.suggested.map(\.name), ["Banana"])
        XCTAssertTrue(filtered.yours.isEmpty)

        let none = FoodSuggestionService.catalogSections(catalog, query: "zzz")
        XCTAssertTrue(none.yours.isEmpty && none.suggested.isEmpty)
    }

    func testCaloriesTextHasNoGroupingSeparator() {
        XCTAssertEqual(FoodSuggestion(name: "a", amountDescription: "b", calories: 1200, origin: .recent).caloriesText, "1200")
        XCTAssertEqual(FoodSuggestion(name: "a", amountDescription: "b", calories: 206.5, origin: .recent).caloriesText, "206.5")
    }
}
