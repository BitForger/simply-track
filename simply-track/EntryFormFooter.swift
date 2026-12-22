import SwiftUI

/// What's left of today after this meal, above what's still missing. Shared by the Log form and the Add and Edit Entry sheet.
struct EntryFormFooter: View {
    let validation: FoodEntryFormValidation
    let consumedAt: Date
    let todayTotal: Double
    let dailyLimit: Double?

    var body: some View {
        let remaining = CalorieSummaryCalculator.remainingAfterMeal(
            calories: validation.validCalories,
            consumedAt: consumedAt,
            now: .now,
            todayTotal: todayTotal,
            dailyLimit: dailyLimit
        )
        let missing = validation.missingFieldsMessage
        if remaining != nil || missing != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let remaining {
                    remainingText(remaining)
                }
                if let missing {
                    Text(missing)
                }
            }
        }
    }

    private func remainingText(_ remaining: Double) -> some View {
        let isOver = remaining < 0
        let number = Int(abs(remaining)).formatted()
        return Text(isOver ? "\(number) over today after this" : "\(number) left today after this")
            .fontDesign(.rounded)
            .monospacedDigit()
            .foregroundStyle(isOver ? Color.pasaAbove : Color.secondary)
            .contentTransition(.numericText(value: remaining))
    }
}
