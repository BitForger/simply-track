import Foundation

/// Rules for the food fields of the Add Entry and Edit Entry forms.
struct FoodEntryFormValidation {
    static let minCalories = 1.0
    static let maxCalories = 10000.0

    let name: String
    let amount: String
    let caloriesText: String
    /// Whether a form with all three fields empty still says what's missing.
    var allowsBlankHint = false

    var parsedCalories: Double? {
        Double(trimmed(caloriesText))
    }

    /// The calories to save, or nil if they're missing or out of range.
    var validCalories: Double? {
        guard let calories = parsedCalories,
              calories >= Self.minCalories,
              calories <= Self.maxCalories else { return nil }
        return calories
    }

    var isValid: Bool {
        !trimmed(name).isEmpty && !trimmed(amount).isEmpty && validCalories != nil
    }

    /// What's wrong with the calories that were typed.
    var caloriesMessage: String? {
        guard !trimmed(caloriesText).isEmpty else { return nil }
        guard let calories = parsedCalories else { return "Enter a numeric calorie value." }
        guard calories >= Self.minCalories else { return "Calories must be greater than zero." }
        guard calories <= Self.maxCalories else { return "Calories must be \(Int(Self.maxCalories)) or less." }
        return nil
    }

    /// Why Save is disabled, when the reason is an empty field.
    var missingFieldsMessage: String? {
        let missing = (
            name: trimmed(name).isEmpty,
            amount: trimmed(amount).isEmpty,
            calories: trimmed(caloriesText).isEmpty
        )

        switch missing {
        case (true, true, true):
            return allowsBlankHint ? "Add a name, amount and calories to save." : nil
        case (true, true, false): return "Add a name and amount to save."
        case (true, false, true): return "Add a name and calories to save."
        case (false, true, true): return "Add an amount and calories to save."
        case (true, false, false): return "Add a name to save."
        case (false, true, false): return "Add an amount to save."
        case (false, false, true): return "Add calories to save."
        case (false, false, false): return nil
        }
    }

    private func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
