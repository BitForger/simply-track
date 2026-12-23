import SwiftUI

/// What the last quick log was, so one row can offer to undo it.
struct LoggedEntryNotice: Equatable {
    let entryID: UUID
    let name: String
    var calories: Double = 0
}

enum QuickLogLayout {
    /// The gap between the list sections that make up the quick log row, on Log and Home.
    static let sectionSpacing: CGFloat = 12
    /// Lets 44 pt buttons reach into the row's own padding, so the row keeps its normal height.
    static let rowOverlap: CGFloat = 11
}

/// A row of capsules that log a recent food with one tap. Meant for a `List` section of its own.
/// With `onLogMeal`, the first chip is a filled "Log a Meal" that opens the full entry flow.
struct RecentFoodChips: View {
    let recents: [FoodSuggestion]
    let onLog: (FoodSuggestion) -> Void
    var onLogMeal: (() -> Void)?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let onLogMeal {
                    logMealChip(onLogMeal)
                }
                ForEach(recents) { food in
                    chip(food)
                }
            }
        }
        .scrollClipDisabled()
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets())
    }

    private func logMealChip(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                Text("Log a Meal")
                    .fontWeight(.semibold)
            }
            .pasaProminentLabel()
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.pasaDaily, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func chip(_ food: FoodSuggestion) -> some View {
        let calories = Int(food.calories).formatted()

        return Button {
            onLog(food)
        } label: {
            HStack(spacing: 6) {
                Text(food.name)
                Text(calories)
                    .font(.subheadline)
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.pasaDaily)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.pasaCard, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(food.name), \(food.amountDescription), \(calories) calories")
    }
}

/// The "Logged Turon / Undo" row. Water uses it too, with the volume as the name.
struct LoggedEntryRow: View {
    let notice: LoggedEntryNotice
    let onUndo: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.pasaDaily)
                .accessibilityHidden(true)
            Text("Logged \(notice.name)")
            Spacer()
            Button(action: onUndo) {
                Text("Undo")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .padding(.vertical, -QuickLogLayout.rowOverlap)
            .accessibilityLabel("Undo \(notice.name)")
        }
        .pasaRowBackground()
    }
}
