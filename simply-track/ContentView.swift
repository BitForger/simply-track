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
    /// Set while Run Setup Again or Personalize Target is on screen.
    @State private var setup: OnboardingFlowModel?
    /// Counts saved entries (Add, one-tap, Log Again and Edit) so each save plays one success haptic.
    @State private var savedEntryCount = 0
    /// Active calories for each day of this week, Sunday first. Empty when Health isn't supplying them.
    @State private var weeklyActiveCaloriesByDay: [Double] = []
    @State private var activeCaloriesFallbackMessage: String = ""
    @State private var healthWrites = FoodEntryHealthQueue()
    @StateObject private var syncCoordinator = HealthKitSyncCoordinator()
    private let reminderManager = ReminderManager()
    /// False right after a restore, so nothing is made that would compete with what is still arriving.
    var createsMissingData = true

    private var dailyActiveCaloriesBurned: Double {
        let todayIndex = Calendar.gregorianSundayStart.component(.weekday, from: .now) - 1
        return weeklyActiveCaloriesByDay.indices.contains(todayIndex) ? weeklyActiveCaloriesByDay[todayIndex] : 0
    }

    private var weeklyActiveCaloriesBurned: Double {
        weeklyActiveCaloriesByDay.reduce(0, +)
    }

    /// Nil only before the launch task has run, or while a restore is still on its way from iCloud.
    private var profile: UserProfile? {
        ProfileStore.best(in: profiles.isEmpty ? storedProfiles() : profiles)
    }

    private var useHealthSync: Bool { profile?.useHealthSync ?? false }
    private var includeActiveCaloriesInMax: Bool { profile?.includeActiveCaloriesInMax ?? false }

    /// Today's limit as Home shows it. Nil without a profile.
    private var dailyLimit: Double? {
        guard let profile else { return nil }
        return CalorieSummaryCalculator.dailyLimit(
            target: profile.dailyCalorieTarget,
            goal: profile.nutritionGoal,
            activeCalories: dailyActiveCaloriesBurned,
            includesActiveCalories: includeActiveCaloriesInMax
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            TabView {
            NavigationViewWrapper {
                HomeDashboardView(
                    entries: entries,
                    includeActiveCaloriesInMax: includeActiveCaloriesInMax,
                    dailyActiveCaloriesBurned: dailyActiveCaloriesBurned,
                    weeklyActiveCaloriesBurned: weeklyActiveCaloriesBurned,
                    weeklyActiveCaloriesByDay: weeklyActiveCaloriesByDay,
                    activeCaloriesFallbackMessage: activeCaloriesFallbackMessage,
                    syncPhase: syncCoordinator.phase(useHealthSync: useHealthSync),
                    lastSyncedAt: syncCoordinator.lastSuccessfulSyncAt,
                    lastSyncError: syncCoordinator.lastErrorDescription,
                    onPersonalizeTarget: { openSetup(.personalize) },
                    onAddEntry: { showingAddEntrySheet = true },
                    savesNewFoodsByDefault: profile?.autoSaveToCatalog ?? true,
                    onLog: { addEntry($0) },
                    onUndoLog: { deleteEntries(ids: [$0]) },
                    onSyncNow: syncNow,
                    onAllowHealthAccess: { _ = await authorizeAndSyncHealthKit() }
                )
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }

            NavigationViewWrapper {
                LogEntriesView(
                    entries: entries,
                    useHealthSync: useHealthSync,
                    foodCatalog: foodCatalog,
                    savesNewFoodsByDefault: profile?.autoSaveToCatalog ?? true,
                    dailyLimit: dailyLimit,
                    onLog: { addEntry($0) },
                    onUndoLog: { deleteEntries(ids: [$0]) },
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
                    onRunSetup: { openSetup(.rerun) },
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
        // Plays for Save, one-tap logging (while the Add sheet is still up), Log Again and Edit.
        .sensoryFeedback(.success, trigger: savedEntryCount)
        .sheet(isPresented: $showingAddEntrySheet) {
            AddFoodEntrySheet(
                foodCatalog: foodCatalog,
                recentFoods: FoodSuggestionService.recents(from: entries, now: .now),
                initialSaveToCatalog: profile?.autoSaveToCatalog ?? true,
                todayTotal: CalorieSummaryCalculator.dailyTotal(from: entries, on: .now),
                dailyLimit: dailyLimit,
                onSave: { addEntry($0) },
                onQuickLog: { addEntry($0) },
                onUndoQuickLog: { deleteEntries(ids: [$0]) }
            )
            .tint(.accentColor)
        }
        .fullScreenCover(item: $setup) { model in
            setupCover(model)
                .tint(.accentColor)
        }
        .task {
            await runLaunchTasks()
        }
        // iCloud can bring in a second profile, or a second copy of the Suggested foods, at any time.
        .onChange(of: profiles.count) { _, _ in ProfileStore.deduplicate(in: modelContext) }
        .onChange(of: foodCatalog.count) { _, _ in CatalogSeeder.removeDuplicateSuggestions(in: modelContext) }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }

            syncCoordinator.refreshAuthorizationStatus()
            Task {
                // Notifications may have been allowed in iOS Settings while Pasa was in the background.
                if profile?.enableReminders == true {
                    await updateReminderSchedule(enabled: true)
                }
                await refreshHealthDataForCurrentPreferences()
            }
        }
        .onChange(of: profile?.enableReminders) { _, enabled in
            guard let enabled else { return }
            Task {
                await updateReminderSchedule(enabled: enabled)
            }
        }
        .onChange(of: useHealthSync) { _, enabled in
            Task {
                if enabled {
                    await refreshHealthDataForCurrentPreferences()
                } else {
                    clearActiveCaloriesState()
                }
            }
        }
        .onChange(of: profile?.includeActiveCaloriesInMax) { previous, enabled in
            guard enabled == true else {
                clearActiveCaloriesState()
                return
            }

            Task {
                guard useHealthSync else { return }
                // A profile that just loaded isn't the user asking, so it must not raise the Health sheet.
                await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: previous != nil)
            }
        }
    }

    /// In order: the profile, legacy preferences, entry repair, Suggested foods, reminder, Health.
    private func runLaunchTasks() async {
        let profile = createsMissingData
            ? ProfileStore.current(in: modelContext, newProfileUsesHealth: syncCoordinator.hasHealthKitAccess)
            : ProfileStore.deduplicate(in: modelContext)
        if let profile {
            LegacyProfilePreferencesMigrationService.migrateIfNeeded(profile: profile)
        }
        FoodEntrySourceRepair.repair(storedEntries())
        if createsMissingData {
            CatalogSeeder.seedIfNeeded(in: modelContext)
        }
        CatalogSeeder.removeDuplicateSuggestions(in: modelContext)
        // Schedules a reminder that came from iCloud, and clears one that another device turned off.
        if let profile {
            await updateReminderSchedule(enabled: profile.enableReminders)
        }
        await refreshHealthDataForCurrentPreferences()
    }

    private func openSetup(_ mode: OnboardingFlowModel.Mode) {
        setup = OnboardingFlowModel(
            mode: mode,
            profile: profile,
            hasHealthAccess: syncCoordinator.hasHealthKitAccess,
            iCloudSync: UserDefaults.standard.bool(forKey: "useCloudKitPersistence")
        )
    }

    /// Setup on an existing profile: there's nothing to restore, and Cancel writes nothing.
    private func setupCover(_ model: OnboardingFlowModel) -> some View {
        OnboardingFlowView(
            model: model,
            requestHealth: {
                profile?.useHealthSync = true
                return await authorizeAndSyncHealthKit()
            },
            onReminderOn: { profile?.enableReminders = true },
            onRestore: { false },
            onFinish: {
                OnboardingCompletion.finishAgain(model, context: modelContext)
                if model.mode == .rerun {
                    UserDefaults.standard.set(model.iCloudSync, forKey: "useCloudKitPersistence")
                }
                setup = nil
            },
            onSkip: { setup = nil }
        )
    }

    private func authorizeAndSyncHealthKit() async -> Bool {
        guard useHealthSync else { return false }

        // Active energy is asked for in the same sheet, so turning the bonus on later needs no second one.
        _ = await syncCoordinator.requestAuthorization(includeActiveCalories: true)
        syncCoordinator.refreshAuthorizationStatus()
        guard syncCoordinator.hasHealthKitAccess else {
            profile?.useHealthSync = false
            return false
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
        savedEntryCount += 1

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
        savedEntryCount += 1

        let snapshots = FoodEntryMergeService.deduplicatedLatestByID(storedEntries().map(CalorieEntryPayload.init))
        healthWrites.enqueue {
            await syncEntriesWithHealthKit(snapshots)
        }
    }

    private func refreshFromHealthKit() async {
        guard useHealthSync else {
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
        guard useHealthSync else {
            clearActiveCaloriesState()
            return
        }

        if requestAuthorizationIfNeeded {
            _ = await syncCoordinator.requestAuthorization(includeActiveCalories: true)
        }
        syncCoordinator.refreshAuthorizationStatus()

        guard syncCoordinator.hasHealthKitAccess else {
            clearActiveCaloriesState()
            return
        }

        let now = Date.now
        let weekRange = CalorieSummaryCalculator.weekRange(for: now)

        let result = await syncCoordinator.pullActiveCaloriesByDay(from: weekRange.start, to: now)
        weeklyActiveCaloriesByDay = result.calories
        activeCaloriesFallbackMessage = result.fallbackNote ?? ""
    }

    /// Reads the store directly. Sync runs after an `await`, where `entries` can be a stale copy
    /// that misses a new entry, and merging into a stale copy inserts that entry a second time.
    private func storedEntries() -> [FoodEntry] {
        (try? modelContext.fetch(FetchDescriptor<FoodEntry>())) ?? []
    }

    private func storedProfiles() -> [UserProfile] {
        (try? modelContext.fetch(FetchDescriptor<UserProfile>())) ?? []
    }

    private func syncAllEntriesWithHealthKit() async {
        guard useHealthSync else { return }
        await syncEntriesWithHealthKit(storedEntries().map(CalorieEntryPayload.init))
    }

    private func syncEntriesWithHealthKit(_ snapshots: [CalorieEntryPayload]) async {
        guard useHealthSync else { return }
        let mergedPayloads = await syncCoordinator.sync(localEntries: healthWrites.withoutDeleted(snapshots))

        FoodEntryMergeService.upsert(healthWrites.withoutDeleted(mergedPayloads), into: storedEntries()) { newEntry in
            modelContext.insert(newEntry)
        }
    }

    /// Pulls recent Health entries, then pushes and merges every local entry.
    private func syncNow() async {
        await refreshFromHealthKit()
        await syncAllEntriesWithHealthKit()
    }

    private func refreshHealthDataForCurrentPreferences() async {
        syncCoordinator.refreshAuthorizationStatus()
        guard useHealthSync else {
            clearActiveCaloriesState()
            return
        }

        await refreshFromHealthKit()
    }

    private func clearActiveCaloriesState() {
        weeklyActiveCaloriesByDay = []
        activeCaloriesFallbackMessage = ""
    }

    /// Only a button or a toggle may raise the permission prompt, and only the user turns the preference
    /// off. A device that can't notify leaves it on for the ones that can; Settings says why.
    private func updateReminderSchedule(enabled: Bool) async {
        _ = await reminderManager.updateReminderSchedule(enabled: enabled, promptIfNeeded: false)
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
