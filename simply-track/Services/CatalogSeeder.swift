import Foundation
import SwiftData

/// The built-in Suggested foods.
enum CatalogSeeder {
    static func seedIfNeeded(in context: ModelContext) {
        let suggested = FetchDescriptor<FoodCatalogItem>(predicate: #Predicate { !$0.isUserAdded })
        guard (try? context.fetchCount(suggested)) == 0 else { return }

        FoodCatalogSeed.defaults.forEach {
            context.insert(
                FoodCatalogItem(
                    name: $0.name,
                    defaultAmountDescription: $0.amount,
                    caloriesPerDefaultAmount: $0.calories,
                    isUserAdded: false
                )
            )
        }
    }

    /// Each device seeds its own copy, so iCloud can leave two of every Suggested food. Removes copies
    /// that match in name, amount and calories, keeping the lowest ID so every device keeps the same one.
    /// Your Foods are never touched.
    static func removeDuplicateSuggestions(in context: ModelContext) {
        let suggested = FetchDescriptor<FoodCatalogItem>(predicate: #Predicate { !$0.isUserAdded })
        guard let items = try? context.fetch(suggested) else { return }

        let groups = Dictionary(grouping: items) {
            "\($0.name.lowercased())|\($0.defaultAmountDescription.lowercased())|\($0.caloriesPerDefaultAmount)"
        }
        for copies in groups.values where copies.count > 1 {
            copies.sorted { $0.id.uuidString < $1.id.uuidString }
                .dropFirst()
                .forEach(context.delete)
        }
    }
}
