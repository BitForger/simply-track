import SwiftUI

struct FoodEntrySheet: View {
    enum Mode {
        case add(Adding)
        case edit(EditableFoodEntryValues, onSave: (EditableFoodEntryValues) -> Void)
    }

    struct Adding {
        var dishes: [Dish] = []
        let savesToCatalog: Bool
        let onSave: (AddFoodEntryPayload) -> Void
        let onQuickLog: (AddFoodEntryPayload) -> UUID
        let onUndoQuickLog: (UUID) -> Void
    }

    private enum AllFoodsChoice {
        case food(FoodSuggestion)
        case newFood(String)
        case dish(DishPortionSnapshot)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let mode: Mode
    let foodCatalog: [any SavedFood]
    let todayTotal: Double
    let dailyLimit: Double?

    @State private var recentFoods: [FoodSuggestion]
    @State private var foodName: String
    @State private var amountDescription: String
    @State private var caloriesText: String
    @State private var consumedAt: Date
    @State private var saveToCatalog: Bool
    @State private var quickLogs = QuickLogSession()
    @State private var showingAllFoods = false
    @State private var allFoodsChoice: AllFoodsChoice?
    @State private var portionDish: DishPortionSnapshot?
    @State private var hasLoggedDish = false
    @State private var detent: PresentationDetent = .medium
    @FocusState private var focus: EntryFormField?

    init(
        mode: Mode,
        foodCatalog: [any SavedFood],
        recentFoods: [FoodSuggestion],
        todayTotal: Double,
        dailyLimit: Double?
    ) {
        self.mode = mode
        self.foodCatalog = foodCatalog
        self.todayTotal = todayTotal
        self.dailyLimit = dailyLimit
        _recentFoods = State(initialValue: recentFoods)

        switch mode {
        case .add(let adding):
            _foodName = State(initialValue: "")
            _amountDescription = State(initialValue: "")
            _caloriesText = State(initialValue: "")
            _consumedAt = State(initialValue: .now)
            _saveToCatalog = State(initialValue: adding.savesToCatalog)
        case .edit(let entry, _):
            _foodName = State(initialValue: entry.foodName)
            _amountDescription = State(initialValue: entry.amountDescription)
            _caloriesText = State(initialValue: String(Int(entry.calories.rounded())))
            _consumedAt = State(initialValue: entry.consumedAt)
            _saveToCatalog = State(initialValue: false)
        }
    }

    private var adding: Adding? {
        if case .add(let adding) = mode { adding } else { nil }
    }

    private var dishes: [Dish] { adding?.dishes ?? [] }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    formSection

                    if let adding, !recentFoods.isEmpty {
                        Section("Recent") {
                            ForEach(recentFoods) { food in
                                recentRow(food, adding: adding, proxy: proxy)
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
                        adding?.onSave(payload)
                        hasLoggedDish = true
                    }
                )
                .tint(.accentColor)
            }
            .navigationTitle(adding == nil ? "Edit Entry" : "Add Entry")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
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

    private func recentRow(_ food: FoodSuggestion, adding: Adding, proxy: ScrollViewProxy) -> some View {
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

            if log == nil {
                Button {
                    quickLog(food, adding)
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
                    undo(food, adding)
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
            if adding != nil && isNewFood {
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
        FoodEntryFormValidation(name: foodName, amount: amountDescription, caloriesText: caloriesText, allowsBlankHint: adding == nil)
    }

    private func fill(with food: FoodSuggestion) {
        foodName = food.name
        amountDescription = food.amountDescription
        caloriesText = food.caloriesText
        focus = nil
    }

    private func pick(_ food: FoodSuggestion) {
        if case .dish(let dishID) = food.origin {
            focus = nil
            portionDish = dishes.first { $0.id == dishID }.flatMap { DishPortionSnapshot($0) }
        } else {
            fill(with: food)
        }
    }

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

    private func quickLog(_ food: FoodSuggestion, _ adding: Adding) {
        let entryID = adding.onQuickLog(food.payload(consumedAt: consumedAt, saveToCatalog: adding.savesToCatalog))
        quickLogs.record(food.id, entryID: entryID, consumedAt: consumedAt)
        AccessibilityNotification.Announcement("Logged \(food.name), \(Int(food.calories)) calories").post()
    }

    private func undo(_ food: FoodSuggestion, _ adding: Adding) {
        guard let entryID = quickLogs.undo(food.id) else { return }
        adding.onUndoQuickLog(entryID)
        AccessibilityNotification.Announcement("Removed \(food.name)").post()
    }

    private func save() {
        guard let calories = validation.validCalories else { return }
        let amount = amountDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        switch mode {
        case .add(let adding):
            adding.onSave(
                AddFoodEntryPayload(
                    foodName: trimmedName,
                    amountDescription: amount,
                    calories: calories,
                    consumedAt: consumedAt,
                    saveToCatalog: saveToCatalog
                )
            )
        case .edit(_, let onSave):
            onSave(
                EditableFoodEntryValues(
                    foodName: trimmedName,
                    amountDescription: amount,
                    calories: calories,
                    consumedAt: consumedAt
                )
            )
        }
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

private func addSheetPreview(recents: [FoodSuggestion], catalog: [any SavedFood]) -> some View {
    Color.clear.sheet(isPresented: .constant(true)) {
        FoodEntrySheet(
            mode: .add(.init(
                savesToCatalog: true,
                onSave: { _ in },
                onQuickLog: { _ in UUID() },
                onUndoQuickLog: { _ in }
            )),
            foodCatalog: catalog,
            recentFoods: recents,
            todayTotal: 650,
            dailyLimit: 2_000
        )
    }
}

#Preview("Recents and catalog") {
    addSheetPreview(recents: AddSheetPreviewData.recents, catalog: AddSheetPreviewData.catalog)
}

#Preview("Editing") {
    Color.clear.sheet(isPresented: .constant(true)) {
        FoodEntrySheet(
            mode: .edit(
                EditableFoodEntryValues(foodName: "Turon", amountDescription: "2 pieces", calories: 380, consumedAt: .now),
                onSave: { _ in }
            ),
            foodCatalog: AddSheetPreviewData.catalog,
            recentFoods: AddSheetPreviewData.recents,
            todayTotal: 650,
            dailyLimit: 2_000
        )
    }
}

#Preview("No recents or catalog") {
    addSheetPreview(recents: [], catalog: [])
}
#endif
