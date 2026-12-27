import Foundation

/// A food that can fill the Add Entry form: a recent entry or a catalog item.
struct FoodSuggestion: Identifiable, Hashable {
    enum Origin: Hashable {
        case recent, yours, suggested
        /// A dish, which asks for a portion instead of filling the form.
        case dish(UUID)
    }

    let name: String
    let amountDescription: String
    let calories: Double
    let origin: Origin

    var id: String {
        // Two dishes can share a name.
        if case .dish(let dishID) = origin { return dishID.uuidString }
        return "\(name.lowercased())|\(amountDescription.lowercased())"
    }

    /// Calories as the form's text field expects them: no grouping separator.
    var caloriesText: String {
        calories == calories.rounded() ? String(Int(calories)) : String(calories)
    }

    /// What logging this food in one tap adds.
    func payload(consumedAt: Date, saveToCatalog: Bool) -> AddFoodEntryPayload {
        AddFoodEntryPayload(
            foodName: name,
            amountDescription: amountDescription,
            calories: calories,
            consumedAt: consumedAt,
            saveToCatalog: saveToCatalog
        )
    }
}

/// Ranking and matching rules for the Add Entry sheet.
enum FoodSuggestionService {
    /// The name and amount HealthKit samples get when they carry no Pasa metadata.
    static func isHealthPlaceholder(name: String, amount: String) -> Bool {
        name == "Health Entry" && amount == "Imported"
    }

    /// The most often logged foods of the last `days` days, newest first among equals.
    static func recents(
        from entries: [FoodEntry],
        now: Date,
        calendar: Calendar = .current,
        days: Int = 30,
        limit: Int = 6
    ) -> [FoodSuggestion] {
        guard let start = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: now)) else {
            return []
        }

        var groups: [String: (count: Int, newest: FoodEntry)] = [:]
        for entry in entries where entry.consumedAt >= start && entry.consumedAt <= now {
            let name = trimmed(entry.foodName)
            guard !name.isEmpty, !isHealthPlaceholder(name: name, amount: entry.amountDescription) else { continue }

            let key = "\(name.lowercased())|\(trimmed(entry.amountDescription).lowercased())"
            if let group = groups[key] {
                let newest = entry.consumedAt > group.newest.consumedAt ? entry : group.newest
                groups[key] = (group.count + 1, newest)
            } else {
                groups[key] = (1, entry)
            }
        }

        return groups
            .sorted { lhs, rhs in
                if lhs.value.count != rhs.value.count { return lhs.value.count > rhs.value.count }
                if lhs.value.newest.consumedAt != rhs.value.newest.consumedAt {
                    return lhs.value.newest.consumedAt > rhs.value.newest.consumedAt
                }
                return lhs.key < rhs.key
            }
            .prefix(limit)
            .map { _, group in
                FoodSuggestion(
                    name: trimmed(group.newest.foodName),
                    amountDescription: trimmed(group.newest.amountDescription),
                    calories: group.newest.calories,
                    origin: .recent
                )
            }
    }

    /// Foods whose name contains the typed text. Dishes win over recents, then Your Foods, then Suggested.
    /// `amount` and `calories` are the form's current values, so a picked food stops being offered.
    static func inlineMatches(
        query: String,
        recents: [FoodSuggestion],
        catalog: [FoodCatalogItem],
        dishes: [Dish] = [],
        amount: String = "",
        calories: Double? = nil,
        limit: Int = 3
    ) -> [FoodSuggestion] {
        let query = trimmed(query)
        guard query.count >= 2 else { return [] }

        let sections = catalogSections(catalog, query: "")
        let dishFoods = dishes.compactMap(suggestion(for:))
        let dishNames = Set(dishFoods.map { $0.name.lowercased() })
        // A dish someone just logged is also a recent, but only the dish can ask for the portion.
        let others = recents
            + sections.yours.map { suggestion(for: $0, origin: .yours) }
            + sections.suggested.map { suggestion(for: $0, origin: .suggested) }

        var seenNames = dishNames
        let matches = (dishFoods + others.filter { seenNames.insert($0.name.lowercased()).inserted })
            .filter { $0.name.localizedStandardContains(query) }
            .filter { food in
                !(food.name.caseInsensitiveCompare(query) == .orderedSame
                  && food.amountDescription == trimmed(amount)
                  && food.calories == calories)
            }

        let prefixed = matches.filter { hasPrefix($0.name, query) }
        let rest = matches.filter { !hasPrefix($0.name, query) }
        return Array((prefixed + rest).prefix(limit))
    }

    /// The All Foods list, filtered by name. Prefix matches come first, then alphabetical order.
    static func catalogSections(
        _ catalog: [FoodCatalogItem],
        query: String
    ) -> (yours: [FoodCatalogItem], suggested: [FoodCatalogItem]) {
        let query = trimmed(query)
        let matches = catalog
            .filter { query.isEmpty || $0.name.localizedStandardContains(query) }
            .sorted { lhs, rhs in
                let lhsPrefixed = hasPrefix(lhs.name, query)
                if lhsPrefixed != hasPrefix(rhs.name, query) { return lhsPrefixed }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }

        return (matches.filter(\.isUserAdded), matches.filter { !$0.isUserAdded })
    }

    /// Dishes that can be logged, filtered and ordered like `catalogSections`.
    static func dishMatches(_ dishes: [Dish], query: String) -> [Dish] {
        let query = trimmed(query)
        return dishes
            .filter { $0.caloriesPerServing != nil && (query.isEmpty || $0.name.localizedStandardContains(query)) }
            .sorted { lhs, rhs in
                let lhsPrefixed = hasPrefix(lhs.name, query)
                if lhsPrefixed != hasPrefix(rhs.name, query) { return lhsPrefixed }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    /// A name that isn't in the catalog yet and isn't a dish, so saving it would add something.
    static func isNewFood(_ name: String, catalog: [FoodCatalogItem], dishes: [Dish] = []) -> Bool {
        let name = trimmed(name)
        guard !name.isEmpty else { return false }
        return !(catalog.map(\.name) + dishes.map(\.name)).contains {
            trimmed($0).caseInsensitiveCompare(name) == .orderedSame
        }
    }

    static func suggestion(for item: FoodCatalogItem, origin: FoodSuggestion.Origin) -> FoodSuggestion {
        FoodSuggestion(
            name: trimmed(item.name),
            amountDescription: trimmed(item.defaultAmountDescription),
            calories: item.caloriesPerDefaultAmount,
            origin: origin
        )
    }

    /// One serving of a dish. Nil when its ingredients can't be read.
    static func suggestion(for dish: Dish) -> FoodSuggestion? {
        guard let calories = dish.caloriesPerServing else { return nil }
        return FoodSuggestion(
            name: trimmed(dish.name),
            amountDescription: DishCalculator.servingsText(1),
            calories: calories.rounded(),
            origin: .dish(dish.id)
        )
    }

    private static func hasPrefix(_ name: String, _ query: String) -> Bool {
        name.range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive], locale: .current) != nil
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
