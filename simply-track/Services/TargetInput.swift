import Foundation

enum TargetInput {
    static let dailyRange: ClosedRange<Double> = 800...6_000
    static let weeklyRange: ClosedRange<Double> = 5_600...42_000

    static func sanitize(_ input: String) -> String {
        input.filter(\.isNumber)
    }

    static func clamp(daily input: String) -> Double? {
        clamp(input, to: dailyRange)
    }

    static func clamp(weekly input: String) -> Double? {
        clamp(input, to: weeklyRange)
    }

    private static func clamp(_ input: String, to range: ClosedRange<Double>) -> Double? {
        let digits = sanitize(input)
        // `Double` also copes with absurdly long input that would overflow an `Int`.
        guard let value = Double(digits) else { return nil }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
