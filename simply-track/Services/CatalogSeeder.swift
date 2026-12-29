import Foundation
import SwiftData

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
