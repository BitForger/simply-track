//
//  ContentView.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import SwiftUI
import SwiftData
import Combine

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @Query private var profiles: [UserProfile]
    @Query(sort: \FoodEntry.consumedAt, order: .reverse) private var entries: [FoodEntry]
    @Query(sort: \FoodCatalogItem.name) private var foodCatalog: [FoodCatalogItem]
    @Query(sort: \Dish.name) private var dishes: [Dish]
    @Query(ContentView.recentWater) private var waterEntries: [WaterEntry]

    @State private var showingAddEntrySheet = false
    /// Set while Run Setup Again or Personalize Target is on screen.
    @State private var setup: OnboardingFlowModel?
    /// Counts saved entries (Add, one-tap, Log Again and Edit) so each save plays one success haptic.
    @State private var savedEntryCount = 0
    /// Active calories for each day of this week, Sunday first. Empty when Health isn't supplying them.
    @State private var weeklyActiveCaloriesByDay: [Double] = []
    @State private var activeCaloriesFallbackMessage: String = ""
    /// Moves at midnight and on return to the app, so an app left open doesn't keep showing yesterday's water.
    @State private var currentDay = Date.now
    @State private var healthWrites = FoodEntryHealthQueue(deletedIDsKey: "deletedMealIDs")
    @State private var waterHealth = WaterHealthSync()
    @StateObject private var syncCoordinator = HealthKitSyncCoordinator()
    private let reminderManager = ReminderManager()
    /// False right after a restore, whose Suggested foods may still be arriving.
    var seedsSuggestedFoods = true

    /// Home shows today's water and Log also yesterday's. The lower bound only gets older as the app stays open, so it never
    /// cuts off a later day.
    private static var recentWater: FetchDescriptor<WaterEntry> {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let cutoff = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        return FetchDescriptor(
            predicate: #Predicate { $0.consumedAt >= cutoff },
            sortBy: [SortDescriptor(\.consumedAt, order: .reverse)]
        )
    }

    private var dailyActiveCaloriesBurned: Double {
        let todayIndex = Calendar.gregorianSundayStart.component(.weekday, from: .now) - 1
        return weeklyActiveCaloriesByDay.indices.contains(todayIndex) ? weeklyActiveCaloriesByDay[todayIndex] : 0
    }

    private var weeklyActiveCaloriesBurned: Double {
        weeklyActiveCaloriesByDay.reduce(0, +)
    }

    /// Nil only before the launch task has run.
    private var profile: UserProfile? {
        ProfileStore.best(in: profiles.isEmpty ? storedProfiles() : profiles)
    }

    private var useHealthSync: Bool { profile?.useHealthSync ?? false }
    private var includeActiveCaloriesInMax: Bool { profile?.includeActiveCaloriesInMax ?? false }
    private var waterUsesActiveCalories: Bool {
        (profile?.tracksWater ?? false) && (profile?.adjustsWaterForActivity ?? false)
    }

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
                    onAllowHealthAccess: { _ = await authorizeAndSyncHealthKit() },
                    waterEntries: waterEntries,
                    today: currentDay,
                    onLogWater: { addWater(milliliters: $0, consumedAt: $1) },
                    onUndoWater: { deleteWater(id: $0) }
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
                    dishes: dishes,
                    savesNewFoodsByDefault: profile?.autoSaveToCatalog ?? true,
                    dailyLimit: dailyLimit,
                    onLog: { addEntry($0) },
                    onUndoLog: { deleteEntries(ids: [$0]) },
                    onDeleteEntries: deleteEntries,
                    onEditEntry: updateEntry,
                    onLogAgain: logAgain,
                    waterEntries: profile?.tracksWater == true ? waterEntries : [],
                    onEditWater: updateWater,
                    onDeleteWater: { deleteWater(id: $0) }
                )
            }
            .tabItem {
                Label("Log", systemImage: "list.bullet")
            }

            NavigationViewWrapper {
                KitchenView(
                    dishes: dishes,
                    entries: entries,
                    foodCatalog: foodCatalog,
                    dailyLimit: dailyLimit,
                    hasHealthKitAccess: syncCoordinator.hasHealthKitAccess,
                    onRequestHealthKit: {
                        _ = await authorizeAndSyncHealthKit()
                    },
                    onLog: { addEntry($0) },
                    onUndoLog: { deleteEntries(ids: [$0]) }
                )
            }
            .tabItem {
                Label("Kitchen", systemImage: "frying.pan")
            }

            NavigationViewWrapper {
                SettingsView(
                    onRunSetup: { openSetup(.rerun) },
                    onRequestHealthKit: {
                        _ = await authorizeAndSyncHealthKit()
                    },
                    hasHealthKitAccess: syncCoordinator.hasHealthKitAccess,
                    todayActiveCalories: dailyActiveCaloriesBurned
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
        .waterWidgetSync(profile: profile, entries: waterEntries, activeCalories: dailyActiveCaloriesBurned, day: currentDay)
        .waterHealthSync(waterHealth, profile: profile, entries: waterEntries)
        // Plays for Save, one-tap logging (while the Add sheet is still up), Log Again and Edit.
        .sensoryFeedback(.success, trigger: savedEntryCount)
        .modifier(WaterReminderRefresher(activeCalories: dailyActiveCaloriesBurned))
        .waterWeatherRefresh(profile: profile)
        .settingsSync(profile: profile)
        .sheet(isPresented: $showingAddEntrySheet) {
            FoodEntrySheet(
                foodCatalog: foodCatalog,
                recentFoods: FoodSuggestionService.recents(from: entries, now: .now),
                initialSaveToCatalog: profile?.autoSaveToCatalog ?? true,
                todayTotal: CalorieSummaryCalculator.dailyTotal(from: entries, on: .now),
                dailyLimit: dailyLimit,
                dishes: dishes,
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
        // iCloud can bring in a second copy of the Suggested foods at any time.
        .onChange(of: profiles.count) { _, _ in ProfileStore.deduplicate(in: modelContext) }
        .onChange(of: foodCatalog.count) { _, _ in CatalogSeeder.removeDuplicateSuggestions(in: modelContext) }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }

            currentDay = .now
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
                if !waterUsesActiveCalories { clearActiveCaloriesState() }
                return
            }

            Task {
                guard useHealthSync else { return }
                // A profile that just loaded isn't the user asking, so it must not raise the Health sheet.
                await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: previous != nil)
            }
        }
        // Water only reads what Health already allows; it never raises the permission sheet.
        .onChange(of: waterUsesActiveCalories) { _, uses in
            guard uses else { return }
            Task { await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            currentDay = .now
            guard waterUsesActiveCalories else { return }
            Task { await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: false) }
        }
    }

    /// In order: the profile, legacy preferences, entry repair, Suggested foods, reminder, Health.
    private func runLaunchTasks() async {
        let profile = ProfileStore.current(in: modelContext, newProfileUsesHealth: syncCoordinator.hasHealthKitAccess)
        LegacyProfilePreferencesMigrationService.migrateIfNeeded(profile: profile)
        WaterWidgetSync().importPending(into: modelContext)
        FoodEntrySourceRepair.repair(storedEntries())
        if seedsSuggestedFoods {
            CatalogSeeder.seedIfNeeded(in: modelContext)
        }
        CatalogSeeder.removeDuplicateSuggestions(in: modelContext)
        // Schedules a reminder that came from iCloud, and clears one that another device turned off.
        await updateReminderSchedule(enabled: profile.enableReminders)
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
        _ = await syncCoordinator.requestAuthorization(includeActiveCalories: true, includeWater: profile?.tracksWater == true)
        syncCoordinator.refreshAuthorizationStatus()
        guard syncCoordinator.hasHealthKitAccess else {
            profile?.useHealthSync = false
            return false
        }

        await refreshFromHealthKit()
        await syncAllEntriesWithHealthKit()
        syncWaterWithHealth()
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
        // Autosave can take seconds, and a meal logged just before the app is closed would be lost.
        try? modelContext.save()

        let localSnapshots = FoodEntryMergeService.deduplicatedLatestByID(
            storedEntries().map(CalorieEntryPayload.init) + [CalorieEntryPayload(entry)]
        )

        healthWrites.enqueue {
            await syncEntriesWithHealthKit(localSnapshots)
        }

        return entry.id
    }

    /// Water has its own Health queue; `waterHealthSync` picks up what's logged.
    @discardableResult
    @MainActor private func addWater(milliliters: Double, consumedAt: Date) -> UUID {
        let entry = WaterEntry(milliliters: milliliters, consumedAt: consumedAt, updatedAt: .now)
        withAnimation {
            modelContext.insert(entry)
        }
        try? modelContext.save()
        savedEntryCount += 1
        return entry.id
    }

    @MainActor private func updateWater(_ entry: WaterEntry, milliliters: Double, consumedAt: Date) {
        entry.milliliters = milliliters
        entry.consumedAt = consumedAt
        entry.updatedAt = .now
        try? modelContext.save()
        savedEntryCount += 1
        waterHealth.markChanged(entry.id)
    }

    @MainActor private func deleteWater(id: UUID) {
        let descriptor = FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.id == id })
        let matches = (try? modelContext.fetch(descriptor)) ?? []
        waterHealth.delete(matches)
        withAnimation {
            matches.forEach(modelContext.delete)
        }
        try? modelContext.save()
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
        // A dish logged again from a recent chip would otherwise land in Your Foods as a second copy.
        let dishes = (try? modelContext.fetch(FetchDescriptor<Dish>())) ?? []
        guard FoodSuggestionService.isNewFood(name, catalog: catalog, dishes: dishes) else { return }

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
        try? modelContext.save()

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
        try? modelContext.save()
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
        await applyHealthChanges()

        // Keep active-calorie values warm on launch/resume so Home reflects current Health data.
        await refreshActiveCaloriesBurned(requestAuthorizationIfNeeded: false)
    }

    /// Meals Pasa saved to Health from any device, however old, and meals deleted in Health or on another
    /// device. The first time on a device this brings the whole history back.
    private func applyHealthChanges() async {
        guard useHealthSync, syncCoordinator.hasHealthKitAccess else { return }
        let anchors = HealthAnchorStore()
        let anchor = anchors.load(.meals)
        guard let changes = await syncCoordinator.pullChanges(since: anchor) else { return }

        // Other apps' meals come from the short lookback above, not from years of someone else's history.
        let own = changes.added.filter { $0.source == FoodEntrySource.manual }
        FoodEntryMergeService.upsert(healthWrites.withoutDeleted(own), into: storedEntries()) { newEntry in
            modelContext.insert(newEntry)
        }

        let candidates = HealthDeletions.candidates(
            among: storedEntries().map { ($0.id, $0.healthKitSampleIdentifier) },
            deletedSampleIDs: changes.deletedSampleIDs,
            hasEarlierAnchor: anchor != nil
        )
        if !candidates.isEmpty {
            // An edit replaces the sample, which Health also reports as a deletion.
            guard let alive = await syncCoordinator.entriesWithSamples(among: candidates) else { return }
            _ = FoodEntryDeletionService.delete(ids: candidates.subtracting(alive), from: modelContext)
        }

        do {
            try modelContext.save()
            anchors.save(changes.anchor, for: .meals)
        } catch {
            print("Warning: Could not save changes from Apple Health: \(error)")
        }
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
        // First, so a meal deleted on another device isn't written to Health again.
        await applyHealthChanges()
        let stored = Set(storedEntries().map(\.id))
        let snapshots = snapshots.filter { stored.contains($0.id) }
        let mergedPayloads = await syncCoordinator.sync(localEntries: healthWrites.withoutDeleted(snapshots))

        FoodEntryMergeService.upsert(healthWrites.withoutDeleted(mergedPayloads), into: storedEntries()) { newEntry in
            modelContext.insert(newEntry)
        }
        // The sample IDs just noted are how a deletion on another device is recognized.
        try? modelContext.save()
    }

    /// Pulls recent Health entries, then pushes and merges every local entry.
    private func syncNow() async {
        await refreshFromHealthKit()
        await syncAllEntriesWithHealthKit()
        await syncWaterWithHealth()?.value
    }

    @discardableResult
    private func syncWaterWithHealth() -> Task<Void, Never>? {
        waterHealth.sync(context: modelContext, useHealthSync: useHealthSync, tracksWater: profile?.tracksWater == true)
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
        .modelContainer(for: [FoodEntry.self, FoodCatalogItem.self, UserProfile.self, WaterEntry.self, Dish.self, SyncedSettings.self])
}
