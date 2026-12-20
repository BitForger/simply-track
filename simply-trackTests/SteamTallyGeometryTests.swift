import XCTest
@testable import simply_track

final class SteamTallyGeometryTests: XCTestCase {
    private typealias Geometry = SteamTallyWeekView.Geometry

    func testDefaultGeometryMatchesTheOriginalBowl() {
        let geometry = Geometry(size: CGSize(width: 343, height: 132))

        XCTAssertEqual(geometry.bowlWidth, 178.36, accuracy: 0.01)
        XCTAssertEqual(geometry.strokeSpan, 135.55, accuracy: 0.01)
        // 132 - rim 9 - 0.55 * radius
        XCTAssertEqual(geometry.rimY, 132 - 9 - 0.55 * 89.18, accuracy: 0.01)
    }

    func testAccessibilityGeometryIsWideAndShallow() {
        let geometry = Geometry(size: CGSize(width: 311, height: 132), isAccessibilitySize: true)

        XCTAssertEqual(geometry.bowlWidth, 311 * 0.9, accuracy: 0.01)
        XCTAssertEqual(geometry.bowlRadius, 139.95, accuracy: 0.01)
        XCTAssertEqual(geometry.rimY, 132 - 139.95 * 0.30, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(geometry.maxHeight, 70)
    }

    func testAccessibilityStrokesAreFarEnoughApartForLetters() {
        let geometry = Geometry(size: CGSize(width: 311, height: 132), isAccessibilitySize: true)
        let step = geometry.strokeX(for: 1) - geometry.strokeX(for: 0)

        XCTAssertGreaterThanOrEqual(step, 34)
    }

    func testEveryStrokeIsInsideTheBowlAtBothSizes() {
        for accessibility in [false, true] {
            for width in [311.0, 343.0, 430.0, 700.0] {
                let geometry = Geometry(size: CGSize(width: width, height: 132), isAccessibilitySize: accessibility)
                for index in 0..<7 {
                    let x = geometry.strokeX(for: index)
                    XCTAssertGreaterThanOrEqual(x, geometry.bowlLeft)
                    XCTAssertLessThanOrEqual(x, geometry.bowlLeft + geometry.bowlWidth)
                }
            }
        }
    }

    func testStrokeHeightIsUnchanged() {
        XCTAssertEqual(SteamTallyWeekView.strokeHeight(total: 0, target: 2_000, maxHeight: 100), 0)
        XCTAssertEqual(SteamTallyWeekView.strokeHeight(total: 2_000, target: 2_000, maxHeight: 100), 78, accuracy: 0.001)
        XCTAssertEqual(SteamTallyWeekView.strokeHeight(total: 1_000, target: 2_000, maxHeight: 100), 39, accuracy: 0.001)
        XCTAssertEqual(SteamTallyWeekView.strokeHeight(total: 9_000, target: 2_000, maxHeight: 100), 100)
        XCTAssertEqual(SteamTallyWeekView.strokeHeight(total: 500, target: 0, maxHeight: 100), 0)
    }
}
