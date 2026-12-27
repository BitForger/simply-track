import SwiftUI

/// The Add Entry sheet, and the Edit Entry sheet when it's made with `init(editing:)`.
struct FoodEntrySheet: View {
    private enum AllFoodsChoice {
        case food(FoodSuggestion)
        case newFood(String)
        case dish(DishPortionSnapshot)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let isEditing: Bool
    let foodCatalog: [FoodCatalogItem]
    /// Empty when editing, which can't turn an entry into a dish.
    let dishes: [Dish]
    // Plain lets, so the footer stays current when a recent is logged with its plus button.
    let todayTotal: Double
    let dailyLimit: Double?
    let onSave: (AddFoodEntryPayload) -> Void
    let onQuickLog: (AddFoodEntryPayload) -> UUID
    let onUndoQuickLog: (UUID) -> Void
    private let quickLogSavesToCatalog: Bool

    // State, so the rows don't reorder under the user's finger as they log.
    @State private var recentFoods: [FoodSuggestion]
    @State private var foodName = ""
    @State private var amountDescription = ""
    @State private var caloriesText = ""
    @State private var consumedAt = Date()
    @State private var saveToCatalog: Bool
    @State private var quickLogs = QuickLogSession()
    @State private var showingAllFoods = false
    @State private var allFoodsChoice: AllFoodsChoice?
    @State private var portionDish: DishPortionSnapshot?
    @State private var hasLoggedDish = false
    @State private var detent: PresentationDetent = .medium
    @FocusState private var focus: EntryFormField?

    init(
        foodCatalog: [FoodCatalogItem],
        recentFoods: [FoodSuggestion],
        initialSaveToCatalog: Bool,
        todayTotal: Double,
        dailyLimit: Double?,
        dishes: [Dish] = [],
        onSave: @escaping (AddFoodEntryPayload) -> Void,
        onQuickLog: @escaping (AddFoodEntryPayload) -> UUID,
        onUndoQuickLog: @escaping (UUID) -> Void
    ) {
        isEditing = false
        self.foodCatalog = foodCatalog
        self.dishes = dishes
        self.todayTotal = todayTotal
        self.dailyLimit = dailyLimit
        self.onSave = onSave
        self.onQuickLog = onQuickLog
        self.onUndoQuickLog = onUndoQuickLog
        quickLogSavesToCatalog = initialSaveToCatalog
        _recentFoods = State(initialValue: recentFoods)
        _saveToCatalog = State(initialValue: initialSaveToCatalog)
    }

    /// Edits an entry that's already logged. `todayTotal` must leave that entry out.
    init(
        editing entry: FoodEntry,
        foodCatalog: [FoodCatalogItem],
        recentFoods: [FoodSuggestion],
        todayTotal: Double,
        dailyLimit: Double?,
        onSave: @escaping (EditableFoodEntryValues) -> Void
    ) {
        isEditing = true
        self.foodCatalog = foodCatalog
        dishes = []
        self.todayTotal = todayTotal
        self.dailyLimit = dailyLimit
        self.onSave = { payload in
            onSave(
                EditableFoodEntryValues(
                    foodName: payload.foodName,
                    amountDescription: payload.amountDescription,
                    calories: payload.calories,
                    consumedAt: payload.consumedAt
                )
            )
        }
        // Editing has no Recent section, so nothing can be logged with one tap.
        onQuickLog = { _ in UUID() }
        onUndoQuickLog = { _ in }
        quickLogSavesToCatalog = false
        _recentFoods = State(initialValue: recentFoods)
        _foodName = State(initialValue: entry.foodName)
        _amountDescription = State(initialValue: entry.amountDescription)
        _caloriesText = State(initialValue: String(Int(entry.calories.rounded())))
        _consumedAt = State(initialValue: entry.consumedAt)
        _saveToCatalog = State(initialValue: false)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    formSection

                    if !isEditing && !recentFoods.isEmpty {
                        Section("Recent") {
                            ForEach(recentFoods) { food in
                                recentRow(food, proxy: proxy)
                            }
                        }
                        .pasaRowBackground()
                    }
                }
                .pasaListBackground()
                .contentMargins(.top, 8, for: .scrollContent)
                .scrollDismissesKeyboard(.interactively)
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
            }
            .sheet(item: $portionDish, onDismiss: closeAfterDish) { dish in
                DishPortionSheet(
                    dish: dish,
                    initialTime: consumedAt,
                    todayTotal: todayTotal,
                    dailyLimit: dailyLimit,
                    onLog: { payload in
                        onSave(payload)
                        hasLoggedDish = true
                    }
                )
                .tint(.accentColor)
            }
            .navigationTitle(isEditing ? "Edit Entry" : "Add Entry")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Entries logged with one tap stay logged, so leaving isn't cancelling.
                    Button(quickLogs.hasLogged ? "Done" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(!validation.isValid)
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onAppear {
            if dynamicTypeSize.isAccessibilitySize { detent = .large }
        }
        .onChange(of: focus) { _, field in
            if field != nil { detent = .large }
        }
    }

    private func recentRow(_ food: FoodSuggestion, proxy: ScrollViewProxy) -> some View {
        let log = quickLogs.logs[food.id]
        let calories = Int(food.calories).formatted()

        return HStack(spacing: 8) {
            Button {
                fill(with: food)
                focus = nil
                scrollToForm(proxy)
            } label: {
                VStack(alignment: .leading) {
                    Text(food.name)
                    if let log {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Logged at \(log.consumedAt.formatted(date: .omitted, time: .shortened))")
                        }
                        .font(.caption)
                        .foregroundStyle(Color.pasaDaily)
                    } else {
                        Text("\(food.amountDescription) · \(Text("\(calories) cal").fontDesign(.rounded))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(food.name), \(food.amountDescription), \(calories) calories")
            .accessibilityValue(log.map { "Logged at \($0.consumedAt.formatted(date: .omitted, time: .shortened))" } ?? "")
            .accessibilityHint("Fills in the form.")

            // Borderless keeps this tap separate from the row's.
            if log == nil {
                Button {
                    quickLog(food)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.pasaDaily)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .fixedSize()
                .accessibilityLabel("Log \(food.name)")
            } else {
                Button {
                    undo(food)
                } label: {
                    Text("Undo")
                        .font(.subheadline)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .fixedSize()
                .accessibilityLabel("Undo \(food.name)")
            }
        }
    }

    private var formSection: some View {
        Section {
            EntryNameRow(
                name: $foodName,
                focus: $focus,
                showsClear: hasFoodText,
                hasCatalog: !foodCatalog.isEmpty || !dishes.isEmpty,
                onClear: clearFood,
                onShowAllFoods: {
                    focus = nil
                    showingAllFoods = true
                }
            )
            ForEach(suggestions) { food in
                Button {
                    pick(food)
                } label: {
                    FoodRow(name: food.name, amount: food.amountDescription, calories: food.calories)
                }
                .foregroundStyle(.primary)
            }
            EntryAmountCaloriesRow(amount: $amountDescription, caloriesText: $caloriesText, focus: $focus)
            if let message = validation.caloriesMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.pasaAbove)
            }
            if !isEditing && isNewFood {
                Toggle("Save to Your Foods", isOn: $saveToCatalog)
            }
            DatePicker("Time", selection: $consumedAt)
        } footer: {
            EntryFormFooter(
                validation: validation,
                consumedAt: consumedAt,
                todayTotal: todayTotal,
                dailyLimit: dailyLimit
            )
        }
        .id("form")
        .pasaRowBackground()
    }

    private var suggestions: [FoodSuggestion] {
        guard focus == .name else { return [] }
        return FoodSuggestionService.inlineMatches(
            query: foodName,
            recents: recentFoods,
            catalog: foodCatalog,
            dishes: dishes,
            amount: amountDescription,
            calories: validation.parsedCalories
        )
    }

    private var hasFoodText: Bool {
        !foodName.isEmpty || !amountDescription.isEmpty || !caloriesText.isEmpty
    }

    private var isNewFood: Bool {
        FoodSuggestionService.isNewFood(foodName, catalog: foodCatalog, dishes: dishes)
    }

    private var trimmedName: String {
        foodName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validation: FoodEntryFormValidation {
        FoodEntryFormValidation(name: foodName, amount: amountDescription, caloriesText: caloriesText, allowsBlankHint: isEditing)
    }

    private func fill(with food: FoodSuggestion) {
        foodName = food.name
        amountDescription = food.amountDescription
        caloriesText = food.caloriesText
        focus = nil
    }

    /// A dish asks for a portion; anything else fills the form.
    private func pick(_ food: FoodSuggestion) {
        if case .dish(let dishID) = food.origin {
            focus = nil
            portionDish = dishes.first { $0.id == dishID }.flatMap { DishPortionSnapshot($0) }
        } else {
            fill(with: food)
        }
    }

    /// A logged dish finishes the sheet, as Save does.
    private func closeAfterDish() {
        if hasLoggedDish { dismiss() }
    }

    private func clearFood() {
        foodName = ""
        amountDescription = ""
        caloriesText = ""
    }

    private func scrollToForm(_ proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo("form", anchor: .top) }
    }

    private func applyAllFoodsChoice() {
        guard let choice = allFoodsChoice else { return }
        allFoodsChoice = nil

        switch choice {
        case .dish(let dish):
            portionDish = dish
        case .food(let food):
            fill(with: food)
        case .newFood(let name):
            foodName = name
            amountDescription = ""
            caloriesText = ""
            focus = .amount
        }
    }

    private func quickLog(_ food: FoodSuggestion) {
        let entryID = onQuickLog(food.payload(consumedAt: consumedAt, saveToCatalog: quickLogSavesToCatalog))
        quickLogs.record(food.id, entryID: entryID, consumedAt: consumedAt)
        AccessibilityNotification.Announcement("Logged \(food.name), \(Int(food.calories)) calories").post()
    }

    private func undo(_ food: FoodSuggestion) {
        guard let entryID = quickLogs.undo(food.id) else { return }
        onUndoQuickLog(entryID)
        AccessibilityNotification.Announcement("Removed \(food.name)").post()
    }

    private func save() {
        guard let calories = validation.validCalories else { return }
        onSave(
            AddFoodEntryPayload(
                foodName: trimmedName,
                amountDescription: amountDescription.trimmingCharacters(in: .whitespacesAndNewlines),
                calories: calories,
                consumedAt: consumedAt,
                saveToCatalog: saveToCatalog
            )
        )
        dismiss()
    }
}

#if DEBUG
private enum AddSheetPreviewData {
    static let recents = [
        FoodSuggestion(name: "Pandesal", amountDescription: "1 piece", calories: 240, origin: .recent),
        FoodSuggestion(name: "Chicken adobo", amountDescription: "1 cup", calories: 410, origin: .recent)
    ]

    static let catalog = [
        FoodCatalogItem(name: "Pandesal", defaultAmountDescription: "1 piece", caloriesPerDefaultAmount: 240, isUserAdded: true),
        FoodCatalogItem(name: "Turon", defaultAmountDescription: "2 pieces", caloriesPerDefaultAmount: 380)
    ]
}

private func addSheetPreview(recents: [FoodSuggestion], catalog: [FoodCatalogItem]) -> some View {
    Color.clear.sheet(isPresented: .constant(true)) {
        FoodEntrySheet(
            foodCatalog: catalog,
            recentFoods: recents,
            initialSaveToCatalog: true,
            todayTotal: 650,
            dailyLimit: 2_000,
            onSave: { _ in },
            onQuickLog: { _ in UUID() },
            onUndoQuickLog: { _ in }
        )
    }
}

#Preview("Recents and catalog") {
    addSheetPreview(recents: AddSheetPreviewData.recents, catalog: AddSheetPreviewData.catalog)
}

#Preview("Editing") {
    Color.clear.sheet(isPresented: .constant(true)) {
        FoodEntrySheet(
            editing: FoodEntry(foodName: "Turon", amountDescription: "2 pieces", calories: 380, consumedAt: .now),
            foodCatalog: AddSheetPreviewData.catalog,
            recentFoods: AddSheetPreviewData.recents,
            todayTotal: 650,
            dailyLimit: 2_000,
            onSave: { _ in }
        )
    }
}

#Preview("No recents or catalog") {
    addSheetPreview(recents: [], catalog: [])
}
#endif
