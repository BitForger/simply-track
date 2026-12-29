import XCTest
import SwiftData
@testable import simply_track

@MainActor
final class QuickLogUndoTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let schema = Schema(SimplyTrackSchemaV11.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    private func payload(id: UUID, sampleID: String? = nil) -> CalorieEntryPayload {
        CalorieEntryPayload(id: id, foodName: "Sinangag", amountDescription: "1 cup", calories: 270, consumedAt: .now, updatedAt: .now, source: FoodEntrySource.manual, healthKitSampleIdentifier: sampleID)
    }

    func testUndoReturnsTheLoggedEntryOnce() {
        var session = QuickLogSession()
        let entryID = UUID()
        XCTAssertFalse(session.hasLogged)

        session.record("sinangag|1 cup", entryID: entryID, consumedAt: .now)
        XCTAssertTrue(session.hasLogged)

        XCTAssertEqual(session.undo("sinangag|1 cup"), entryID)
        XCTAssertNil(session.undo("sinangag|1 cup"))
        XCTAssertFalse(session.hasLogged)
    }

    func testDeletingByIDRemovesOnlyThoseEntries() throws {
        let context = try makeContext()
        let logged = FoodEntry(foodName: "Sinangag", amountDescription: "1 cup", calories: 270)
        let kept = FoodEntry(foodName: "Chicken adobo", amountDescription: "1 cup", calories: 410)
        context.insert(logged)
        context.insert(kept)

        let removed = FoodEntryDeletionService.delete(ids: [logged.id], from: context)

        XCTAssertEqual(removed.map(\.id), [logged.id])
        XCTAssertEqual(try context.fetch(FetchDescriptor<FoodEntry>()).map(\.id), [kept.id])
    }

    func testDeletedEntriesAreNotBroughtBackBySync() {
        let queue = FoodEntryHealthQueue()
        let own = UUID()
        let foreign = UUID()

        queue.recordDeletion(of: [payload(id: own, sampleID: UUID().uuidString), payload(id: foreign, sampleID: foreign.uuidString)])

        XCTAssertEqual(queue.withoutDeleted([payload(id: own), payload(id: foreign)]).map(\.id), [foreign])
    }

    func testHealthWorkRunsInTheOrderItWasRequested() async {
        let queue = FoodEntryHealthQueue()
        var steps: [String] = []

        queue.enqueue {
            try? await Task.sleep(for: .milliseconds(50))
            steps.append("push")
        }
        await queue.enqueue { steps.append("delete") }.value

        XCTAssertEqual(steps, ["push", "delete"])
    }
}
