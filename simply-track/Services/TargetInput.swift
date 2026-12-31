import Foundation

enum TargetInput {
    static let dailyRange: ClosedRange<Double> = 800...6_000
    static let weeklyRange: ClosedRange<Double> = 5_600...42_000

    static func sanitize(_ input: String) -> String {
        input.filter(\.isNumber)
    }

    static func typed(daily input: String) -> Double? {
        typed(input, in: dailyRange)
    }

    static func typed(weekly input: String) -> Double? {
        typed(input, in: weeklyRange)
    }

    static func clamp(daily input: String) -> Double? {
        clamp(input, to: dailyRange)
    }

    static func clamp(weekly input: String) -> Double? {
        clamp(input, to: weeklyRange)
    }

    private static func typed(_ input: String, in range: ClosedRange<Double>) -> Double? {
        guard let value = Double(sanitize(input)), value >= range.lowerBound else { return nil }
        return min(value, range.upperBound)
    }

    private static func clamp(_ input: String, to range: ClosedRange<Double>) -> Double? {
        let digits = sanitize(input)
        guard let value = Double(digits) else { return nil }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}
