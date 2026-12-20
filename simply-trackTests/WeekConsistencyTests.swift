import XCTest
@testable import simply_track

final class WeekConsistencyTests: XCTestCase {
    private let d = 2_300.0
    private let w = 16_100.0

    private func summarize(
        totals: [Double],
        logged: Set<Int>? = nil,
        today: Int,
        daily: Double? = nil,
        weekly: Double? = nil,
        bonuses: [Double] = []
    ) -> WeekConsistency {
        var padded = totals
        while padded.count < 7 { padded.append(0) }
        // By default every day with a positive total counts as logged.
        let loggedDays = logged ?? Set(padded.indices.filter { padded[$0] > 0 })
        return WeekConsistencyCalculator.summarize(
            dayTotals: padded,
            loggedDays: loggedDays,
            todayIndex: today,
            dailyTarget: daily ?? d,
            weeklyTarget: weekly ?? w,
            dayBonuses: bonuses
        )
    }

    // MARK: - Worked examples

    func testS1NormalWednesdayIsFineAndTwoOfThreeOnTarget() {
        let result = summarize(totals: [2_150, 2_480, 2_050, 1_240], today: 3)

        XCTAssertEqual(result.dayStatuses, [.onTarget, .over, .onTarget, nil, nil, nil, nil])
        XCTAssertEqual(result.onTargetDays, 2)
        XCTAssertEqual(result.loggedCompletedDays, 3)
        XCTAssertEqual(result.notLoggedDays, [])
        XCTAssertEqual(result.projection, 15_880, accuracy: 0.001)
        XCTAssertEqual(result.weekState, .fine)
    }

    func testS2SundayHasNoJudgedDaysAndIsFine() {
        let result = summarize(totals: [330], today: 0)

        XCTAssertEqual(result.dayStatuses, Array(repeating: nil, count: 7))
        XCTAssertEqual(result.onTargetDays, 0)
        XCTAssertEqual(result.loggedCompletedDays, 0)
        XCTAssertEqual(result.projection, 16_100, accuracy: 0.001)
        XCTAssertEqual(result.weekState, .fine)
    }

    func testS3ForgottenDayCountsAsZeroAndNeverWarns() {
        let result = summarize(totals: [2_150, 2_480, 0, 0], logged: [0, 1], today: 3)

        XCTAssertEqual(result.dayStatuses, [.onTarget, .over, .notLogged, nil, nil, nil, nil])
        XCTAssertEqual(result.onTargetDays, 1)
        XCTAssertEqual(result.loggedCompletedDays, 2)
        XCTAssertEqual(result.notLoggedDays, [2])
        XCTAssertEqual(result.projection, 13_830, accuracy: 0.001)
        XCTAssertEqual(result.weekState, .fine)
    }

    func testS4HeavyStartIsHeadingOverWithFitPerDay() {
        let result = summarize(totals: [2_600, 3_100, 2_900, 900], today: 3)

        XCTAssertEqual(result.dayStatuses, [.over, .over, .over, nil, nil, nil, nil])
        XCTAssertEqual(result.onTargetDays, 0)
        XCTAssertEqual(result.loggedCompletedDays, 3)
        XCTAssertEqual(result.projection, 17_800, accuracy: 0.001)
        XCTAssertEqual(result.weekState, .headingOver)
        XCTAssertEqual(result.fitPerDay, 1_875, accuracy: 0.001)
        XCTAssertEqual(result.fitPerDayRounded, 1_880)
    }

    func testS5SaturdayPartyIsAboveEvenThoughOnlyTodayIsOver() {
        // 13,500 over the first six days, 3,900 today.
        let result = summarize(totals: [2_250, 2_250, 2_250, 2_250, 2_250, 2_250, 3_900], today: 6)

        XCTAssertEqual(result.weekState, .above)
        XCTAssertEqual(result.todayLimit, 2_300)
        XCTAssertEqual(result.onTargetDays, 6)
    }

    func testS6BurnBonusRaisesEachDaysLimitAndTheWeeklyTarget() {
        // Thursday, Lose weight: bonus is 0.8 × active energy 300/250/400/300/250.
        let bonuses = [240.0, 200, 320, 240, 200]
        let totals = [2_400.0, 2_700, 2_500, 2_600, 800]
        let result = summarize(totals: totals, today: 4, bonuses: bonuses)

        XCTAssertEqual(result.dayStatuses, [.onTarget, .over, .onTarget, .over, nil, nil, nil])
        XCTAssertEqual(result.onTargetDays, 2)
        XCTAssertEqual(result.todayLimit, 2_500)
        XCTAssertEqual(result.projection, 17_300, accuracy: 0.001)
        XCTAssertEqual(result.weekState, .fine)

        let withoutBurn = summarize(totals: totals, today: 4)
        XCTAssertEqual(withoutBurn.projection, 17_100, accuracy: 0.001)
        XCTAssertEqual(withoutBurn.weekState, .headingOver)
    }

    func testS7WeeklyTargetBelowSevenTimesDailyOnlyWarnsWhenFollowingTargetsBreaksTheCap() {
        let weekly = 15_000.0

        // Saturday morning after six days at exactly 2,300.
        let saturday = summarize(totals: Array(repeating: 2_300, count: 6) + [0], logged: Set(0..<6), today: 6, weekly: weekly)
        XCTAssertEqual(saturday.onTargetDays, 6)
        XCTAssertEqual(saturday.projection, 16_100, accuracy: 0.001)
        XCTAssertEqual(saturday.weekState, .headingOver)
        XCTAssertEqual(saturday.fitPerDay, 1_200, accuracy: 0.001)

        // The canonical Wednesday plans the later days at the weekly share, 15,000 / 7.
        let wednesday = summarize(totals: [2_150, 2_480, 2_050, 1_240], today: 3, weekly: weekly)
        XCTAssertEqual(wednesday.projection, 15_409, accuracy: 1)
        XCTAssertEqual(wednesday.weekState, .fine)
    }

    // MARK: - Boundaries

    func testADayExactlyAtItsLimitIsOnTarget() {
        let result = summarize(totals: [2_300, 2_301, 0], today: 2)

        XCTAssertEqual(result.dayStatuses, [.onTarget, .over, nil, nil, nil, nil, nil])
    }

    func testSaturdayHasNoDaysAfterToday() {
        let result = summarize(totals: [2_000, 2_000, 2_000, 2_000, 2_000, 2_000, 1_000], today: 6)

        XCTAssertEqual(result.projection, 12_000 + 2_300, accuracy: 0.001)
        XCTAssertEqual(result.fitPerDay, 16_100 - 12_000, accuracy: 0.001)
        XCTAssertEqual(result.weekState, .fine)
    }

    func testTodayOverDoesNotMakeTheWeekWarnOnItsOwn() {
        // 2,510 today is over, but the week still has plenty of room.
        let result = summarize(totals: [2_150, 2_480, 2_050, 2_510], today: 3)

        XCTAssertEqual(result.weekState, .fine)
        XCTAssertEqual(result.dayStatuses[3], nil)
    }

    func testBeingWellUnderTheWeeklyTotalIsNeverAWarning() {
        let result = summarize(totals: [1_200, 0, 0, 900], logged: [0, 3], today: 3)

        XCTAssertEqual(result.weekState, .fine)
    }

    func testEatingTheDailyTargetEveryDayNeverHeadsOverWhenWeeklyIsSevenTimesDaily() {
        for today in 0..<7 {
            let totals = Array(repeating: 2_300.0, count: today + 1)
            let result = summarize(totals: totals, today: today)
            XCTAssertEqual(result.weekState, .fine, "day \(today)")
        }
    }

    func testWeeklyTargetAboveSevenTimesDailyNeverHeadsOverAtTheDailyTarget() {
        for today in 0..<7 {
            let totals = Array(repeating: 2_300.0, count: today + 1)
            let result = summarize(totals: totals, today: today, weekly: 20_000)
            XCTAssertEqual(result.weekState, .fine, "day \(today)")
        }
    }

    func testTheBandAllowsAProjectionJustOverTheTarget() {
        // The band is 5% of 16,100 = 805, so 16,905 is the most the projection may reach.
        let withinBand = summarize(totals: [3_000, 3_000, 1_700, 0], today: 3)
        XCTAssertEqual(withinBand.projection, 16_900, accuracy: 0.001)
        XCTAssertEqual(withinBand.weekState, .fine)

        let beyondBand = summarize(totals: [3_000, 3_000, 1_706, 0], today: 3)
        XCTAssertEqual(beyondBand.projection, 16_906, accuracy: 0.001)
        XCTAssertEqual(beyondBand.weekState, .headingOver)
    }

    func testUnloggedPastDaysAreNotJudged() {
        let result = summarize(totals: [0, 0, 0, 500], logged: [], today: 3)

        XCTAssertEqual(result.dayStatuses, [.notLogged, .notLogged, .notLogged, nil, nil, nil, nil])
        XCTAssertEqual(result.notLoggedDays, [0, 1, 2])
        XCTAssertEqual(result.loggedCompletedDays, 0)
        XCTAssertEqual(result.onTargetDays, 0)
    }

    // MARK: - Guards

    func testZeroOrNegativeTargetsJudgeNothing() {
        for (daily, weekly) in [(0.0, 16_100.0), (2_300, 0), (-1, -1)] {
            let result = summarize(totals: [5_000, 5_000, 5_000, 5_000], today: 3, daily: daily, weekly: weekly)

            XCTAssertFalse(result.hasTargets)
            XCTAssertEqual(result.weekState, .fine)
            XCTAssertEqual(result.onTargetDays, 0)
            XCTAssertEqual(result.dayStatuses, Array(repeating: nil, count: 7))
        }
    }

    func testNegativeBonusesAndShortInputsAreTolerated() {
        let result = summarize(totals: [2_300, 2_300], today: 1, bonuses: [-500])

        XCTAssertEqual(result.todayLimit, 2_300)
        XCTAssertEqual(result.dayStatuses[0], .onTarget)
        XCTAssertEqual(result.weekState, .fine)

        let outOfRange = WeekConsistencyCalculator.summarize(
            dayTotals: [],
            loggedDays: [],
            todayIndex: 9,
            dailyTarget: 2_300,
            weeklyTarget: 16_100,
            dayBonuses: []
        )
        XCTAssertEqual(outOfRange.notLoggedDays, [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(outOfRange.weekState, .fine)
    }

    func testFitPerDayRoundsToTheNearestTenAndNeverGoesNegative() {
        let result = summarize(totals: [2_300, 2_300, 2_300, 1_000], today: 3, weekly: 6_000)

        XCTAssertEqual(result.weekState, .above)
        XCTAssertEqual(result.fitPerDayRounded, 0)
    }
}

final class SteamTallyWeekDataTests: XCTestCase {
    private let names = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    func testAnUnloggedFinishedDayIsDescribedAsNotLogged() {
        let text = SteamTallyWeekView.accessibilityDescription(
            dailyTotals: [2_000, 0, 1_200, nil, nil, nil, nil],
            dailyLimits: Array(repeating: 2_300, count: 7),
            loggedDays: [0, 2],
            todayIndex: 2,
            weekdayNames: names
        )

        XCTAssertEqual(text, "Sunday 2,000 calories, Monday not logged, Tuesday 1,200 calories")
    }

    func testOverTargetIsMeasuredAgainstEachDaysOwnLimit() {
        let text = SteamTallyWeekView.accessibilityDescription(
            dailyTotals: [2_500, 2_500, nil, nil, nil, nil, nil],
            dailyLimits: [2_540, 2_300, 2_300, 2_300, 2_300, 2_300, 2_300],
            loggedDays: [0, 1],
            todayIndex: 1,
            weekdayNames: names
        )

        XCTAssertEqual(text, "Sunday 2,500 calories, Monday 2,500 calories, 200 over target")
    }

    func testTodayWithNothingLoggedStillReadsZeroCalories() {
        let text = SteamTallyWeekView.accessibilityDescription(
            dailyTotals: [0, nil, nil, nil, nil, nil, nil],
            dailyLimits: Array(repeating: 2_300, count: 7),
            loggedDays: [],
            todayIndex: 0,
            weekdayNames: names
        )

        XCTAssertEqual(text, "Sunday 0 calories")
    }
}
