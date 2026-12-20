//
//  SettingsView.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Query private var profiles: [UserProfile]
    @Query(sort: \FoodCatalogItem.name) private var foodCatalog: [FoodCatalogItem]
    @Query(sort: \FoodEntry.consumedAt, order: .reverse) private var entries: [FoodEntry]

    @State private var showingHealthImportSheet = false
    @State private var isLoadingHealthImportCandidates = false
    @State private var healthImportStatusMessage: String?
    @State private var healthImportCandidates: [HealthImportCandidate] = []
    @State private var cachedHealthImportCandidates: [HealthImportCandidate] = []
    @State private var cachedHealthImportFetchedAt: Date?
    @State private var isUpdatingReminderPreference = false
    @State private var reminderPermissionMessage: String?
    @State private var pendingSaveTask: Task<Void, Never>?
    @State private var showingSaveErrorAlert = false
    @State private var saveErrorMessage: String?
    @AppStorage("useCloudKitPersistence") private var useCloudKitPersistence = false
    private let healthKitService = HealthKitService()
    private let reminderManager = ReminderManager()
    private let saveDebounceNanoseconds: UInt64 = 350_000_000
    private let healthImportLookbackDays = 90
    private let healthImportPageDays = 30
    private let healthImportCacheTTL: TimeInterval = 10 * 60
    let onOpenQuickStart: () -> Void
    let onRequestHealthKit: () async -> Void
    let hasHealthKitAccess: Bool

    init(
        onOpenQuickStart: @escaping () -> Void,
        onRequestHealthKit: @escaping () async -> Void,
        hasHealthKitAccess: Bool
    ) {
        self.onOpenQuickStart = onOpenQuickStart
        self.onRequestHealthKit = onRequestHealthKit
        self.hasHealthKitAccess = hasHealthKitAccess
    }

    private var profile: UserProfile {
        if let existing = profiles.first {
            return existing
        }

        let fallbackProfile = UserProfile()
        modelContext.insert(fallbackProfile)
        return fallbackProfile
    }

    @State private var isAgeExpanded = false
    @State private var isHeightExpanded = false
    @State private var isWeightExpanded = false
    @State private var dailyTargetInput: String = ""
    @State private var weeklyTargetInput: String = ""
    @FocusState private var focusedTargetField: TargetField?
    @ScaledMetric(relativeTo: .body) private var targetFieldWidth: CGFloat = 100

    private struct ActivityLevel: Identifiable {
        let id: String
        let title: String
        let multiplier: Double
    }

    private let activityLevels: [ActivityLevel] = [
        ActivityLevel(id: "sedentary", title: "Sedentary", multiplier: 1.2),
        ActivityLevel(id: "lightlyActive", title: "Lightly Active", multiplier: 1.375),
        ActivityLevel(id: "moderatelyActive", title: "Moderately Active", multiplier: 1.55),
        ActivityLevel(id: "veryActive", title: "Very Active", multiplier: 1.725),
        ActivityLevel(id: "extraActive", title: "Extra Active", multiplier: 1.9)
    ]

    private var selectedActivityLevelID: Binding<String> {
        Binding(
            get: {
                let closest = activityLevels.min {
                    abs($0.multiplier - profile.activityMultiplier) < abs($1.multiplier - profile.activityMultiplier)
                }
                return closest?.id ?? activityLevels[0].id
            },
            set: { newID in
                guard let selected = activityLevels.first(where: { $0.id == newID }) else { return }
                profile.activityMultiplier = selected.multiplier
            }
        )
    }

    private var dailyTargetTextBinding: Binding<String> {
        Binding(
            get: { dailyTargetInput },
            set: { dailyTargetInput = sanitizeTargetInput($0) }
        )
    }

    private var weeklyTargetTextBinding: Binding<String> {
        Binding(
            get: { weeklyTargetInput },
            set: { weeklyTargetInput = sanitizeTargetInput($0) }
        )
    }

    private var burnAdjustmentMultiplier: Double {
        profile.nutritionGoal == .loseWeight ? 0.8 : 1.0
    }

    private var burnAdjustmentSummary: String {
        let percent = Int((burnAdjustmentMultiplier * 100).rounded())
        return "Adjusted max = base target + \(percent)% of active calories burned (today/week so far)."
    }

    private var personalCatalog: [FoodCatalogItem] {
        foodCatalog.filter { $0.isUserAdded }
    }

    private var localHealthImportCandidates: [HealthImportCandidate] {
        HealthImportCandidateService
            .localFallbackCandidates(from: entries, existingCatalog: foodCatalog)
            .map(HealthImportCandidate.init)
    }

    private var importBlockReason: ImportBlockReason? {
        ImportBlockReason.make(useHealthSync: profile.useHealthSync, hasAccess: hasHealthKitAccess)
    }

    private var canImportFoodsFromHealth: Bool {
        importBlockReason == nil && !isLoadingHealthImportCandidates
    }

    var body: some View {
        Form {
            Section("Privacy & Sync") {
                Toggle(isOn: $useCloudKitPersistence) {
                    Label {
                        Text("Sync with iCloud")
                    } icon: {
                        Image(systemName: "icloud")
                            .foregroundStyle(Color.pasaWeekly)
                    }
                }
                Text("Data stays on disk either way. Turn this on to sync through iCloud after you relaunch the app.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle(isOn: Binding(
                    get: { profile.useHealthSync },
                    set: { profile.useHealthSync = $0 }
                )) {
                    Label {
                        Text("Enable Health sync")
                    } icon: {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(Color.pasaAbove)
                    }
                }
                if !profile.useHealthSync {
                    Text("Turn on Health sync to request and use Health access.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if hasHealthKitAccess {
                    Text("Health access is on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Button("Allow Health Access") {
                        Task { await onRequestHealthKit() }
                    }
                }
                Toggle(isOn: Binding(
                    get: { profile.enableReminders },
                    set: { newValue in
                        Task {
                            await updateReminderPreference(enabled: newValue)
                        }
                    }
                )) {
                    Label {
                        Text("Enable reminders")
                    } icon: {
                        Image(systemName: "bell")
                            .foregroundStyle(Color.pasaBelow)
                    }
                }
                if let reminderPermissionMessage {
                    Text(reminderPermissionMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Open Notification Settings") {
                        openNotificationSettings()
                    }
                    .font(.caption)
                }
            }
            .pasaRowBackground()

            if !profile.hasCompletedQuickStart {
                Section("Quick Start") {
                    Label(
                        profile.hasCompletedQuickStart ? "Completed" : "Not completed",
                        systemImage: profile.hasCompletedQuickStart ? "checkmark.circle.fill" : "exclamationmark.circle"
                    )
                    Button("Open Quick Start") {
                        onOpenQuickStart()
                    }
                }
                .pasaRowBackground()
            }

            Section {
                Picker(
                    "Biological Sex",
                    selection: Binding(
                        get: { profile.biologicalSex },
                        set: { profile.biologicalSex = $0 }
                    )
                ) {
                    ForEach(BiologicalSex.allCases) { sex in
                        Text(sex.rawValue.capitalized).tag(sex)
                    }
                }

                Button {
                    toggleExpandedPicker(.age)
                } label: {
                    HStack {
                        Text("Age")
                        Spacer()
                        Text("\(profile.age) years")
                            .foregroundStyle(.secondary)
                        Image(systemName: isAgeExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                if isAgeExpanded {
                    Picker("Age", selection: Binding(
                        get: { profile.age },
                        set: { profile.age = $0 }
                    )) {
                        ForEach(13...100, id: \.self) { age in
                            Text("\(age) years").tag(age)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                    .frame(height: 120)
                }

                Button {
                    toggleExpandedPicker(.height)
                } label: {
                    HStack {
                        Text("Height")
                        Spacer()
                        Text("\(Int(profile.heightCm.rounded())) cm")
                            .foregroundStyle(.secondary)
                        Image(systemName: isHeightExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                if isHeightExpanded {
                    Picker("Height", selection: Binding(
                        get: { Int(profile.heightCm.rounded()) },
                        set: { profile.heightCm = Double($0) }
                    )) {
                        ForEach(120...230, id: \.self) { height in
                            Text("\(height) cm").tag(height)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                    .frame(height: 120)
                }

                Button {
                    toggleExpandedPicker(.weight)
                } label: {
                    HStack {
                        Text("Weight")
                        Spacer()
                        Text("\(Int(profile.weightKg.rounded())) kg")
                            .foregroundStyle(.secondary)
                        Image(systemName: isWeightExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)

                if isWeightExpanded {
                    Picker("Weight", selection: Binding(
                        get: { Int(profile.weightKg.rounded()) },
                        set: { profile.weightKg = Double($0) }
                    )) {
                        ForEach(35...250, id: \.self) { weight in
                            Text("\(weight) kg").tag(weight)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                    .frame(height: 120)
                }

                Picker("Activity Level", selection: selectedActivityLevelID) {
                    ForEach(activityLevels) { level in
                        Text(level.title)
                            .tag(level.id)
                    }
                }
            } header: {
                Text("Profile")
            } footer: {
                Text("Activity multiplier: \(profile.activityMultiplier.formatted(.number.precision(.fractionLength(3)))).")
            }
            .pasaRowBackground()
            Section("Metabolism") {
                NavigationLink {
                    TDEEEquationSettingsView(profile: profile)
                } label: {
                    LabeledContent("TDEE Equation") {
                        Text(profile.tdeeEquation.title)
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent("Estimated BMR") {
                    Text("\(Int(profile.estimatedBMR()).formatted()) cal/day")
                }
                LabeledContent("Estimated TDEE") {
                    Text("\(Int(profile.estimatedTDEE()).formatted()) cal/day")
                }
            }
            .pasaRowBackground()
            Section("Targets") {
                Toggle("Adjust max with active calories burned", isOn: Binding(
                    get: { profile.includeActiveCaloriesInMax },
                    set: { profile.includeActiveCaloriesInMax = $0 }
                ))

                Text(burnAdjustmentSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker(
                    "Goal",
                    selection: Binding(
                        get: { profile.nutritionGoal },
                        set: { profile.nutritionGoal = $0 }
                    )
                ) {
                    ForEach(NutritionGoal.allCases) { goal in
                        Text(goal.title).tag(goal)
                    }
                }

                if profile.nutritionGoal == .loseWeight {
                    Picker(
                        "Weekly loss pace",
                        selection: Binding(
                            get: { profile.weightLossPace },
                            set: { profile.weightLossPace = $0 }
                        )
                    ) {
                        ForEach(WeightLossPace.allCases) { pace in
                            Text(pace.title).tag(pace)
                        }
                    }
                }

                LabeledContent("Recommended daily") {
                    Text("\(Int(profile.recommendedDailyTarget())) cal")
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Recommended weekly") {
                    Text("\(Int(profile.recommendedWeeklyTarget())) cal")
                        .foregroundStyle(.secondary)
                }

                Button("Use Recommended Targets") {
                    profile.dailyCalorieTarget = profile.recommendedDailyTarget()
                    profile.weeklyCalorieTarget = profile.recommendedWeeklyTarget()
                    dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
                    weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
                    commitProfileChangesImmediately()
                }

                LabeledContent("Daily target") {
                    HStack(spacing: 8) {
                        TextField("2,000", text: dailyTargetTextBinding)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedTargetField, equals: .daily)
                            .frame(minWidth: 80, idealWidth: targetFieldWidth, maxWidth: 200)
                        Text("cal")
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent("Weekly target") {
                    HStack(spacing: 8) {
                        TextField("14,000", text: weeklyTargetTextBinding)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedTargetField, equals: .weekly)
                            .frame(minWidth: 80, idealWidth: targetFieldWidth, maxWidth: 200)
                        Text("cal")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .pasaRowBackground()

            Section("Your Foods") {
                Toggle(isOn: Binding(
                    get: { profile.autoSaveToCatalog },
                    set: { profile.autoSaveToCatalog = $0 }
                )) {
                    Label {
                        Text("Save new foods automatically")
                    } icon: {
                        Image(systemName: "fork.knife")
                            .foregroundStyle(Color.pasaDaily)
                    }
                }
                Text("Foods you type in yourself are added to Your Foods, so you can find them in All Foods next time.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button {
                    Task {
                        await loadHealthImportCandidates()
                    }
                } label: {
                    HStack(spacing: 8) {
                        if isLoadingHealthImportCandidates {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(isLoadingHealthImportCandidates ? "Loading Health foods…" : "Import Foods from Health")
                    }
                }
                .disabled(!canImportFoodsFromHealth)

                switch importBlockReason {
                case .syncOff:
                    Text("Turn on Health sync under Privacy & Sync to import foods you've logged in other apps.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                case .noAccess:
                    Text("Pasa needs Health access to read your foods.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Allow Health Access") {
                        Task { await onRequestHealthKit() }
                    }
                case nil:
                    EmptyView()
                }

                if let healthImportStatusMessage {
                    Text(healthImportStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if personalCatalog.isEmpty {
                    Text("No saved foods yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(personalCatalog) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(item.defaultAmountDescription)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(Int(item.caloriesPerDefaultAmount)) cal")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: deletePersonalCatalogItems)
                }
            }
            .pasaRowBackground()

            Button {
                if let url = URL(string: "https://ko-fi.com/bitforger") {
                    openURL(url)
                }
            } label: {
                Label {
                    Text("Support the developer")
                } icon: {
                    Image(systemName: "heart")
                        .foregroundStyle(Color.pasaAbove)
                }
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .sheet(isPresented: $showingHealthImportSheet) {
            HealthKitCatalogImportSheet(candidates: healthImportCandidates) { selected in
                importCatalogItems(selected)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isAgeExpanded)
        .animation(.easeInOut(duration: 0.2), value: isHeightExpanded)
        .animation(.easeInOut(duration: 0.2), value: isWeightExpanded)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if focusedTargetField != nil {
                    Button("Done") {
                        commitTargetFieldEdits()
                        focusedTargetField = nil
                    }
                }
            }
        }
        .onAppear {
            dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
            weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
        }
        .onDisappear {
            flushPendingProfileSave()
        }
        .onChange(of: focusedTargetField) { oldValue, newValue in
            if oldValue != nil && newValue == nil {
                commitTargetFieldEdits()
            }
            if newValue == .daily {
                dailyTargetInput = sanitizeTargetInput(dailyTargetInput)
            }
            if newValue == .weekly {
                weeklyTargetInput = sanitizeTargetInput(weeklyTargetInput)
            }
        }
        .onChange(of: profile.dailyCalorieTarget) { _, newValue in
            if focusedTargetField != .daily {
                dailyTargetInput = formattedCalories(newValue)
            }
        }
        .onChange(of: profile.weeklyCalorieTarget) { _, newValue in
            if focusedTargetField != .weekly {
                weeklyTargetInput = formattedCalories(newValue)
            }
        }
        .onChange(of: profile.age) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.heightCm) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.weightKg) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.activityMultiplier) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.biologicalSex) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.nutritionGoal) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.weightLossPace) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.includeActiveCaloriesInMax) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.useHealthSync) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.enableReminders) { _, _ in scheduleDebouncedProfileSave() }
        .onChange(of: profile.autoSaveToCatalog) { _, _ in scheduleDebouncedProfileSave() }
        .alert("Couldn't Save Settings", isPresented: $showingSaveErrorAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
        .navigationTitle("Settings")
        
    }

    private enum ExpandedPickerField {
        case age
        case height
        case weight
    }

    private enum TargetField {
        case daily
        case weekly
    }

    private func toggleExpandedPicker(_ field: ExpandedPickerField) {
        withAnimation {
            switch field {
            case .age:
                isAgeExpanded.toggle()
                if isAgeExpanded {
                    isHeightExpanded = false
                    isWeightExpanded = false
                }
            case .height:
                isHeightExpanded.toggle()
                if isHeightExpanded {
                    isAgeExpanded = false
                    isWeightExpanded = false
                }
            case .weight:
                isWeightExpanded.toggle()
                if isWeightExpanded {
                    isAgeExpanded = false
                    isHeightExpanded = false
                }
            }
        }
    }

    private func commitTargetFieldEdits() {
        let dailyDigits = sanitizeTargetInput(dailyTargetInput)
        if let daily = Int(dailyDigits) {
            let clampedDaily = min(max(Double(daily), 800), 6000)
            profile.dailyCalorieTarget = clampedDaily
            dailyTargetInput = formattedCalories(clampedDaily)
        } else {
            dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
        }

        let weeklyDigits = sanitizeTargetInput(weeklyTargetInput)
        if let weekly = Int(weeklyDigits) {
            let clampedWeekly = min(max(Double(weekly), 5600), 42000)
            profile.weeklyCalorieTarget = clampedWeekly
            weeklyTargetInput = formattedCalories(clampedWeekly)
        } else {
            weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
        }
        
        // Explicit save on explicit "Done" action avoids debounce lag for target fields.
        commitProfileChangesImmediately()
    }

    private func scheduleDebouncedProfileSave() {
        pendingSaveTask?.cancel()
        pendingSaveTask = Task {
            try? await Task.sleep(nanoseconds: saveDebounceNanoseconds)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                commitProfileChangesImmediately()
            }
        }
    }

    private func flushPendingProfileSave() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        Task { @MainActor in
            await Task.yield()
            commitProfileChangesImmediately()
        }
    }

    private func commitProfileChangesImmediately() {
        pendingSaveTask?.cancel()
        pendingSaveTask = nil
        do {
            try modelContext.save()
        } catch {
            saveErrorMessage = error.localizedDescription
            showingSaveErrorAlert = true
            print("Warning: Failed to save profile changes: \(error)")
        }
    }

    @MainActor
    private func updateReminderPreference(enabled: Bool) async {
        guard !isUpdatingReminderPreference else { return }
        isUpdatingReminderPreference = true
        defer { isUpdatingReminderPreference = false }

        if !enabled {
            profile.enableReminders = false
            reminderPermissionMessage = nil
            _ = await reminderManager.updateReminderSchedule(enabled: false)
            commitProfileChangesImmediately()
            return
        }

        let status = await reminderManager.updateReminderSchedule(enabled: true)
        switch status {
        case .scheduled:
            profile.enableReminders = true
            reminderPermissionMessage = nil
        case .disabled:
            profile.enableReminders = false
            reminderPermissionMessage = nil
        case .denied:
            profile.enableReminders = false
            reminderPermissionMessage = "Notifications are off. Turn them on in Settings to enable reminders."
        case .error(let error):
            profile.enableReminders = false
            reminderPermissionMessage = "Reminder setup failed: \(error.localizedDescription)"
        }

        commitProfileChangesImmediately()
    }

    private func openNotificationSettings() {
#if canImport(UIKit)
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(settingsURL)
#endif
    }

    private func deletePersonalCatalogItems(offsets: IndexSet) {
        let idsToDelete = offsets.map { personalCatalog[$0].id }
        for item in foodCatalog where idsToDelete.contains(item.id) {
            modelContext.delete(item)
        }
    }

    @MainActor private func loadHealthImportCandidates() async {
        guard importBlockReason == nil else { return }

        if HealthImportCandidateService.shouldUseCachedResult(
            fetchedAt: cachedHealthImportFetchedAt,
            ttl: healthImportCacheTTL
        ),
           !cachedHealthImportCandidates.isEmpty,
           let cachedHealthImportFetchedAt {
            healthImportCandidates = cachedHealthImportCandidates
            healthImportStatusMessage = "Showing cached results (\(cachedHealthImportCandidates.count) foods, updated \(relativeTimestamp(for: cachedHealthImportFetchedAt)))."
            showingHealthImportSheet = true
            return
        }

        isLoadingHealthImportCandidates = true
        healthImportStatusMessage = "Scanning Health foods from the last \(healthImportLookbackDays) days..."

        defer {
            isLoadingHealthImportCandidates = false
        }

        let now = Date()
        let startDate = Calendar.current.date(byAdding: .day, value: -healthImportLookbackDays, to: now) ?? now
        let windows = HealthImportCandidateService.makeFetchWindows(
            from: startDate,
            to: now,
            stepDays: healthImportPageDays
        )
        var fetchedPayloads: [CalorieEntryPayload] = []
        var encounteredHealthFetchError = false

        for (index, window) in windows.enumerated() {
            healthImportStatusMessage = "Scanning Health foods... \(index + 1)/\(windows.count)"
            do {
                let pagePayloads = try await fetchHealthEntries(from: window.start, to: window.end)
                fetchedPayloads.append(contentsOf: pagePayloads)
            } catch {
                encounteredHealthFetchError = true
            }
        }

        let importedCandidates = HealthImportCandidateService
            .importedCandidates(from: fetchedPayloads, existingCatalog: foodCatalog)
            .map(HealthImportCandidate.init)
        let fallbackCandidates = importedCandidates.isEmpty ? localHealthImportCandidates : importedCandidates

        healthImportCandidates = fallbackCandidates
        cachedHealthImportCandidates = fallbackCandidates
        cachedHealthImportFetchedAt = now

        if fallbackCandidates.isEmpty {
            healthImportStatusMessage = encounteredHealthFetchError
                ? "Couldn't read Health foods right now. Try again in a moment."
                : "No importable foods found in the last \(healthImportLookbackDays) days."
            showingHealthImportSheet = false
        } else {
            if importedCandidates.isEmpty {
                healthImportStatusMessage = encounteredHealthFetchError
                    ? "Health read was partially unavailable. Showing \(fallbackCandidates.count) candidates from previous sync entries."
                    : "Found \(fallbackCandidates.count) importable foods from previous sync entries."
            } else {
                healthImportStatusMessage = "Found \(fallbackCandidates.count) importable foods from Health."
            }
            showingHealthImportSheet = true
        }
    }

    private func relativeTimestamp(for date: Date) -> String {
        Self.relativeDateTimeFormatter.localizedString(for: date, relativeTo: Date())
    }

    private func fetchHealthEntries(from startDate: Date, to endDate: Date) async throws -> [CalorieEntryPayload] {
        try await healthKitService.fetchEntries(from: startDate, to: endDate)
    }


    private func importCatalogItems(_ candidates: [HealthImportCandidate]) {
        var existingNames = Set(foodCatalog.map { normalizedCatalogName($0.name) })
        var insertedCount = 0

        for candidate in candidates {
            let normalized = normalizedCatalogName(candidate.name)
            guard !normalized.isEmpty, !existingNames.contains(normalized) else { continue }

            modelContext.insert(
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

        if insertedCount > 0 {
            commitProfileChangesImmediately()
        }

        let skippedCount = max(0, candidates.count - insertedCount)
        if insertedCount > 0, skippedCount == 0 {
            healthImportStatusMessage = "Imported \(insertedCount) food\(insertedCount == 1 ? "" : "s") into Your Foods."
        } else if insertedCount > 0 {
            healthImportStatusMessage = "Imported \(insertedCount) food\(insertedCount == 1 ? "" : "s"). Skipped \(skippedCount) duplicate\(skippedCount == 1 ? "" : "s")."
        } else {
            healthImportStatusMessage = "No new foods were imported."
        }
    }

    private func normalizedCatalogName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func sanitizeTargetInput(_ input: String) -> String {
        input.filter(\.isNumber)
    }

    private func formattedCalories(_ value: Double) -> String {
        Self.calorieNumberFormatter.string(from: NSNumber(value: Int(value.rounded()))) ?? "\(Int(value.rounded()))"
    }

    private static let calorieNumberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = Locale.current.groupingSeparator
        formatter.usesGroupingSeparator = true
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    private static let relativeDateTimeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()
}

#Preview {
    NavigationStack {
        SettingsView(
            onOpenQuickStart: {},
                onRequestHealthKit: {},
                hasHealthKitAccess: false
        )
    }
    .modelContainer(for: [UserProfile.self], inMemory: true)
}

private struct HealthImportCandidate: Identifiable {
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

private struct HealthKitCatalogImportSheet: View {
    @Environment(\.dismiss) private var dismiss

    let candidates: [HealthImportCandidate]
    let onImport: ([HealthImportCandidate]) -> Void

    @State private var selectedIDs: Set<String> = []

    var body: some View {
        NavigationStack {
            List(candidates) { candidate in
                Button {
                    toggleSelection(candidate)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(candidate.name)
                            Text(candidate.amountDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(candidate.calories)) cal")
                            .foregroundStyle(.secondary)
                        Image(systemName: selectedIDs.contains(candidate.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selectedIDs.contains(candidate.id) ? Color.pasaWeekly : Color.secondary)
                    }
                }
                .buttonStyle(.plain)
                .pasaRowBackground()
            }
            .pasaListBackground()
            .overlay {
                if candidates.isEmpty {
                    Text("No new foods found from Health history.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import from Health")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        onImport(candidates.filter { selectedIDs.contains($0.id) })
                        dismiss()
                    }
                    .disabled(selectedIDs.isEmpty)
                }
            }
        }
    }

    private func toggleSelection(_ candidate: HealthImportCandidate) {
        if selectedIDs.contains(candidate.id) {
            selectedIDs.remove(candidate.id)
        } else {
            selectedIDs.insert(candidate.id)
        }
    }
}
