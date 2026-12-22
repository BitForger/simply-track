import Foundation

/// The inline form at the top of the Log: what's typed so far.
struct FoodEntryDraft: Equatable {
    var name = ""
    var amount = ""
    var caloriesText = ""
    /// Nil means "now", resolved when the entry is logged because the Log screen lives a long time.
    var consumedAt: Date?
    /// Nil means the default from the profile.
    var saveToCatalog: Bool?

    var isBlank: Bool {
        [name, amount, caloriesText].allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var validation: FoodEntryFormValidation {
        FoodEntryFormValidation(name: name, amount: amount, caloriesText: caloriesText)
    }

    /// Fills the food fields. A time the user chose stays.
    mutating func fill(with food: FoodSuggestion) {
        name = food.name
        amount = food.amountDescription
        caloriesText = food.caloriesText
    }

    /// The entry to log, or nil while the fields aren't valid.
    func payload(now: Date, savesByDefault: Bool) -> AddFoodEntryPayload? {
        guard let calories = validation.validCalories else { return nil }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let amount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !amount.isEmpty else { return nil }
        return AddFoodEntryPayload(
            foodName: name,
            amountDescription: amount,
            calories: calories,
            consumedAt: consumedAt ?? now,
            saveToCatalog: saveToCatalog ?? savesByDefault
        )
    }
}
