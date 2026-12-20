import Foundation

/// Turns what the user typed into the Daily and Weekly target fields into a valid target.
enum TargetInput {
    static let dailyRange: ClosedRange<Double> = 800...6_000
    static let weeklyRange: ClosedRange<Double> = 5_600...42_000

    /// Keeps digits only, so "2,300 cal" and "2.300" both become "2300".
    static func sanitize(_ input: String) -> String {
        input.filter(\.isNumber)
    }

    /// The daily target for `input`, clamped to 800–6,000. Nil when the input holds no digits.
    static func clamp(daily input: String) -> Double? {
        clamp(input, to: dailyRange)
    }

    /// The weekly target for `input`, clamped to 5,600–42,000. Nil when the input holds no digits.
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
