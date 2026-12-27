import SwiftData
import SwiftUI

extension ModelContext {
    /// Deletes and saves. A failed save puts the model back.
    func deleteAndSave(_ model: some PersistentModel) throws {
        // Saved first, so the rollback can only take back the delete.
        try save()
        delete(model)
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}

/// A dish's page: what a serving comes to, a Log button, the ingredients and the recipe.
struct DishDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // Queried here: a pushed page doesn't reliably hear of changes to what its parent passed in.
    @Query private var matches: [Dish]
    @Query private var entries: [FoodEntry]
    @ScaledMetric(relativeTo: .body) private var stepNumberSize: CGFloat = 28

    let foodCatalog: [FoodCatalogItem]
    let dailyLimit: Double?
    let onLog: (AddFoodEntryPayload) -> UUID
    let onUndoLog: (UUID) -> Void

    @State private var portionDish: DishPortionSnapshot?
    @State private var editorTarget: DishEditorTarget?
    @State private var lastLogged: LoggedEntryNotice?
    @State private var isConfirmingDelete = false
    @State private var deleteError: String?
    /// Set once the dish is gone, so nothing reads it again.
    @State private var wasDeleted = false

    init(
        dishID: UUID,
        foodCatalog: [FoodCatalogItem],
        dailyLimit: Double?,
        onLog: @escaping (AddFoodEntryPayload) -> UUID,
        onUndoLog: @escaping (UUID) -> Void
    ) {
        _matches = Query(filter: #Predicate<Dish> { $0.id == dishID })
        self.foodCatalog = foodCatalog
        self.dailyLimit = dailyLimit
        self.onLog = onLog
        self.onUndoLog = onUndoLog
    }

    /// Nil once it's deleted, here or through iCloud.
    private var dish: Dish? {
        wasDeleted ? nil : matches.first { !$0.isDeleted }
    }

    var body: some View {
        List {
            if let dish {
                if let ingredients = dish.ingredients, let perServing = dish.caloriesPerServing {
                    page(dish, ingredients: ingredients, perServing: perServing)
                } else {
                    unreadableSection
                }
            }
        }
        .pasaListBackground()
        .navigationTitle(dish?.name ?? "")
#if os(iOS)
        .navigationBarTitleDisplayMode(.large)
#endif
        .toolbar {
            if let dish, dish.caloriesPerServing != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit") {
                        editorTarget = DishEditorTarget(dish: dish)
                    }
                }
            }
        }
        .sheet(item: $portionDish) { snapshot in
            DishPortionSheet(
                dish: snapshot,
                todayTotal: CalorieSummaryCalculator.dailyTotal(from: entries, on: .now),
                dailyLimit: dailyLimit,
                onLog: record
            )
            .tint(.accentColor)
        }
        .sheet(item: $editorTarget) { target in
            DishEditorSheet(editing: target.dish, foodCatalog: foodCatalog, onDeleted: { wasDeleted = true })
                .tint(.accentColor)
        }
        .alert("Delete Dish?", isPresented: $isConfirmingDelete) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Meals you logged from this dish stay in your log.")
        }
        .alert(
            "Couldn't Delete Dish",
            isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
        .onChange(of: dish == nil, initial: true) { _, isGone in
            if isGone { dismiss() }
        }
        .onDisappear { lastLogged = nil }
        .onChange(of: entries.count) { _, _ in
            if let lastLogged, !entries.contains(where: { $0.id == lastLogged.entryID }) {
                self.lastLogged = nil
            }
        }
    }

    // MARK: Sections

    @ViewBuilder
    private func page(_ dish: Dish, ingredients: [DishIngredient], perServing: Double) -> some View {
        let serving = Int(perServing.rounded()).formatted()
        let total = Int(DishCalculator.totalCalories(ingredients).rounded()).formatted()
        let servings = DishCalculator.quantityText(dish.servings)

        Section {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Text(serving).font(.largeTitle.bold()).fontDesign(.rounded)) \(Text("cal a serving").foregroundStyle(.secondary))")
                    Text("\(total) in all · makes \(servings)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)

                Button {
                    portionDish = DishPortionSnapshot(dish)
                } label: {
                    Text("Log")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                        .pasaProminentLabel()
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
        .pasaRowBackground()

        if let lastLogged {
            Section {
                LoggedEntryRow(notice: lastLogged, onUndo: undoLastLog)
            }
        }

        Section("Ingredients") {
            ForEach(ingredients) { ingredient in
                ingredientRow(ingredient)
            }
        }
        .pasaRowBackground()

        let steps = dish.recipeSteps
        if !steps.isEmpty {
            Section("Recipe") {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    stepRow(index + 1, step)
                }
            }
            .pasaRowBackground()
        }
    }

    private func ingredientRow(_ ingredient: DishIngredient) -> some View {
        let amount = DishCalculator.amountText(for: ingredient)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading))
            : AnyLayout(HStackLayout())

        return layout {
            VStack(alignment: .leading) {
                Text(ingredient.name)
                if !amount.isEmpty {
                    Text(amount)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(Int(ingredient.totalCalories.rounded()).formatted()) cal")
                .fontDesign(.rounded)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func stepRow(_ number: Int, _ step: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number.formatted())
                .font(.subheadline.weight(.semibold))
                .fontDesign(.rounded)
                .foregroundStyle(Color.pasaDaily)
                .frame(minWidth: stepNumberSize, minHeight: stepNumberSize)
                .background(Color.pasaBackground, in: Circle())
            Text(step)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(number), \(step)")
    }

    private var unreadableSection: some View {
        Section {
            Text("This dish was saved by a newer version of Pasa. Update Pasa to see it.")
                .foregroundStyle(.secondary)
            Button("Delete Dish", role: .destructive) {
                isConfirmingDelete = true
            }
            .foregroundStyle(Color.pasaAbove)
        }
        .pasaRowBackground()
    }

    // MARK: Actions

    private func record(_ payload: AddFoodEntryPayload) {
        let id = onLog(payload)
        withAnimation {
            lastLogged = .announcing(payload, entryID: id)
        }
    }

    private func undoLastLog() {
        guard let notice = lastLogged else { return }
        onUndoLog(notice.entryID)
        withAnimation { lastLogged = nil }
        notice.announceRemoved()
    }

    private func delete() {
        guard let dish else { return }
        do {
            try modelContext.deleteAndSave(dish)
            wasDeleted = true
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

#if DEBUG
private func detailPreview(_ dish: Dish) -> some View {
    NavigationStack {
        DishDetailView(
            dishID: dish.id,
            foodCatalog: [],
            dailyLimit: 2_000,
            onLog: { _ in UUID() },
            onUndoLog: { _ in }
        )
    }
    .modelContainer(DishPreviewData.container)
}

#Preview("Dish") {
    detailPreview(DishPreviewData.adobo)
}

#Preview("Unreadable dish") {
    detailPreview(DishPreviewData.unreadable)
}
#endif
