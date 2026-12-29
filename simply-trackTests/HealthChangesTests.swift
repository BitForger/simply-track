import XCTest
import HealthKit
@testable import simply_track

@MainActor
final class HealthChangesTests: XCTestCase {
    private func entries(_ count: Int) -> [(id: UUID, sampleID: String?)] {
        (0..<count).map { (id: UUID(), sampleID: "sample-\($0)") }
    }

    func testOnlyReportedSamplesAreCandidates() {
        let entries = entries(4) + [(id: UUID(), sampleID: nil)]
        XCTAssertEqual(
            HealthDeletions.candidates(among: entries, deletedSampleIDs: ["sample-1", "unknown"], hasEarlierAnchor: true),
            [entries[1].id]
        )
        XCTAssertTrue(HealthDeletions.candidates(among: entries, deletedSampleIDs: [], hasEarlierAnchor: true).isEmpty)
    }

    /// Meals deleted in Health before Pasa followed deletions were kept, and stay.
    func testTheFirstLookDeletesNothing() {
        XCTAssertTrue(HealthDeletions.candidates(among: entries(3), deletedSampleIDs: ["sample-1"], hasEarlierAnchor: false).isEmpty)
    }

    func testErasingHealthDataKeepsPasasCopy() {
        let entries = entries(30)
        let all = Set(entries.compactMap(\.sampleID))
        XCTAssertTrue(HealthDeletions.candidates(among: entries, deletedSampleIDs: all, hasEarlierAnchor: true).isEmpty)

        // Also for someone who has only just started.
        let start = self.entries(4)
        XCTAssertTrue(HealthDeletions.candidates(among: start, deletedSampleIDs: all, hasEarlierAnchor: true).isEmpty)
        XCTAssertEqual(HealthDeletions.candidates(among: self.entries(1), deletedSampleIDs: all, hasEarlierAnchor: true).count, 1)

        let few = Set((0..<12).map { "sample-\($0)" })
        XCTAssertEqual(HealthDeletions.candidates(among: entries, deletedSampleIDs: few, hasEarlierAnchor: true).count, 12)
    }

    func testAnchorsAreKeptPerTypeAndLeftOutOfBackups() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let anchors = HealthAnchorStore(directory: directory)

        anchors.save(Data("one".utf8), for: .meals)
        anchors.save(Data("two".utf8), for: .meals)
        XCTAssertEqual(anchors.load(.meals), Data("two".utf8))
        XCTAssertNil(anchors.load(.water))

        let file = directory.appendingPathComponent("health-anchor-meals")
        XCTAssertEqual(try file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testDeletedIDsSurviveARelaunch() throws {
        let suite = "HealthChangesTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.removePersistentDomain(forName: suite)
        let meal = CalorieEntryPayload(foodName: "Lugaw", amountDescription: "1 bowl", calories: 180, consumedAt: .now, updatedAt: .now, source: FoodEntrySource.manual)

        FoodEntryHealthQueue(deletedIDsKey: "ids", defaults: defaults).recordDeletion(of: [meal])
        XCTAssertTrue(FoodEntryHealthQueue(deletedIDsKey: "ids", defaults: defaults).withoutDeleted([meal]).isEmpty)
        XCTAssertEqual(FoodEntryHealthQueue().withoutDeleted([meal]), [meal])
    }

    func testBodyValuesFromHealth() {
        let now = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 12, day: 28).date!
        let values = HealthBodyValues(
            sex: .female, birthday: DateComponents(year: 1992, month: 12, day: 29), heightCm: 162.6, weightKg: 68.04, now: now
        )
        XCTAssertEqual(values, HealthBodyValues(sex: .female, age: 33, heightCm: 163, weightKg: 68))
    }

    func testBodyValuesPasaCannotUseAreLeftOut() {
        let values = HealthBodyValues(sex: .other, birthday: DateComponents(year: 2024, month: 1, day: 1), heightCm: 40, weightKg: nil)
        XCTAssertTrue(values.isEmpty)
        XCTAssertTrue(HealthBodyValues(sex: .notSet, birthday: nil, heightCm: nil, weightKg: 900).isEmpty)
    }
}
