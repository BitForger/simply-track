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

    let catalog: [FoodCatalogItem]
    let onPick: (FoodCatalogItem) -> Void
    let onNewFood: (String) -> Void

    var body: some View {
        let sections = FoodSuggestionService.catalogSections(catalog, query: query)
        let hasSavedFoods = catalog.contains(where: \.isUserAdded)

        NavigationStack {
            List {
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
                if sections.yours.isEmpty && sections.suggested.isEmpty {
                    ContentUnavailableView {
                        Label("No Results", systemImage: "magnifyingglass")
                    } description: {
                        Text("No foods match “\(query)”.")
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
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods")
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

    private func rows(_ items: [FoodCatalogItem]) -> some View {
        ForEach(items) { item in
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
