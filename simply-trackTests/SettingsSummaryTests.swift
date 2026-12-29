import XCTest
import SwiftData
@testable import simply_track

final class SettingsSummaryTests: XCTestCase {
    private let locale = Locale(identifier: "en_US")

    func testProfileValue() {
        XCTAssertEqual(
            SettingsSummary.profileValue(age: 30, heightCm: 175, weightKg: 75, locale: locale),
            "30 · 175 cm · 75 kg"
        )
        XCTAssertEqual(
            SettingsSummary.profileValue(age: 41, heightCm: 162.6, weightKg: 58.4, locale: locale),
            "41 · 163 cm · 58 kg"
        )
    }

    func testTargetsValue() {
        XCTAssertEqual(SettingsSummary.targetsValue(daily: 2_300, locale: locale), "2,300 a day")
        XCTAssertEqual(SettingsSummary.targetsValue(daily: 2_334.6, locale: locale), "2,335 a day")
    }

    func testWaterValue() {
        XCTAssertEqual(SettingsSummary.waterValue(tracksWater: false, targetMl: 2_900, locale: locale), "Off")
        XCTAssertEqual(SettingsSummary.waterValue(tracksWater: true, targetMl: 2_900, locale: locale), "2,900 mL a day")
        XCTAssertEqual(SettingsSummary.waterValue(tracksWater: true, targetMl: 2_900, units: .us, locale: locale), "98 fl oz a day")
    }

    func testPrivacyValue() {
        XCTAssertEqual(SettingsSummary.privacyValue(useHealthSync: true), "Health on")
        XCTAssertEqual(SettingsSummary.privacyValue(useHealthSync: false), "Health off")
        XCTAssertEqual(SettingsSummary.privacyValue(useHealthSync: true, iCloudError: .cloudKitQuotaExceeded), "iCloud full")
        XCTAssertEqual(SettingsSummary.privacyValue(useHealthSync: true, iCloudError: .cloudKitUnavailable), "iCloud not syncing")
    }
}

final class TargetInputTests: XCTestCase {
    func testDailyTargetIsClampedTo800Through6000() {
        XCTAssertEqual(TargetInput.clamp(daily: "2300"), 2_300)
        XCTAssertEqual(TargetInput.clamp(daily: "799"), 800)
        XCTAssertEqual(TargetInput.clamp(daily: "800"), 800)
        XCTAssertEqual(TargetInput.clamp(daily: "6000"), 6_000)
        XCTAssertEqual(TargetInput.clamp(daily: "6001"), 6_000)
        XCTAssertEqual(TargetInput.clamp(daily: "5"), 800)
    }

    func testWeeklyTargetIsClampedTo5600Through42000() {
        XCTAssertEqual(TargetInput.clamp(weekly: "16100"), 16_100)
        XCTAssertEqual(TargetInput.clamp(weekly: "5599"), 5_600)
        XCTAssertEqual(TargetInput.clamp(weekly: "5600"), 5_600)
        XCTAssertEqual(TargetInput.clamp(weekly: "42000"), 42_000)
        XCTAssertEqual(TargetInput.clamp(weekly: "42001"), 42_000)
    }

    func testNonDigitsAreIgnoredAndNoDigitsGivesNil() {
        XCTAssertEqual(TargetInput.sanitize("2,300 cal"), "2300")
        XCTAssertEqual(TargetInput.clamp(daily: "2,300 cal"), 2_300)
        XCTAssertNil(TargetInput.clamp(daily: ""))
        XCTAssertNil(TargetInput.clamp(daily: "abc"))
        XCTAssertNil(TargetInput.clamp(weekly: " - "))
    }

    func testATargetTooSmallWaitsWhileTypingAndOneTooLargeIsLimited() {
        XCTAssertEqual(["2", "23", "230", "2300", "23000"].map(TargetInput.typed(daily:)), [nil, nil, nil, 2_300, 6_000])
        XCTAssertEqual(["1", "16", "161", "1610", "16100"].map(TargetInput.typed(weekly:)), [nil, nil, nil, nil, 16_100])
        XCTAssertEqual(["", "abc"].map(TargetInput.typed(daily:)), [nil, nil])
        XCTAssertEqual(["2", "21", "210", "2100", "21000"].map { WaterTargetCalculator.typedCustomTarget($0, units: .metric) }, [nil, nil, nil, 2_100, 5_000])
        XCTAssertNil(WaterTargetCalculator.typedCustomTarget("7", units: .us))
        XCTAssertEqual(try XCTUnwrap(WaterTargetCalculator.typedCustomTarget("71", units: .us)), 2_099.7, accuracy: 0.1)
    }

    func testVeryLongInputClampsInsteadOfOverflowing() {
        XCTAssertEqual(TargetInput.clamp(daily: String(repeating: "9", count: 40)), 6_000)
        XCTAssertEqual(TargetInput.clamp(weekly: String(repeating: "9", count: 40)), 42_000)
    }
}

@MainActor
final class SettingsSaveControllerTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: UserProfile.self, FoodEntry.self, FoodCatalogItem.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    func testScheduledSavesAreDebouncedIntoOne() async throws {
        let context = try makeContext()
        let controller = SettingsSaveController(debounce: .milliseconds(40))
        let profile = UserProfile()
        context.insert(profile)

        controller.scheduleSave(context)
        controller.scheduleSave(context)
        XCTAssertTrue(controller.hasPendingSave)
        XCTAssertTrue(context.hasChanges)

        try await Task.sleep(for: .milliseconds(150))

        XCTAssertFalse(controller.hasPendingSave)
        XCTAssertFalse(context.hasChanges)
        XCTAssertFalse(controller.showingSaveError)
    }

    func testCommitNowSavesAndCancelsTheWaitingSave() throws {
        let context = try makeContext()
        let controller = SettingsSaveController(debounce: .seconds(60))
        let profile = UserProfile()
        context.insert(profile)

        controller.scheduleSave(context)
        profile.age = 44
        controller.commitNow(context)

        XCTAssertFalse(controller.hasPendingSave)
        XCTAssertFalse(context.hasChanges)
    }
}
