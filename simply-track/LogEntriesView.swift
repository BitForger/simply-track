//
//  LogEntriesView.swift
//  simply-track
//
//  Created by Noah on 9/17/26.
//

import SwiftUI

struct LogEntriesView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    // Owned here: the environment's value above this view doesn't change when its Edit button is tapped.
    @State private var editMode: EditMode = .inactive
    @State private var entryBeingEdited: FoodEntry?
    @State private var selectedEntryIDs = Set<UUID>()
    @ScaledMetric(relativeTo: .largeTitle) private var markHeight: CGFloat = 52

    private enum AllFoodsChoice {
        case food(FoodSuggestion)
        case newFood(String)
        case dish(DishPortionSnapshot)
    }

    // The draft outlives Edit mode, which hides the form.
    @State private var draft = FoodEntryDraft()
    @State private var isFormOpen = false
    @State private var lastLogged: LoggedEntryNotice?
    // A snapshot, so the chips don't reorder under the user's finger as they log.
    @State private var recentFoods: [FoodSuggestion] = []
    @State private var showingAllFoods = false
    @State private var allFoodsChoice: AllFoodsChoice?
    @State private var portionDish: DishPortionSnapshot?
    @FocusState private var focus: EntryFormField?

    let entries: [FoodEntry]
    let useHealthSync: Bool
    let foodCatalog: [FoodCatalogItem]
    var dishes: [Dish] = []
    let savesNewFoodsByDefault: Bool
    /// Today's limit with any burn bonus, or nil when there's no profile.
    let dailyLimit: Double?
    let onLog: (AddFoodEntryPayload) -> UUID
    let onUndoLog: (UUID) -> Void
    let onDeleteEntries: (IndexSet) -> Void
    let onEditEntry: (FoodEntry, EditableFoodEntryValues) -> Void
    let onLogAgain: (FoodEntry) -> Void
    /// Empty while water isn't tracked, which hides the Water rows.
    var waterEntries: [WaterEntry] = []
    var onEditWater: (WaterEntry, Double, Date) -> Void = { _, _, _ in }
    var onDeleteWater: (UUID) -> Void = { _ in }
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""

    private var todayEntries: [FoodEntry] {
        entries.filter { Calendar.current.isDateInToday($0.consumedAt) }
    }

    private var yesterdayDate: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    }

    private var todayCalories: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: .now)
    }

    private var yesterdayCalories: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: yesterdayDate)
    }

    private var yesterdayEntries: [FoodEntry] {
        entries.filter { Calendar.current.isDate($0.consumedAt, inSameDayAs: yesterdayDate) }
    }

    private var dietaryHistoryURLs: [URL] {
        [
            "x-apple-health://SampleType?type=HKQuantityTypeIdentifierDietaryEnergyConsumed",
            "x-apple-health://browse?query=Dietary Energy",
            "x-apple-health://"
        ].compactMap(URL.init(string:))
    }

    private var hasNoEntries: Bool {
        todayEntries.isEmpty && yesterdayEntries.isEmpty
    }

    /// The empty state is about both days having nothing at all, water included.
    private var showsEmptyState: Bool {
        hasNoEntries && !hasWater(on: .now) && !hasWater(on: yesterdayDate)
    }

    private func hasWater(on day: Date) -> Bool {
        !WaterTargetCalculator.entries(waterEntries, on: day).isEmpty
    }

    private var isEditing: Bool {
        editMode.isEditing
    }

    var body: some View {
        List(selection: $selectedEntryIDs) {
            if !isEditing {
                entryForm
            }
            if showsEmptyState {
                emptyStateSection
            } else {
                daySections
            }
        }
        .pasaListBackground()
        .scrollDismissesKeyboard(.interactively)
#if os(iOS)
        .overlay(alignment: .bottomTrailing) {
            if #available(iOS 26.0, *), focus == nil, !isEditing {
                Button {
                    openHealthDietaryHistory()
                } label: {
                    Label("Previous History", systemImage: "heart.text.square")
                        .pasaProminentLabel()
                }
                .buttonStyle(.glassProminent)
                .tint(.pasaDaily)
                .padding(.trailing, 16)
                .padding(.bottom, 20)
            }
        }
#endif
        .navigationTitle("Log")
        .sheet(isPresented: $showingAllFoods, onDismiss: applyAllFoodsChoice) {
            AllFoodsSheet(
                catalog: foodCatalog,
                onPick: { allFoodsChoice = .food(FoodSuggestionService.suggestion(for: $0, origin: .suggested)) },
                onNewFood: { allFoodsChoice = .newFood($0) },
                dishes: dishes,
                onPickDish: { allFoodsChoice = DishPortionSnapshot($0).map(AllFoodsChoice.dish) }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .tint(.accentColor)
        }
        .sheet(item: $portionDish) { dish in
            DishPortionSheet(
                dish: dish,
                initialTime: draft.consumedAt,
                todayTotal: todayCalories,
                dailyLimit: dailyLimit,
                onLog: logDish
            )
            .tint(.accentColor)
        }
        .sheet(item: $entryBeingEdited) { entry in
            FoodEntrySheet(
                editing: entry,
                foodCatalog: foodCatalog,
                recentFoods: recentFoods,
                todayTotal: CalorieSummaryCalculator.dailyTotal(from: entries.filter { $0.id != entry.id }, on: .now),
                dailyLimit: dailyLimit,
                onSave: { onEditEntry(entry, $0) }
            )
            .tint(.accentColor)
        }
        .toolbar {
#if os(iOS)
            if !hasNoEntries {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }

            if isEditing {
                ToolbarItem(placement: .bottomBar) {
                    Button(role: .destructive) {
                        deleteSelectedEntries()
                    } label: {
                        Text(selectedEntryIDs.isEmpty ? "Delete Selected" : "Delete Selected (\(selectedEntryIDs.count))")
                    }
                    .disabled(selectedEntryIDs.isEmpty)
                }
            }
#endif
        }
        .onAppear(perform: refreshRecents)
        .onDisappear { lastLogged = nil }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshRecents() }
        }
        .onChange(of: entries.count) { _, _ in
            if recentFoods.isEmpty { refreshRecents() }
            if let lastLogged, !entries.contains(where: { $0.id == lastLogged.entryID }) {
                self.lastLogged = nil
            }
        }
        .onChange(of: focus) { _, field in
            if field != nil {
                setFormOpen(true)
            } else if draft.isBlank && draft.consumedAt == nil {
                setFormOpen(false)
            }
        }
#if os(iOS)
        // The tab bar would cover Delete Selected.
        .toolbar(isEditing ? .hidden : .automatic, for: .tabBar)
#endif
        .environment(\.editMode, $editMode)
        .onChange(of: isEditing) { _, editing in
            if editing {
                focus = nil
            } else {
                selectedEntryIDs.removeAll()
            }
        }
        // The Edit button goes away with the last entry, so it can't be left on.
        .onChange(of: hasNoEntries) { _, isEmpty in
            if isEmpty { editMode = .inactive }
        }
    }

    private var entryForm: some View {
        LogEntryForm(
            draft: $draft,
            isOpen: isFormOpen,
            focus: $focus,
            recents: recentFoods,
            catalog: foodCatalog,
            dishes: dishes,
            savesByDefault: savesNewFoodsByDefault,
            todayTotal: todayCalories,
            dailyLimit: dailyLimit,
            notice: lastLogged,
            onAdd: addDraft,
            onLogRecent: logRecent,
            onPick: { food in
                focus = nil
                if case .dish(let dishID) = food.origin {
                    portionDish = dishes.first { $0.id == dishID }.flatMap { DishPortionSnapshot($0) }
                } else {
                    draft.fill(with: food)
                    setFormOpen(true)
                }
            },
            onShowAllFoods: {
                focus = nil
                showingAllFoods = true
            },
            onClear: {
                draft = FoodEntryDraft()
                focus = nil
                setFormOpen(false)
            },
            onUndo: undoLastLog
        )
    }

    @ViewBuilder
    private var daySections: some View {
        Section {
            if todayEntries.isEmpty, !hasWater(on: .now) {
                Text("Nothing logged today.")
                    .foregroundStyle(.secondary)
                    .pasaRowBackground()
            }

            ForEach(todayEntries) { entry in
                entryRow(entry)
            }

            waterRow(on: .now, title: "Today")
        } header: {
            dayHeader("Today", total: todayCalories, hasEntries: !todayEntries.isEmpty)
        }

        Section {
#if os(iOS)
            if yesterdayEntries.isEmpty, !hasWater(on: yesterdayDate) {
                Text("Nothing logged yesterday.")
                    .foregroundStyle(.secondary)
                    .pasaRowBackground()
            } else {
                ForEach(yesterdayEntries) { entry in
                    entryRow(entry)
                }
            }

            waterRow(on: yesterdayDate, title: "Yesterday")

            if #unavailable(iOS 26.0) {
                Button {
                    openHealthDietaryHistory()
                } label: {
                    Label("Open in Health", systemImage: "heart.text.square")
                }
                .buttonStyle(.automatic)
                .pasaRowBackground()
            }
#else
            Text("Previous days are available in the Health app on iPhone.")
                .foregroundStyle(.secondary)
                .pasaRowBackground()
#endif
        } header: {
            dayHeader("Yesterday", total: yesterdayCalories, hasEntries: !yesterdayEntries.isEmpty)
        }
    }

    /// Shown below the form when neither Today nor Yesterday has an entry.
    private var emptyStateSection: some View {
        Section {
            ContentUnavailableView {
                Label {
                    Text("No Meals Yet")
                } icon: {
                    PasaMark()
                        .frame(height: markHeight)
                }
            } description: {
                Text(useHealthSync
                     ? "Meals you log today and yesterday show up here. Earlier days are in the Health app."
                     : "Meals you log today and yesterday show up here.")
            } actions: {
#if os(iOS)
                if useHealthSync, #unavailable(iOS 26.0) {
                    Button("Open in Health", action: openHealthDietaryHistory)
                }
#endif
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    /// A section header with the day's total on the right. Reads as "Today, 1,240 cal".
    private func dayHeader(_ title: String, total: Double, hasEntries: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            if hasEntries {
                Text("\(Int(total).formatted()) cal")
                    .fontDesign(.rounded)
                    .monospacedDigit()
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }

    /// Edit mode is for meals, so the row steps aside there like the form does.
    @ViewBuilder
    private func waterRow(on day: Date, title: String) -> some View {
        if !isEditing, hasWater(on: day) {
            WaterDayRow(
                entries: waterEntries,
                day: day,
                title: title,
                units: BodyUnits.resolve(storedUnits),
                onEdit: onEditWater,
                onDelete: onDeleteWater
            )
        }
    }

    @ViewBuilder
    private func entryRow(_ entry: FoodEntry) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(entry.foodName)
                Text(entry.amountDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(Int(entry.calories).formatted()) cal")
                    .fontDesign(.rounded)
                    .monospacedDigit()
                HStack(spacing: 3) {
                    if entry.isFromAppleHealth {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.pasaAbove)
                            .accessibilityHidden(true)
                    }
                    Text(entry.consumedAt, format: .dateTime.hour().minute())
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(entry.isFromAppleHealth ? "From Apple Health" : "")
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if !entry.isFromAppleHealth {
                Button {
                    onLogAgain(entry)
                } label: {
                    Label("Log Again", systemImage: "plus.circle")
                }
                .tint(.pasaDaily)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                deleteSingleEntry(entry)
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                beginEditing(entry)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.pasaWeekly)
        }
        .tag(entry.id)
        .pasaRowBackground()
    }

    private func setFormOpen(_ open: Bool) {
        guard isFormOpen != open else { return }
        withAnimation { isFormOpen = open }
    }

    private func refreshRecents() {
        recentFoods = FoodSuggestionService.recents(from: entries, now: .now)
    }

    private func addDraft() {
        guard let payload = draft.payload(now: .now, savesByDefault: savesNewFoodsByDefault) else { return }
        record(payload)
        clearForm()
    }

    private func logDish(_ payload: AddFoodEntryPayload) {
        record(payload)
        clearForm()
    }

    private func clearForm() {
        draft = FoodEntryDraft()
        focus = nil
        setFormOpen(false)
    }

    private func logRecent(_ food: FoodSuggestion) {
        record(food.payload(consumedAt: .now, saveToCatalog: savesNewFoodsByDefault))
    }

    private func record(_ payload: AddFoodEntryPayload) {
        let id = onLog(payload)
        withAnimation {
            lastLogged = LoggedEntryNotice(entryID: id, name: payload.foodName, calories: payload.calories)
        }
        AccessibilityNotification.Announcement("Logged \(payload.foodName), \(Int(payload.calories)) calories").post()
    }

    private func undoLastLog() {
        guard let notice = lastLogged else { return }
        onUndoLog(notice.entryID)
        withAnimation { lastLogged = nil }
        AccessibilityNotification.Announcement("Removed \(notice.name)").post()
    }

    private func applyAllFoodsChoice() {
        guard let choice = allFoodsChoice else { return }
        allFoodsChoice = nil

        switch choice {
        case .dish(let dish):
            portionDish = dish
        case .food(let food):
            draft.fill(with: food)
            setFormOpen(true)
        case .newFood(let name):
            draft.name = name
            draft.amount = ""
            draft.caloriesText = ""
            setFormOpen(true)
            focus = .amount
        }
    }

    private func openHealthDietaryHistory() {
        openNextDietaryURL(from: dietaryHistoryURLs)
    }

    private func beginEditing(_ entry: FoodEntry) {
        entryBeingEdited = entry
    }

    private func openNextDietaryURL(from candidates: [URL]) {
        guard let next = candidates.first else { return }
        let remaining = Array(candidates.dropFirst())

        openURL(next) { accepted in
            if !accepted {
                openNextDietaryURL(from: remaining)
            }
        }
    }

    private func deleteSingleEntry(_ entry: FoodEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        onDeleteEntries(IndexSet(integer: index))
    }

    private func deleteSelectedEntries() {
        let mappedOffsets = IndexSet(
            entries.enumerated().compactMap { selectedEntryIDs.contains($0.element.id) ? $0.offset : nil }
        )
        guard !mappedOffsets.isEmpty else { return }

        onDeleteEntries(mappedOffsets)
        selectedEntryIDs.removeAll()
    }
}

struct EditableFoodEntryValues {
    let foodName: String
    let amountDescription: String
    let calories: Double
    let consumedAt: Date
}

// MARK: - Previews

#if DEBUG
private enum LogPreviewData {
    static func entry(_ name: String, _ amount: String, _ calories: Double, hour: Int, minute: Int = 0, daysAgo: Int = 0, fromHealth: Bool = false) -> FoodEntry {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        let consumedAt = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        let id = UUID()
        return FoodEntry(
            id: id,
            foodName: name,
            amountDescription: amount,
            calories: calories,
            consumedAt: consumedAt,
            source: fromHealth ? FoodEntrySource.healthKit : FoodEntrySource.manual,
            healthKitSampleIdentifier: fromHealth ? id.uuidString : nil
        )
    }

    static let today = [
        entry("Pandesal", "1 piece", 240, hour: 7, minute: 15),
        entry("Health Entry", "Imported", 230, hour: 10, minute: 5, fromHealth: true),
        entry("Chicken adobo", "1 cup", 410, hour: 12, minute: 30)
    ]

    static let catalog = [
        FoodCatalogItem(name: "Pandesal", defaultAmountDescription: "1 piece", caloriesPerDefaultAmount: 240, isUserAdded: true),
        FoodCatalogItem(name: "Turon", defaultAmountDescription: "2 pieces", caloriesPerDefaultAmount: 380)
    ]

    static let yesterday = [
        entry("Champorado", "1 bowl", 320, hour: 7, minute: 40, daysAgo: 1),
        entry("Turon", "2 pieces", 380, hour: 15, minute: 30, daysAgo: 1)
    ]
}

private func logPreview(_ entries: [FoodEntry], useHealthSync: Bool, dailyLimit: Double? = 2_000) -> some View {
    NavigationStack {
        LogEntriesView(
            entries: entries,
            useHealthSync: useHealthSync,
            foodCatalog: LogPreviewData.catalog,
            savesNewFoodsByDefault: true,
            dailyLimit: dailyLimit,
            onLog: { _ in UUID() },
            onUndoLog: { _ in },
            onDeleteEntries: { _ in },
            onEditEntry: { _, _ in },
            onLogAgain: { _ in }
        )
    }
}

#Preview("Today and Yesterday") {
    logPreview(LogPreviewData.today + LogPreviewData.yesterday, useHealthSync: true)
}

#Preview("Both empty") {
    logPreview([], useHealthSync: false)
}

#Preview("Both empty, Health sync on") {
    logPreview([], useHealthSync: true)
}

#Preview("Today empty") {
    logPreview(LogPreviewData.yesterday, useHealthSync: true)
}

#Preview("Yesterday empty") {
    logPreview(LogPreviewData.today, useHealthSync: true)
}
#endif
