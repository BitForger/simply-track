import Foundation
import Observation
import SwiftData

struct HealthImportCandidate: Identifiable {
    var id: String { name.lowercased() }
    let name: String
    let amountDescription: String
    let calories: Double

    nonisolated init(_ record: HealthImportCandidateRecord) {
        self.name = record.name
        self.amountDescription = record.amountDescription
        self.calories = record.calories
    }
}

/// State for "Import Foods from Health". The Kitchen tab owns it, so the 10-minute cache of scanned
/// foods survives leaving and re-opening the Your Foods page.
@MainActor
@Observable
final class HealthFoodImportModel {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    var showingSheet = false
    private(set) var isLoading = false
    private(set) var statusMessage: String?
    private(set) var candidates: [HealthImportCandidate] = []

    private var cachedCandidates: [HealthImportCandidate] = []
    private var cachedFetchedAt: Date?

    private let healthKitService = HealthKitService()
    private let lookbackDays = 90
    private let pageDays = 30
    private let cacheTTL: TimeInterval = 10 * 60

    /// Scans Health (or reuses a recent scan) and opens the import sheet when there is something to import.
    func loadCandidates(
        blockReason: ImportBlockReason?,
        existingCatalog: [FoodCatalogItem],
        entries: [FoodEntry],
        dishNames: [String] = []
    ) async {
        guard blockReason == nil else { return }

        // A dish made since the last scan must drop out of the cached results too.
        cachedCandidates = HealthImportCandidateService.excluding(dishNames, from: cachedCandidates, name: \.name)

        if HealthImportCandidateService.shouldUseCachedResult(fetchedAt: cachedFetchedAt, ttl: cacheTTL),
           !cachedCandidates.isEmpty,
           let cachedFetchedAt {
            candidates = cachedCandidates
            statusMessage = "Showing cached results (\(cachedCandidates.count) foods, updated \(Self.relativeTimestamp(for: cachedFetchedAt)))."
            showingSheet = true
            return
        }

        isLoading = true
        statusMessage = "Scanning Health foods from the last \(lookbackDays) days..."
        defer { isLoading = false }

        let now = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -lookbackDays, to: now) ?? now
        let windows = HealthImportCandidateService.makeFetchWindows(from: startDate, to: now, stepDays: pageDays)
        var fetchedPayloads: [CalorieEntryPayload] = []
        var encounteredHealthFetchError = false

        for (index, window) in windows.enumerated() {
            statusMessage = "Scanning Health foods... \(index + 1)/\(windows.count)"
            do {
                fetchedPayloads.append(contentsOf: try await healthKitService.fetchEntries(from: window.start, to: window.end))
            } catch {
                encounteredHealthFetchError = true
            }
        }

        let importedCandidates = HealthImportCandidateService
            .importedCandidates(from: fetchedPayloads, existingCatalog: existingCatalog, dishNames: dishNames)
            .map(HealthImportCandidate.init)
        let localFallbackCandidates = HealthImportCandidateService
            .localFallbackCandidates(from: entries, existingCatalog: existingCatalog, dishNames: dishNames)
            .map(HealthImportCandidate.init)
        let fallbackCandidates = importedCandidates.isEmpty ? localFallbackCandidates : importedCandidates

        candidates = fallbackCandidates
        cachedCandidates = fallbackCandidates
        cachedFetchedAt = now

        if fallbackCandidates.isEmpty {
            statusMessage = encounteredHealthFetchError
                ? "Couldn't read Health foods right now. Try again in a moment."
                : "No importable foods found in the last \(lookbackDays) days."
            showingSheet = false
        } else {
            if importedCandidates.isEmpty {
                statusMessage = encounteredHealthFetchError
                    ? "Health read was partially unavailable. Showing \(fallbackCandidates.count) candidates from previous sync entries."
                    : "Found \(fallbackCandidates.count) importable foods from previous sync entries."
            } else {
                statusMessage = "Found \(fallbackCandidates.count) importable foods from Health."
            }
            showingSheet = true
        }
    }

    /// Adds the chosen foods to Your Foods, skipping names that already exist. Returns how many were added.
    @discardableResult
    func importItems(_ selected: [HealthImportCandidate], existingCatalog: [FoodCatalogItem], into context: ModelContext) -> Int {
        var existingNames = Set(existingCatalog.map { Self.normalizedName($0.name) })
        var insertedCount = 0

        for candidate in selected {
            let normalized = Self.normalizedName(candidate.name)
            guard !normalized.isEmpty, !existingNames.contains(normalized) else { continue }

            context.insert(
                FoodCatalogItem(
                    name: candidate.name,
                    defaultAmountDescription: candidate.amountDescription,
                    caloriesPerDefaultAmount: candidate.calories,
                    isUserAdded: true
                )
            )
            existingNames.insert(normalized)
            insertedCount += 1
        }

        let skippedCount = max(0, selected.count - insertedCount)
        let plural = insertedCount == 1 ? "" : "s"
        if insertedCount > 0, skippedCount == 0 {
            statusMessage = "Imported \(insertedCount) food\(plural) into Your Foods."
        } else if insertedCount > 0 {
            statusMessage = "Imported \(insertedCount) food\(plural). Skipped \(skippedCount) duplicate\(skippedCount == 1 ? "" : "s")."
        } else {
            statusMessage = "No new foods were imported."
        }
        return insertedCount
    }

    private static func normalizedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func relativeTimestamp(for date: Date) -> String {
        relativeDateTimeFormatter.localizedString(for: date, relativeTo: Date())
    }

    private static let relativeDateTimeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()
}
