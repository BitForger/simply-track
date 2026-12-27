import SwiftData
import SwiftUI

/// What the editor sheet was opened for. Nil `dish` makes a new one.
struct DishEditorTarget: Identifiable {
    let id = UUID()
    let dish: Dish?
}

/// The Kitchen tab: dishes to make, read and log, and Your Foods.
struct KitchenView: View {
    /// Values, so the alert never reads a dish that was deleted.
    private struct PendingDelete {
        let id: UUID
        let name: String
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var profiles: [UserProfile]
    @ScaledMetric(relativeTo: .largeTitle) private var markHeight: CGFloat = 52

    let dishes: [Dish]
    let entries: [FoodEntry]
    let foodCatalog: [FoodCatalogItem]
    /// Today's limit with any burn bonus, or nil when there's no profile.
    let dailyLimit: Double?
    let hasHealthKitAccess: Bool
    let onRequestHealthKit: () async -> Void
    let onLog: (AddFoodEntryPayload) -> UUID
    let onUndoLog: (UUID) -> Void

    @State private var saveController = SettingsSaveController()
    /// Owned here so Health import results stay cached when Your Foods is closed and re-opened.
    @State private var importModel = HealthFoodImportModel()
    @State private var openedDishID: UUID?
    @State private var portionDish: DishPortionSnapshot?
    @State private var editorTarget: DishEditorTarget?
    @State private var pendingDelete: PendingDelete?
    @State private var deleteError: String?
    @State private var lastLogged: LoggedEntryNotice?

    private var todayTotal: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: .now)
    }

    var body: some View {
        List {
            if let lastLogged {
                Section {
                    LoggedEntryRow(notice: lastLogged, onUndo: undoLastLog)
                }
            }

            if dishes.isEmpty {
                emptyStateSection
            } else {
                Section("Dishes") {
                    ForEach(dishes) { dish in
                        dishRow(dish)
                    }
                }
                .pasaRowBackground()
            }

            foodsSection
        }
        .pasaListBackground()
        .navigationTitle("Kitchen")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    editorTarget = DishEditorTarget(dish: nil)
                } label: {
                    Label("New Dish", systemImage: "plus")
                }
            }
        }
        .navigationDestination(item: $openedDishID) { dishID in
            DishDetailView(
                dishID: dishID,
                foodCatalog: foodCatalog,
                dailyLimit: dailyLimit,
                onLog: onLog,
                onUndoLog: onUndoLog
            )
        }
        .sheet(item: $portionDish) { dish in
            DishPortionSheet(dish: dish, todayTotal: todayTotal, dailyLimit: dailyLimit, onLog: record)
                .tint(.accentColor)
        }
        .sheet(item: $editorTarget) { target in
            DishEditorSheet(editing: target.dish, foodCatalog: foodCatalog)
                .tint(.accentColor)
        }
        .alert(
            "Delete Dish?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { pending in
            Button("Delete", role: .destructive) { delete(pending.id) }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text("Meals you logged from “\(pending.name)” stay in your log.")
        }
        .alert(
            "Couldn't Delete Dish",
            isPresented: Binding(get: { deleteError != nil }, set: { if !$0 { deleteError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(deleteError ?? "")
        }
        .onDisappear { lastLogged = nil }
        .onChange(of: entries.count) { _, _ in
            if let lastLogged, !entries.contains(where: { $0.id == lastLogged.entryID }) {
                self.lastLogged = nil
            }
        }
    }

    // MARK: Dishes

    private func dishRow(_ dish: Dish) -> some View {
        let snapshot = DishPortionSnapshot(dish)

        return HStack(spacing: 8) {
            Button {
                openedDishID = dish.id
            } label: {
                dishLabel(dish, caloriesPerServing: snapshot?.caloriesPerServing)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the dish.")

            // Borderless keeps this tap separate from the row's.
            if let snapshot {
                Button {
                    portionDish = snapshot
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.pasaDaily)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .fixedSize()
                .accessibilityLabel("Log \(dish.name)")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // Not destructive: that role would take the row away before the answer.
            Button {
                pendingDelete = PendingDelete(id: dish.id, name: dish.name)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .tint(.pasaAbove)

            if snapshot != nil {
                Button {
                    editorTarget = DishEditorTarget(dish: dish)
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(.pasaWeekly)
            }
        }
    }

    @ViewBuilder
    private func dishLabel(_ dish: Dish, caloriesPerServing: Double?) -> some View {
        if let caloriesPerServing {
            let each = Int(caloriesPerServing.rounded()).formatted()
            let servings = DishCalculator.servingsText(dish.servings)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading))
                : AnyLayout(HStackLayout())

            layout {
                VStack(alignment: .leading) {
                    Text(dish.name)
                    Text("\(servings) · \(each) each")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(each) cal")
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(dish.name), \(servings), \(each) calories each")
        } else {
            VStack(alignment: .leading) {
                Text(dish.name)
                Text("Can't be read by this version of Pasa")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var emptyStateSection: some View {
        Section {
            ContentUnavailableView {
                Label {
                    Text("No Dishes Yet")
                } icon: {
                    PasaMark()
                        .frame(height: markHeight)
                }
            } description: {
                Text("Add up a recipe or a usual meal once, then log it by the serving.")
            } actions: {
                Button("New Dish") {
                    editorTarget = DishEditorTarget(dish: nil)
                }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    // MARK: Foods

    /// Hidden until there's a profile, which a restore from iCloud may still be bringing.
    @ViewBuilder
    private var foodsSection: some View {
        if let profile = ProfileStore.best(in: profiles) {
            Section("Foods") {
                NavigationLink {
                    YourFoodsSettingsView(
                        profile: profile,
                        hasHealthKitAccess: hasHealthKitAccess,
                        onRequestHealthKit: onRequestHealthKit,
                        importModel: importModel
                    )
                    .environment(saveController)
                } label: {
                    LabeledContent {
                        Text(foodCatalog.filter(\.isUserAdded).count.formatted())
                            .foregroundStyle(.secondary)
                    } label: {
                        Label {
                            Text("Your Foods")
                        } icon: {
                            Image(systemName: "fork.knife")
                                .foregroundStyle(Color.pasaDaily)
                        }
                    }
                }
            }
            .pasaRowBackground()
        }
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

    private func delete(_ dishID: UUID) {
        guard let dish = dishes.first(where: { $0.id == dishID }) else { return }
        do {
            try modelContext.deleteAndSave(dish)
        } catch {
            deleteError = error.localizedDescription
        }
    }
}

#if DEBUG
/// Dishes in memory, for the Kitchen and dish page previews.
@MainActor
enum DishPreviewData {
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(
                for: Dish.self, FoodEntry.self, FoodCatalogItem.self, UserProfile.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
            container.mainContext.insert(UserProfile())
            dishes.forEach(container.mainContext.insert)
            return container
        } catch {
            fatalError("Preview container: \(error)")
        }
    }()

    static let adobo = Dish(
        name: "Chicken Adobo",
        servings: 6,
        ingredientsData: (try? DishIngredients.encode([
            DishIngredient(name: "Chicken Thighs", amountDescription: "1 kg", calories: 1_900),
            DishIngredient(name: "Cooking Oil", amountDescription: "1 tbsp", calories: 120, quantity: 2),
            DishIngredient(name: "Soy Sauce", amountDescription: "120 mL", calories: 64),
            DishIngredient(name: "Water", amountDescription: "", calories: 0)
        ])) ?? Data(),
        recipeText: "Marinate the chicken in soy sauce and garlic.\nBrown the chicken.\nAdd the vinegar and simmer."
    )

    static let unreadable = Dish(name: "Sinigang", servings: 6, ingredientsData: Data())

    static var dishes: [Dish] { [adobo, unreadable] }
}

private func kitchenPreview(dishes: [Dish]) -> some View {
    NavigationStack {
        KitchenView(
            dishes: dishes,
            entries: [],
            foodCatalog: [],
            dailyLimit: 2_000,
            hasHealthKitAccess: false,
            onRequestHealthKit: {},
            onLog: { _ in UUID() },
            onUndoLog: { _ in }
        )
    }
    .modelContainer(DishPreviewData.container)
}

#Preview("Dishes") {
    kitchenPreview(dishes: DishPreviewData.dishes)
}

#Preview("No dishes") {
    kitchenPreview(dishes: [])
}
#endif
