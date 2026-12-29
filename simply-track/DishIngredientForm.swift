import SwiftUI

struct DishStepperRow<Value: Strideable>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let valueText: String
    @Binding var value: Value
    let range: ClosedRange<Value>
    let step: Value.Stride

    var body: some View {
        let title = Text(title).accessibilityHidden(true)
        let text = Text(valueText)
            .fontDesign(.rounded)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        let stepper = Stepper(self.title, value: $value, in: range, step: step)
            .labelsHidden()
            .accessibilityValue(valueText)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading) {
                title
                text
                stepper
            }
        } else {
            HStack {
                title
                Spacer()
                text
                stepper
            }
        }
    }
}

struct DishQuantityRow: View {
    @Binding var entry: IngredientDraft

    var body: some View {
        DishStepperRow(
            title: "Quantity",
            valueText: Self.valueText(for: entry),
            value: $entry.quantity,
            range: IngredientDraft.quantityRange,
            step: IngredientDraft.quantityStep
        )
    }

    static func valueText(for entry: IngredientDraft) -> String {
        let quantity = DishCalculator.quantityText(entry.quantity)
        guard entry.quantity != 1, let calories = entry.validCalories else { return quantity }
        return "\(quantity) · \(DishCalorieText.total(calories * entry.quantity))"
    }
}

enum DishCalorieText {
    static func total(_ calories: Double) -> String {
        "\(calories.formatted(.number.precision(.fractionLength(0)))) cal"
    }
}

struct DishAddButtonFollower: Equatable {
    struct Form: Equatable {
        var focus: EntryFormField?
        var ingredientCount = 0
        var entry = IngredientDraft()
    }

    struct Layout: Equatable {
        var visibleHeight: CGFloat
        var contentHeight: CGFloat
    }

    private var isFollowing = false
    private var hasTyped = false

    mutating func scrolls(afterFormChangeFrom old: Form, to new: Form) -> Bool {
        guard old.focus != new.focus || old.ingredientCount != new.ingredientCount else {
            hasTyped = true
            return false
        }
        isFollowing = new.focus != nil
        hasTyped = false
        return isFollowing
    }

    func scrolls(afterLayoutChangeFrom old: Layout, to new: Layout) -> Bool {
        isFollowing && (!hasTyped || old.visibleHeight != new.visibleHeight)
    }

    mutating func userScrolled() {
        isFollowing = false
    }
}

struct DishIngredientAddRows: View {
    static let actionRowID = "ingredientAction"

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var entry: IngredientDraft
    var focus: FocusState<EntryFormField?>.Binding
    let catalog: [any SavedFood]
    let onShowAllFoods: () -> Void
    let onAdd: () -> Void

    var body: some View {
        EntryNameRow(
            name: $entry.name,
            focus: focus,
            showsClear: isOpen,
            hasCatalog: !catalog.isEmpty,
            onClear: {
                entry = IngredientDraft()
                focus.wrappedValue = nil
            },
            onShowAllFoods: onShowAllFoods,
            prompt: "Add an ingredient"
        )
        if isOpen {
            ForEach(suggestions) { food in
                Button {
                    entry.fill(with: food)
                    focus.wrappedValue = nil
                } label: {
                    FoodRow(name: food.name, amount: food.amountDescription, calories: food.calories)
                }
                .foregroundStyle(.primary)
            }
            EntryAmountCaloriesRow(amount: $entry.amount, caloriesText: $entry.caloriesText, focus: focus)
            if let message = entry.caloriesMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.pasaAbove)
            }
            actionRow
                .id(Self.actionRowID)
        }
    }

    @ViewBuilder
    private var actionRow: some View {
        let add = Button(action: onAdd) {
            Text("Add")
                .pasaProminentLabel()
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .disabled(entry.ingredient() == nil)
        .accessibilityLabel("Add Ingredient")

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                DishQuantityRow(entry: $entry)
                add
            }
        } else {
            let text = DishQuantityRow.valueText(for: entry)
            HStack(spacing: 12) {
                VStack(alignment: .leading) {
                    Text("Quantity")
                    Text(text)
                        .font(.caption)
                        .fontDesign(.rounded)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
                Stepper(
                    "Quantity",
                    value: $entry.quantity,
                    in: IngredientDraft.quantityRange,
                    step: IngredientDraft.quantityStep
                )
                .labelsHidden()
                .accessibilityValue(text)
                Spacer()
                add
            }
        }
    }

    private var isOpen: Bool { focus.wrappedValue != nil || entry.hasText }

    private var suggestions: [FoodSuggestion] {
        guard focus.wrappedValue == .name else { return [] }
        return FoodSuggestionService.inlineMatches(
            query: entry.name,
            recents: [],
            catalog: catalog,
            amount: entry.amount,
            calories: entry.parsedCalories
        )
    }
}

extension IngredientDraft {
    mutating func fill(with food: FoodSuggestion) {
        name = food.name
        amount = food.amountDescription
        caloriesText = food.caloriesText
        quantity = 1
    }
}

struct DishIngredientForm: View {
    @Environment(\.dismiss) private var dismiss

    private let id: UUID
    let onSave: (DishIngredient) -> Void

    @State private var entry: IngredientDraft
    @FocusState private var focus: EntryFormField?

    init(ingredient: DishIngredient, onSave: @escaping (DishIngredient) -> Void) {
        id = ingredient.id
        self.onSave = onSave
        _entry = State(initialValue: IngredientDraft(ingredient))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    EntryNameRow(
                        name: $entry.name,
                        focus: $focus,
                        showsClear: false,
                        hasCatalog: false,
                        onClear: {},
                        onShowAllFoods: {},
                        prompt: "Name"
                    )
                    EntryAmountCaloriesRow(amount: $entry.amount, caloriesText: $entry.caloriesText, focus: $focus)
                    DishQuantityRow(entry: $entry)
                    if let message = entry.caloriesMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(Color.pasaAbove)
                    }
                } footer: {
                    if let message = entry.missingFieldsMessage {
                        Text(message)
                    }
                }
                .pasaRowBackground()
            }
            .pasaListBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit Ingredient")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let ingredient = entry.ingredient(id: id) else { return }
                        onSave(ingredient)
                        dismiss()
                    }
                    .disabled(entry.ingredient() == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

#Preview("Edit Ingredient") {
    Color.clear.sheet(isPresented: .constant(true)) {
        DishIngredientForm(
            ingredient: DishIngredient(name: "Cooking Oil", amountDescription: "1 tbsp", calories: 120, quantity: 2),
            onSave: { _ in }
        )
        .tint(.accentColor)
    }
}
