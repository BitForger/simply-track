import SwiftUI

struct AddFoodEntrySheet: View {
    private enum Field {
        case name, amount, calories
    }

    private enum AllFoodsChoice {
        case food(FoodSuggestion)
        case newFood(String)
    }

    @Environment(\.dismiss) private var dismiss

    let foodCatalog: [FoodCatalogItem]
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
    @FocusState private var focus: Field?

    init(
        foodCatalog: [FoodCatalogItem],
        recentFoods: [FoodSuggestion],
        initialSaveToCatalog: Bool,
        todayTotal: Double,
        dailyLimit: Double?,
        onSave: @escaping (AddFoodEntryPayload) -> Void,
        onQuickLog: @escaping (AddFoodEntryPayload) -> UUID,
        onUndoQuickLog: @escaping (UUID) -> Void
    ) {
        self.foodCatalog = foodCatalog
        self.todayTotal = todayTotal
        self.dailyLimit = dailyLimit
        self.onSave = onSave
        self.onQuickLog = onQuickLog
        self.onUndoQuickLog = onUndoQuickLog
        quickLogSavesToCatalog = initialSaveToCatalog
        _recentFoods = State(initialValue: recentFoods)
        _saveToCatalog = State(initialValue: initialSaveToCatalog)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    Section {
                        DatePicker("Time", selection: $consumedAt)
                    }
                    .pasaRowBackground()

                    if !recentFoods.isEmpty {
                        Section("Recent") {
                            ForEach(recentFoods) { food in
                                recentRow(food, proxy: proxy)
                            }
                        }
                        .pasaRowBackground()
                    }

                    if !foodCatalog.isEmpty {
                        Section {
                            allFoodsRow
                        }
                        .pasaRowBackground()
                    }

                    detailsSection
                }
                .pasaListBackground()
                .onChange(of: suggestions.isEmpty) { _, isEmpty in
                    guard !isEmpty else { return }
                    withAnimation { proxy.scrollTo("name", anchor: .top) }
                }
                .sheet(isPresented: $showingAllFoods, onDismiss: { applyAllFoodsChoice(proxy: proxy) }) {
                    AllFoodsSheet(
                        catalog: foodCatalog,
                        onPick: { allFoodsChoice = .food(FoodSuggestionService.suggestion(for: $0, origin: .suggested)) },
                        onNewFood: { allFoodsChoice = .newFood($0) }
                    )
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .tint(.accentColor)
                }
            }
            .navigationTitle("Add Entry")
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
    }

    private func recentRow(_ food: FoodSuggestion, proxy: ScrollViewProxy) -> some View {
        let log = quickLogs.logs[food.id]
        let calories = Int(food.calories).formatted()

        return HStack(spacing: 8) {
            Button {
                fill(with: food)
                scrollToDetails(proxy)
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

    private var allFoodsRow: some View {
        Button {
            focus = nil
            showingAllFoods = true
        } label: {
            LabeledContent {
                Text("\(foodCatalog.count)")
            } label: {
                Label("All Foods", systemImage: "magnifyingglass")
            }
        }
        .accessibilityLabel("All Foods, \(foodCatalog.count) foods")
    }

    private var detailsSection: some View {
        Section {
            TextField("Food name", text: $foodName)
                .focused($focus, equals: .name)
                .id("name")
            ForEach(suggestions) { food in
                Button {
                    fill(with: food)
                } label: {
                    FoodRow(name: food.name, amount: food.amountDescription, calories: food.calories)
                }
                .foregroundStyle(.primary)
            }
            TextField("Amount", text: $amountDescription)
                .focused($focus, equals: .amount)
            TextField("Calories", text: $caloriesText)
#if os(iOS)
                .keyboardType(.decimalPad)
#endif
                .focused($focus, equals: .calories)
            if let message = validation.caloriesMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.pasaAbove)
            }
            if isNewFood {
                Toggle("Save to Your Foods", isOn: $saveToCatalog)
            }
        } header: {
            Text("Details")
        } footer: {
            EntryFormFooter(
                validation: validation,
                consumedAt: consumedAt,
                todayTotal: todayTotal,
                dailyLimit: dailyLimit
            )
        }
        .id("details")
        .pasaRowBackground()
    }

    private var suggestions: [FoodSuggestion] {
        guard focus == .name else { return [] }
        return FoodSuggestionService.inlineMatches(
            query: foodName,
            recents: recentFoods,
            catalog: foodCatalog,
            amount: amountDescription,
            calories: validation.parsedCalories
        )
    }

    private var isNewFood: Bool {
        FoodSuggestionService.isNewFood(foodName, catalog: foodCatalog)
    }

    private var trimmedName: String {
        foodName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validation: FoodEntryFormValidation {
        FoodEntryFormValidation(name: foodName, amount: amountDescription, caloriesText: caloriesText)
    }

    private func fill(with food: FoodSuggestion) {
        foodName = food.name
        amountDescription = food.amountDescription
        caloriesText = food.caloriesText
        focus = nil
    }

    private func scrollToDetails(_ proxy: ScrollViewProxy) {
        withAnimation { proxy.scrollTo("details", anchor: .top) }
    }

    private func applyAllFoodsChoice(proxy: ScrollViewProxy) {
        guard let choice = allFoodsChoice else { return }
        allFoodsChoice = nil

        switch choice {
        case .food(let food):
            fill(with: food)
        case .newFood(let name):
            foodName = name
            amountDescription = ""
            caloriesText = ""
            focus = .amount
        }
        // SwiftUI drops a scroll requested while the sheet is closing and the keyboard is coming up.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            scrollToDetails(proxy)
        }
    }

    private func quickLog(_ food: FoodSuggestion) {
        let entryID = onQuickLog(
            AddFoodEntryPayload(
                foodName: food.name,
                amountDescription: food.amountDescription,
                calories: food.calories,
                consumedAt: consumedAt,
                saveToCatalog: quickLogSavesToCatalog
            )
        )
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
