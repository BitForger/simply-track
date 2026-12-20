//
//  ContentView.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @Query private var profiles: [UserProfile]
    @Query(sort: \FoodEntry.consumedAt, order: .reverse) private var entries: [FoodEntry]
    @Query(sort: \FoodCatalogItem.name) private var foodCatalog: [FoodCatalogItem]

    @State private var showingAddEntrySheet = false
    @State private var showingQuickStartSheet = false
    @State private var dailyActiveCaloriesBurned: Double = 0
    @State private var weeklyActiveCaloriesBurned: Double = 0
    @State private var activeCaloriesFallbackMessage: String = ""
    @State private var healthWrites = FoodEntryHealthQueue()
    @StateObject private var syncCoordinator = HealthKitSyncCoordinator()
    private let reminderManager = ReminderManager()

    private var profile: UserProfile {
        if let existing = profiles.first {
            return existing
        }

        return UserProfile()
    }

    var body: some View {
        ZStack(alignment: .top) {
            TabView {
            NavigationViewWrapper {
                HomeDashboardView(
                    entries: entries,
                    includeActiveCaloriesInMax: profile.includeActiveCaloriesInMax,
                    dailyActiveCaloriesBurned: dailyActiveCaloriesBurned,
                    weeklyActiveCaloriesBurned: weeklyActiveCaloriesBurned,
                    activeCaloriesFallbackMessage: activeCaloriesFallbackMessage,
                    syncMessage: syncCoordinator.syncMessage,
                    hasCompletedQuickStart: profile.hasCompletedQuickStart,
                    onOpenQuickStart: { showingQuickStartSheet = true }
                )
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }

            NavigationViewWrapper {
                LogEntriesView(
                    entries: entries,
                    useHealthSync: profile.useHealthSync,
                    onAddEntry: { showingAddEntrySheet = true },
                    onDeleteEntries: deleteEntries,
                    onEditEntry: updateEntry,
                    onLogAgain: logAgain
                )
            }
            .tabItem {
                Label("Log", systemImage: "list.bullet")
            }

            NavigationViewWrapper {
                SettingsView(
                    onOpenQuickStart: { showingQuickStartSheet = true },
                    onRequestHealthKit: {
                        _ = await authorizeAndSyncHealthKit()
                    },
                    hasHealthKitAccess: syncCoordinator.hasHealthKitAccess
                )
            }
            .tabItem {
                Label("Settings", systemImage: "gear")
            }
            }
            
            if let error = persistenceStatus.error {
                PersistenceStatusBannerView(error: error, status: persistenceStatus)
            }
        }
        .tint(.accentColor)
        .sheet(isPresented: $showingAddEntrySheet) {
            AddFoodEntrySheet(
                foodCatalog: foodCatalog,
                recentFoods: FoodSuggestionService.recents(from: entries, now: .now),
                initialSaveToCatalog: profile.autoSaveToCatalog,
                onSave: { addEntry($0) },
                onQuickLog: { addEntry($0) },
                onUndoQuickLog: { deleteEntries(ids: [$0]) }
            )
            .tint(.accentColor)
        }
        .sheet(isPresented: $showingQuickStartSheet) {
            quickStartSheet
                .tint(.accentColor)
        }
        .task {
            migrateLegacyPreferencesIntoProfileIfNeeded()
            FoodEntrySourceRepair.repair(storedEntries())
            bootstrapIfNeeded()
            await refreshHealthDataForCurrentPreferences()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }

            syncCoordinator.refreshAuthorizationStatus()
            Task {
                await refreshHealthDataForCurrentPreferences()
            }
        }
        .onChange(of: profile.enableReminders) { _, enabled in
            Task {
                await updateReminderSchedule(enabled: enabled)
            }
        }
        .onChange(of: profile.useHealthSync) { _, enabled in
            Task {
                if enabled {
                    await refreshHealthDataForCurrentPreferences()
                } else {
                    clearActiveCaloriesState()
                }
            }
        }
        .onChange(of: profile.includeActiveCaloriesInMax) { _, enabled in
            guard enabled else {
                clearActiveCaloriesState()
                return
            }

            Task {
                guard profile.useHealthSync else { return }
                await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: true)
            }
        }
    }

    private func migrateLegacyPreferencesIntoProfileIfNeeded() {
        LegacyProfilePreferencesMigrationService.migrateIfNeeded(profile: profile)
    }

    private var quickStartSheet: some View {
        QuickStartOnboardingView(
            useHealthSync: Binding(
                get: { profile.useHealthSync },
                set: { profile.useHealthSync = $0 }
            ),
            enableReminders: Binding(
                get: { profile.enableReminders },
                set: { profile.enableReminders = $0 }
            ),
            onRequestHealthKit: {
                await authorizeAndSyncHealthKit()
            },
            onComplete: {
                profile.hasCompletedQuickStart = true
                showingQuickStartSheet = false
            }
        )
    }

    private func authorizeAndSyncHealthKit() async -> Bool {
        guard profile.useHealthSync else {
            syncCoordinator.syncMessage = "Enable Health sync in Settings before requesting HealthKit access."
            return false
        }

        let granted = await syncCoordinator.requestAuthorization(includeActiveCalories: profile.includeActiveCaloriesInMax)
        syncCoordinator.refreshAuthorizationStatus()
        guard syncCoordinator.hasHealthKitAccess else {
            profile.useHealthSync = false
            syncCoordinator.syncMessage = "HealthKit access wasn't granted. Health sync has been turned off."
            return false
        }

        if profile.includeActiveCaloriesInMax, !granted {
            syncCoordinator.syncMessage = "HealthKit sync is on, but active-calorie access wasn't granted yet. Burned calories will stay off until you allow them in Health settings."
        }

        await refreshFromHealthKit()
        await syncAllEntriesWithHealthKit()
        return true
    }

    @discardableResult
    @MainActor private func addEntry(_ payload: AddFoodEntryPayload) -> UUID {
        let entry = FoodEntry(
            foodName: payload.foodName,
            amountDescription: payload.amountDescription,
            calories: payload.calories,
            consumedAt: payload.consumedAt,
            updatedAt: .now,
            source: FoodEntrySource.manual
        )

        withAnimation {
            modelContext.insert(entry)
        }

        if payload.saveToCatalog {
            upsertPersonalCatalogItem(
                name: payload.foodName,
                amount: payload.amountDescription,
                calories: payload.calories
            )
        }

        let localSnapshots = FoodEntryMergeService.deduplicatedLatestByID(
            storedEntries().map(CalorieEntryPayload.init) + [CalorieEntryPayload(entry)]
        )

        healthWrites.enqueue {
            await syncEntriesWithHealthKit(localSnapshots)
        }

        return entry.id
    }

    @MainActor private func logAgain(_ entry: FoodEntry) {
        addEntry(
            AddFoodEntryPayload(
                foodName: entry.foodName,
                amountDescription: entry.amountDescription,
                calories: entry.calories,
                consumedAt: .now,
                saveToCatalog: false
            )
        )
    }

    private func upsertPersonalCatalogItem(name: String, amount: String, calories: Double) {
        let catalog = (try? modelContext.fetch(FetchDescriptor<FoodCatalogItem>())) ?? []
        let alreadyExists = catalog.contains { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        guard !alreadyExists else { return }

        modelContext.insert(
            FoodCatalogItem(
                name: name,
                defaultAmountDescription: amount,
                caloriesPerDefaultAmount: calories,
                isUserAdded: true
            )
        )
    }

    private func deleteEntries(offsets: IndexSet) {
        deleteEntries(ids: Set(offsets.map { entries[$0].id }))
    }

    @MainActor private func deleteEntries(ids: Set<UUID>) {
        let removed = withAnimation {
            FoodEntryDeletionService.delete(ids: ids, from: modelContext)
        }
        guard !removed.isEmpty else { return }

        healthWrites.recordDeletion(of: removed)
        healthWrites.enqueue {
            await syncCoordinator.deleteEntriesFromHealthKit(removed)
            await syncAllEntriesWithHealthKit()
        }
    }

    @MainActor private func updateEntry(_ entry: FoodEntry, with values: EditableFoodEntryValues) {
        entry.foodName = values.foodName
        entry.amountDescription = values.amountDescription
        entry.calories = values.calories
        entry.consumedAt = values.consumedAt
        entry.updatedAt = .now

        let snapshots = FoodEntryMergeService.deduplicatedLatestByID(storedEntries().map(CalorieEntryPayload.init))
        healthWrites.enqueue {
            await syncEntriesWithHealthKit(snapshots)
        }
    }

    private func bootstrapIfNeeded() {
        if foodCatalog.isEmpty {
            FoodCatalogSeed.defaults.forEach {
                modelContext.insert(
                    FoodCatalogItem(
                        name: $0.name,
                        defaultAmountDescription: $0.amount,
                        caloriesPerDefaultAmount: $0.calories,
                        isUserAdded: false
                    )
                )
            }
        }

        Task {
            await updateReminderSchedule(enabled: profile.enableReminders)
        }
    }

    private func refreshFromHealthKit() async {
        guard profile.useHealthSync else {
            clearActiveCaloriesState()
            return
        }

        // Pull a short lookback window (not just "today") so entries logged directly in
        // the Health app on previous days (e.g. yesterday) are reflected locally even if
        // this app wasn't opened on those days. LogEntriesView shows Today + Yesterday,
        // so we need at least 2 days of history available locally on every launch.
        let lookbackDays = 2
        let todayStart = Calendar.current.startOfDay(for: .now)
        let startDate = Calendar.current.date(byAdding: .day, value: -lookbackDays, to: todayStart) ?? todayStart
        let payloads = await syncCoordinator.pullLatestEntries(from: startDate, to: .now)

        FoodEntryMergeService.upsert(healthWrites.withoutDeleted(payloads), into: storedEntries()) { newEntry in
            modelContext.insert(newEntry)
        }

        // Keep active-calorie values warm on launch/resume so Home reflects current Health data.
        await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: false)
    }

    private func refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: Bool = true) async {
        guard profile.useHealthSync else {
            clearActiveCaloriesState()
            return
        }

        let granted: Bool
        if requestAuthorizationIfNeeded {
            granted = await syncCoordinator.requestAuthorization(includeActiveCalories: true)
            syncCoordinator.refreshAuthorizationStatus()
        } else {
            syncCoordinator.refreshAuthorizationStatus()
            granted = syncCoordinator.hasHealthKitAccess
        }

        guard syncCoordinator.hasHealthKitAccess else {
            clearActiveCaloriesState()
            syncCoordinator.recordSyncStatus(
                requestAuthorizationIfNeeded
                ? "HealthKit access is needed to read active calories."
                : "Waiting for HealthKit access to sync active calories."
            )
            return
        }

        if requestAuthorizationIfNeeded && !granted {
            syncCoordinator.recordSyncStatus(
                "HealthKit can read your daily calorie burn only after you allow Active Energy access."
            )
        }

        let now = Date.now
        let dailyStart = Calendar.current.startOfDay(for: now)
        let weekRange = CalorieSummaryCalculator.weekRange(for: now)

        async let dailyBurn = syncCoordinator.pullActiveCaloriesBurned(from: dailyStart, to: now)
        async let weeklyBurn = syncCoordinator.pullActiveCaloriesBurned(from: weekRange.start, to: now)

        let dailyResult = await dailyBurn
        let weeklyResult = await weeklyBurn

        dailyActiveCaloriesBurned = dailyResult.calories
        weeklyActiveCaloriesBurned = weeklyResult.calories
        syncCoordinator.updateActiveCaloriesSyncStatus(
            dailyCalories: dailyResult.calories,
            weeklyCalories: weeklyResult.calories
        )

        let fallbackNotes = [dailyResult.fallbackNote, weeklyResult.fallbackNote]
            .compactMap { $0 }
        activeCaloriesFallbackMessage = fallbackNotes.first ?? ""
    }

    /// Reads the store directly. Sync runs after an `await`, where `entries` can be a stale copy
    /// that misses a new entry, and merging into a stale copy inserts that entry a second time.
    private func storedEntries() -> [FoodEntry] {
        (try? modelContext.fetch(FetchDescriptor<FoodEntry>())) ?? []
    }

    private func syncAllEntriesWithHealthKit() async {
        guard profile.useHealthSync else { return }
        await syncEntriesWithHealthKit(storedEntries().map(CalorieEntryPayload.init))
    }

    private func syncEntriesWithHealthKit(_ snapshots: [CalorieEntryPayload]) async {
        guard profile.useHealthSync else { return }
        let mergedPayloads = await syncCoordinator.sync(localEntries: healthWrites.withoutDeleted(snapshots))

        FoodEntryMergeService.upsert(healthWrites.withoutDeleted(mergedPayloads), into: storedEntries()) { newEntry in
            modelContext.insert(newEntry)
        }
    }

    private func refreshHealthDataForCurrentPreferences() async {
        syncCoordinator.refreshAuthorizationStatus()
        guard profile.useHealthSync else {
            clearActiveCaloriesState()
            return
        }

        await refreshFromHealthKit()
    }

    private func clearActiveCaloriesState() {
        dailyActiveCaloriesBurned = 0
        weeklyActiveCaloriesBurned = 0
        activeCaloriesFallbackMessage = ""
    }

    private func updateReminderSchedule(enabled: Bool) async {
        let status = await reminderManager.updateReminderSchedule(enabled: enabled)
        switch status {
        case .scheduled, .disabled:
            break
        case .denied:
            profile.enableReminders = false
            syncCoordinator.syncMessage = "Notifications are disabled. Enable them in Settings to use reminders."
        case .error(let error):
            profile.enableReminders = false
            syncCoordinator.syncMessage = "Reminder setup failed: \(error.localizedDescription)"
        }
    }
}



private struct PersistenceStatusBannerView: View {
    let error: PersistenceStatus.PersistenceError
    let status: PersistenceStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: status.isCloudKitQuotaError ? "icloud.slash" : "exclamationmark.circle.fill")
                    .foregroundStyle(status.isCloudKitQuotaError ? Color.pasaBelow : Color.pasaAbove)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 4) {
                    Text(error.errorDescription ?? "Storage Error")
                        .font(.headline)

                    Text(modeDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            if let failureReason = error.failureReason {
                Text(failureReason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let recoverySuggestion = error.recoverySuggestion {
                Text(recoverySuggestion)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .background(Color.pasaCard)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var modeDescription: String {
        switch status.mode {
        case .cloudKitBacked:
            return "CloudKit sync is active for this device."
        case .localOnly:
            return "The app is using local on-disk storage, so changes stay on this device unless CloudKit sync is enabled."
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [FoodEntry.self, FoodCatalogItem.self, UserProfile.self])
}
