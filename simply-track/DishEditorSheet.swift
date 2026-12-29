import SwiftData
import SwiftUI

struct DishEditorSheet: View {
    private enum AllFoodsChoice {
        case food(FoodSuggestion)
        case newFood(String)
    }

    private enum Failure {
        case save, delete

        var title: String { self == .save ? "Couldn't Save Dish" : "Couldn't Delete Dish" }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var editing: Dish?
    let foodCatalog: [any SavedFood]
    var onDeleted: () -> Void

    @State private var draft: DishDraft
    @State private var original: DishDraft
    @State private var isUnreadable: Bool
    @State private var editingIngredient: DishIngredient?
    @State private var showingAllFoods = false
    @State private var allFoodsChoice: AllFoodsChoice?
    @State private var confirmingDiscard = false
    @State private var confirmingDelete = false
    @State private var failure: Failure?
    @State private var follower = DishAddButtonFollower()
    @FocusState private var focus: EntryFormField?

    init(editing: Dish? = nil, foodCatalog: [any SavedFood], onDeleted: @escaping () -> Void = {}) {
        self.editing = editing
        self.foodCatalog = foodCatalog
        self.onDeleted = onDeleted

        let stored = editing.flatMap { $0.modelContext == nil ? nil : $0 }
        let loaded = stored.flatMap { DishDraft(dish: $0) }
        _draft = State(initialValue: loaded ?? DishDraft())
        _original = State(initialValue: loaded ?? DishDraft())
        _isUnreadable = State(initialValue: stored != nil && loaded == nil)
    }

    private var isChanged: Bool { draft.isChanged(from: original) }

    private var addForm: DishAddButtonFollower.Form {
        .init(focus: focus, ingredientCount: draft.ingredients.count, entry: draft.entry)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    if isUnreadable {
                        unreadableSection
                    } else {
                        nameSection
                        ingredientsSection
                        recipeSection
                    }
                    if editing != nil {
                        deleteSection
                    }
                }
                .pasaListBackground()
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: addForm) { old, new in
                    if follower.scrolls(afterFormChangeFrom: old, to: new) { showAddButton(proxy) }
                }
                .onScrollGeometryChange(for: DishAddButtonFollower.Layout.self) { scroll in
                    DishAddButtonFollower.Layout(
                        visibleHeight: scroll.containerSize.height - scroll.contentInsets.top - scroll.contentInsets.bottom,
                        contentHeight: scroll.contentSize.height
                    )
                } action: { old, new in
                    if follower.scrolls(afterLayoutChangeFrom: old, to: new) { showAddButton(proxy) }
                }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting { follower.userScrolled() }
                }
            }
            .navigationTitle(editing == nil ? "New Dish" : "Edit Dish")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if isChanged {
                            confirmingDiscard = true
                        } else {
                            dismiss()
                        }
                    }
                    .confirmationDialog("Discard Changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Discard Changes", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                if !isUnreadable {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save)
                            .disabled(draft.saveMessage != nil)
                    }
                }
            }
            .sheet(item: $editingIngredient) { ingredient in
                DishIngredientForm(ingredient: ingredient) { draft.replace($0) }
                    .tint(.accentColor)
            }
            .sheet(isPresented: $showingAllFoods, onDismiss: applyAllFoodsChoice) {
                AllFoodsSheet(
                    catalog: foodCatalog,
                    onPick: { allFoodsChoice = .food(FoodSuggestionService.suggestion(for: $0, origin: .suggested)) },
                    onNewFood: { allFoodsChoice = .newFood($0) }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .tint(.accentColor)
            }
            .alert(
                failure?.title ?? "",
                isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Please try again.")
            }
        }
        .interactiveDismissDisabled(isChanged)
        .presentationDragIndicator(.visible)
    }

    private var nameSection: some View {
        Section {
            TextField("Name", text: $draft.name)
            DishStepperRow(
                title: "Makes",
                valueText: DishCalculator.servingsText(Double(draft.servings)),
                value: $draft.servings,
                range: DishDraft.servingsRange,
                step: 1
            )
        }
        .pasaRowBackground()
    }

    private var ingredientsSection: some View {
        Section {
            ForEach(draft.ingredients) { ingredient in
                Button {
                    focus = nil
                    editingIngredient = ingredient
                } label: {
                    ingredientRow(ingredient)
                }
                .foregroundStyle(.primary)
                .accessibilityHint("Edits the ingredient.")
            }
            .onDelete { draft.ingredients.remove(atOffsets: $0) }

            DishIngredientAddRows(
                entry: $draft.entry,
                focus: $focus,
                catalog: foodCatalog,
                onShowAllFoods: {
                    focus = nil
                    showingAllFoods = true
                },
                onAdd: addIngredient
            )
        } header: {
            HStack {
                Text("Ingredients")
                Spacer()
                if !draft.ingredients.isEmpty {
                    Text(DishCalorieText.total(draft.totalCalories))
                        .fontDesign(.rounded)
                        .monospacedDigit()
                        .textCase(nil)
                        .accessibilityLabel("\(DishCalorieText.total(draft.totalCalories)) in all")
                }
            }
        } footer: {
            ingredientsFooter
        }
        .pasaRowBackground()
    }

    private func ingredientRow(_ ingredient: DishIngredient) -> some View {
        let amount = DishCalculator.amountText(for: ingredient)
        return HStack {
            VStack(alignment: .leading) {
                Text(ingredient.name)
                if !amount.isEmpty {
                    Text(amount)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(DishCalorieText.total(ingredient.totalCalories))
                .fontDesign(.rounded)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 30)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var ingredientsFooter: some View {
        let perServing = draft.caloriesPerServing
        let message = draft.saveMessage
        if perServing != nil || message != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let perServing {
                    Text("\(DishCalorieText.total(perServing)) a serving")
                        .font(.headline)
                        .fontDesign(.rounded)
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText(value: perServing))
                        .animation(.default, value: perServing)
                }
                if let message {
                    Text(message)
                }
            }
        }
    }

    private var recipeSection: some View {
        Section("Recipe (Optional)") {
            TextField("One step on each line", text: $draft.recipeText, axis: .vertical)
                .lineLimit(4...)
                .accessibilityLabel("Recipe")
        }
        .pasaRowBackground()
    }

    private var unreadableSection: some View {
        Section {
            Text("This version of Pasa can't read this dish's ingredients, so it can't be changed. Updating Pasa may help.")
        }
        .pasaRowBackground()
    }

    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                focus = nil
                confirmingDelete = true
            } label: {
                Text("Delete Dish")
                    .foregroundStyle(Color.pasaAbove)
                    .frame(maxWidth: .infinity)
            }
            .confirmationDialog("Delete Dish?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete Dish", role: .destructive, action: delete)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Meals you logged stay in your log.")
            }
        }
        .pasaRowBackground()
    }

    private func showAddButton(_ proxy: ScrollViewProxy) {
        guard !dynamicTypeSize.isAccessibilitySize else { return }
        withAnimation { proxy.scrollTo(DishIngredientAddRows.actionRowID, anchor: .bottom) }
    }

    private func addIngredient() {
        guard draft.addEntry() else { return }
        AccessibilityNotification.Announcement("Added \(draft.ingredients.last?.name ?? "ingredient")").post()
        focus = .name
    }

    private func applyAllFoodsChoice() {
        guard let choice = allFoodsChoice else { return }
        allFoodsChoice = nil

        switch choice {
        case .food(let food):
            draft.entry.fill(with: food)
        case .newFood(let name):
            draft.entry = IngredientDraft()
            draft.entry.name = name
            focus = .amount
        }
    }

    private func save() {
        guard draft.saveMessage == nil else { return }
        do {
            try draft.save(to: editing, in: modelContext)
            dismiss()
        } catch {
            failure = .save
        }
    }

    private func delete() {
        guard let editing else { return }
        do {
            try modelContext.deleteAndSave(editing)
            onDeleted()
            dismiss()
        } catch {
            failure = .delete
        }
    }
}

#if DEBUG
@MainActor
private func dishEditorPreview(_ dish: Dish?) -> some View {
    let schema = Schema(SimplyTrackSchemaV11.models)
    let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [configuration])
    if let dish { container.mainContext.insert(dish) }

    return Color.clear.sheet(isPresented: .constant(true)) {
        DishEditorSheet(
            editing: dish,
            foodCatalog: [
                FoodCatalogItem(name: "Cooked Rice", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 206)
            ]
        )
        .tint(.accentColor)
    }
    .modelContainer(container)
}

#Preview("New") {
    dishEditorPreview(nil)
}

#Preview("Editing") {
    let ingredients = [
        DishIngredient(name: "Chicken Thighs", amountDescription: "1 kg", calories: 1_900),
        DishIngredient(name: "Cooking Oil", amountDescription: "1 tbsp", calories: 120, quantity: 2),
        DishIngredient(name: "Water", amountDescription: "", calories: 0)
    ]
    return dishEditorPreview(
        Dish(
            name: "Chicken Adobo",
            servings: 6,
            ingredientsData: (try? DishIngredients.encode(ingredients)) ?? Data(),
            recipeText: "Brown the chicken.\nSimmer for 40 minutes."
        )
    )
}

#Preview("Unreadable") {
    dishEditorPreview(Dish(name: "From the Future", servings: 2, ingredientsData: Data()))
}
#endif
