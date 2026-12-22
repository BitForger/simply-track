import XCTest
@testable import simply_track

final class DailyLimitTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testBurnMultiplierByGoal() {
        XCTAssertEqual(NutritionGoal.loseWeight.burnMultiplier, 0.8)
        XCTAssertEqual(NutritionGoal.maintain.burnMultiplier, 1.0)
    }

    func testDailyLimitWithoutActiveCaloriesIsTheTarget() {
        XCTAssertEqual(CalorieSummaryCalculator.dailyLimit(target: 2_000, goal: .loseWeight, activeCalories: 500, includesActiveCalories: false), 2_000)
        XCTAssertEqual(CalorieSummaryCalculator.dailyLimit(target: 2_000, goal: .maintain, activeCalories: 500, includesActiveCalories: false), 2_000)
    }

    func testDailyLimitAddsBurnShareByGoal() {
        XCTAssertEqual(CalorieSummaryCalculator.dailyLimit(target: 2_000, goal: .loseWeight, activeCalories: 500, includesActiveCalories: true), 2_400, accuracy: 0.0001)
        XCTAssertEqual(CalorieSummaryCalculator.dailyLimit(target: 2_000, goal: .maintain, activeCalories: 500, includesActiveCalories: true), 2_500, accuracy: 0.0001)
    }

    func testRemainingAfterMealLeft() {
        let value = CalorieSummaryCalculator.remainingAfterMeal(calories: 360, consumedAt: now, now: now, todayTotal: 1_000, dailyLimit: 2_000)
        XCTAssertEqual(value, 640)
    }

    func testRemainingAfterMealOverIsNegative() {
        let value = CalorieSummaryCalculator.remainingAfterMeal(calories: 700, consumedAt: now, now: now, todayTotal: 1_460, dailyLimit: 2_000)
        XCTAssertEqual(value, -160)
    }

    func testRemainingAfterMealIsNilForAnotherDay() {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
        XCTAssertNil(CalorieSummaryCalculator.remainingAfterMeal(calories: 100, consumedAt: yesterday, now: now, todayTotal: 0, dailyLimit: 2_000))
    }

    func testRemainingAfterMealIsNilWithoutLimitOrWithZeroLimit() {
        XCTAssertNil(CalorieSummaryCalculator.remainingAfterMeal(calories: 100, consumedAt: now, now: now, todayTotal: 0, dailyLimit: nil))
        XCTAssertNil(CalorieSummaryCalculator.remainingAfterMeal(calories: 100, consumedAt: now, now: now, todayTotal: 0, dailyLimit: 0))
    }

    func testRemainingAfterMealIsNilWithoutCalories() {
        XCTAssertNil(CalorieSummaryCalculator.remainingAfterMeal(calories: nil, consumedAt: now, now: now, todayTotal: 0, dailyLimit: 2_000))
    }
}
