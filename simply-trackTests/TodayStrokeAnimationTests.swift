import XCTest
@testable import simply_track

final class TodayStrokeAnimationTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private func date(day: Int, hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func plan(
        lastShown: Double? = 830,
        lastShownDay: Date? = nil,
        current: Double = 1_240,
        today: Date? = nil,
        reduceMotion: Bool = false
    ) -> TodayStrokeAnimation {
        TodayStrokeAnimation.plan(
            lastShown: lastShown,
            lastShownDay: lastShownDay ?? date(day: 23, hour: 9),
            current: current,
            today: today ?? date(day: 23, hour: 12),
            reduceMotion: reduceMotion,
            calendar: calendar
        )
    }

    func testFirstAppearHasNothingToAnimateFrom() {
        XCTAssertEqual(plan(lastShown: nil, lastShownDay: nil), .none)
    }

    func testSameValueDoesNotAnimate() {
        XCTAssertEqual(plan(lastShown: 1_240, current: 1_240), .none)
        XCTAssertEqual(plan(lastShown: 1_240, current: 1_240.5), .none)
    }

    func testANewDayDoesNotAnimate() {
        XCTAssertEqual(plan(lastShownDay: date(day: 22, hour: 20), today: date(day: 23, hour: 7)), .none)
    }

    func testAnIncreaseGrows() {
        XCTAssertEqual(plan(lastShown: 830, current: 1_240), .grow)
    }

    func testReduceMotionCrossfadesInsteadOfGrowing() {
        XCTAssertEqual(plan(lastShown: 830, current: 1_240, reduceMotion: true), .crossfade)
    }

    func testADecreaseAfterADeleteAlsoGrows() {
        XCTAssertEqual(plan(lastShown: 1_240, current: 830), .grow)
    }

    func testReduceMotionStillDoesNothingWhenNothingChanged() {
        XCTAssertEqual(plan(lastShown: 830, current: 830, reduceMotion: true), .none)
    }
}
