import Foundation

struct HealthImportCandidateRecord: Hashable {
    let name: String
    let amountDescription: String
    let calories: Double
}

/// Why importing foods from Health is unavailable.
enum ImportBlockReason {
    case syncOff, noAccess

    static func make(useHealthSync: Bool, hasAccess: Bool) -> ImportBlockReason? {
        if !useHealthSync { return .syncOff }
        if !hasAccess { return .noAccess }
        return nil
    }
}

enum HealthImportCandidateService {
    static func shouldUseCachedResult(fetchedAt: Date?, ttl: TimeInterval, now: Date = .now) -> Bool {
        guard let fetchedAt else { return false }
        return now.timeIntervalSince(fetchedAt) <= ttl
    }

    static func makeFetchWindows(
        from startDate: Date,
        to endDate: Date,
        stepDays: Int,
        calendar: Calendar = .current
    ) -> [(start: Date, end: Date)] {
        guard startDate < endDate, stepDays > 0 else {
            return [(start: startDate, end: endDate)]
        }

        var windows: [(start: Date, end: Date)] = []
        var cursor = startDate

        while cursor < endDate {
            let next = min(calendar.date(byAdding: .day, value: stepDays, to: cursor) ?? endDate, endDate)
            windows.append((start: cursor, end: next))
            cursor = next
        }

        return windows
    }

    static func localFallbackCandidates(
        from entries: [FoodEntry],
        existingCatalog: [FoodCatalogItem],
        dishNames: [String] = []
    ) -> [HealthImportCandidateRecord] {
        let healthKitEntries = entries.filter {
            $0.isFromAppleHealth
                && !FoodSuggestionService.isHealthPlaceholder(name: $0.foodName, amount: $0.amountDescription)
        }
        var latestByName: [String: FoodEntry] = [:]

        for entry in healthKitEntries {
            let key = normalizedKey(entry.foodName)
            guard !key.isEmpty else { continue }
            if let existing = latestByName[key], existing.consumedAt >= entry.consumedAt {
                continue
            }
            latestByName[key] = entry
        }

        return excluding(dishNames, from: Array(latestByName.values), name: \.foodName)
            .filter { entry in !containsCatalogItem(named: entry.foodName, in: existingCatalog) }
            .map {
                HealthImportCandidateRecord(
                    name: $0.foodName,
                    amountDescription: $0.amountDescription,
                    calories: $0.calories
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func importedCandidates(
        from payloads: [CalorieEntryPayload],
        existingCatalog: [FoodCatalogItem],
        dishNames: [String] = []
    ) -> [HealthImportCandidateRecord] {
        var latestByName: [String: CalorieEntryPayload] = [:]

        for payload in payloads {
            let key = normalizedKey(payload.foodName)
            guard !key.isEmpty,
                  !FoodSuggestionService.isHealthPlaceholder(name: payload.foodName, amount: payload.amountDescription)
            else { continue }
            if let existing = latestByName[key], existing.consumedAt >= payload.consumedAt {
                continue
            }
            latestByName[key] = payload
        }

        return excluding(dishNames, from: Array(latestByName.values), name: \.foodName)
            .filter { payload in !containsCatalogItem(named: payload.foodName, in: existingCatalog) }
            .map {
                HealthImportCandidateRecord(
                    name: $0.foodName,
                    amountDescription: $0.amountDescription,
                    calories: $0.calories
                )
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Leaves out foods named like a dish: Pasa's own logged dishes come back from Health.
    static func excluding<Item>(_ dishNames: [String], from items: [Item], name: (Item) -> String) -> [Item] {
        let dishKeys = Set(dishNames.map { normalizedKey($0) })
        return items.filter { !dishKeys.contains(normalizedKey(name($0))) }
    }

    private static func containsCatalogItem(named name: String, in catalog: [FoodCatalogItem]) -> Bool {
        let key = normalizedKey(name)
        return catalog.contains { normalizedKey($0.name) == key }
    }

    private static func normalizedKey(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
