import SwiftUI

/// Name and amount on the left, calories on the right.
struct FoodRow: View {
    let name: String
    let amount: String
    let calories: Double

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(name)
                Text(amount)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(calories).formatted()) cal")
                .fontDesign(.rounded)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
    }
}

struct AllFoodsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    let catalog: [any SavedFood]
    let onPick: (any SavedFood) -> Void
    let onNewFood: (String) -> Void
    var dishes: [Dish] = []
    var onPickDish: (Dish) -> Void = { _ in }

    var body: some View {
        let sections = FoodSuggestionService.catalogSections(catalog, query: query)
        let matchingDishes = FoodSuggestionService.dishMatches(dishes, query: query)
        let searchesDishes = !dishes.isEmpty
        let hasSavedFoods = catalog.contains(where: \.isUserAdded)

        NavigationStack {
            List {
                if !matchingDishes.isEmpty {
                    Section("Your Dishes") {
                        dishRows(matchingDishes)
                    }
                    .pasaRowBackground()
                }
                if !sections.yours.isEmpty {
                    Section("Your Foods") {
                        rows(sections.yours)
                    }
                    .pasaRowBackground()
                }
                if !sections.suggested.isEmpty {
                    Section {
                        rows(sections.suggested)
                    } header: {
                        Text("Suggested")
                    } footer: {
                        if !hasSavedFoods && query.isEmpty {
                            Text("Foods you save while logging appear under Your Foods.")
                        }
                    }
                    .pasaRowBackground()
                }
            }
            .pasaListBackground()
            .overlay {
                if matchingDishes.isEmpty && sections.yours.isEmpty && sections.suggested.isEmpty {
                    ContentUnavailableView {
                        Label("No Results", systemImage: "magnifyingglass")
                    } description: {
                        Text(searchesDishes ? "No foods or dishes match “\(query)”." : "No foods match “\(query)”.")
                    } actions: {
                        Button("Add “\(query)” as New Food") {
                            onNewFood(query.trimmingCharacters(in: .whitespacesAndNewlines))
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("All Foods")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: searchesDishes ? "Search foods and dishes" : "Search foods"
            )
#else
            .searchable(text: $query, prompt: "Search foods")
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func dishRows(_ items: [Dish]) -> some View {
        ForEach(items) { dish in
            if let food = FoodSuggestionService.suggestion(for: dish) {
                Button {
                    onPickDish(dish)
                    dismiss()
                } label: {
                    FoodRow(name: food.name, amount: food.amountDescription, calories: food.calories)
                }
                .foregroundStyle(.primary)
            }
        }
    }

    private func rows(_ items: [any SavedFood]) -> some View {
        ForEach(items, id: \.id) { item in
            Button {
                onPick(item)
                dismiss()
            } label: {
                FoodRow(name: item.name, amount: item.defaultAmountDescription, calories: item.caloriesPerDefaultAmount)
            }
            .foregroundStyle(.primary)
        }
    }
}
