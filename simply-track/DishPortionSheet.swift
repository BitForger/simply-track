import SwiftUI

/// What the portion sheet keeps of a dish. Values, because iCloud can delete the dish while the sheet is up.
struct DishPortionSnapshot: Identifiable, Hashable {
    let id: UUID
    let name: String
    let caloriesPerServing: Double

    /// Nil when the dish can't be read, so it can't be logged.
    init?(_ dish: Dish) {
        guard let calories = dish.caloriesPerServing else { return nil }
        id = dish.id
        name = dish.name
        caloriesPerServing = calories
    }
}

/// What's picked in the portion sheet and what it would log.
struct DishPortion {
    enum Choice: Hashable {
        case quick(Double)
        case other
    }

    let dish: DishPortionSnapshot
    var choice = Choice.quick(1)
    var otherText = ""
    /// Nil means now, resolved at the moment of logging.
    var chosenTime: Date?

    var servings: Double? {
        switch choice {
        case .quick(let value): value
        case .other: DishCalculator.parsedQuantity(otherText)
        }
    }

    var calories: Double? {
        servings.flatMap { DishCalculator.loggedCalories(perServing: dish.caloriesPerServing, portion: $0) }
    }

    /// Why this portion can't be logged. Nil when it can, or when nothing has been typed yet.
    var reason: String? {
        guard calories == nil else { return nil }
        guard let servings else {
            let isBlank = otherText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return isBlank ? nil : "Enter a number of servings above zero."
        }
        guard dish.caloriesPerServing * servings > FoodEntryFormValidation.maxCalories / 2 else {
            return "That's less than 1 calorie."
        }
        return "One entry can hold \(Int(FoodEntryFormValidation.maxCalories).formatted()) calories at most."
    }

    /// The same entry `DishCalculator.payload(for:portion:consumedAt:)` makes, from the snapshot.
    func payload(now: Date) -> AddFoodEntryPayload? {
        guard let servings, let calories else { return nil }
        return AddFoodEntryPayload(
            foodName: dish.name,
            amountDescription: DishCalculator.servingsText(servings),
            calories: calories,
            consumedAt: min(chosenTime ?? now, now),
            saveToCatalog: false
        )
    }

    /// "Log 1½ Servings"
    var buttonTitle: String {
        guard let servings, calories != nil else { return "Log" }
        return "Log \(DishCalculator.servingsText(servings).capitalized)"
    }
}

extension LoggedEntryNotice {
    /// The Undo row for a logged dish, read out to VoiceOver.
    static func announcing(_ payload: AddFoodEntryPayload, entryID: UUID) -> LoggedEntryNotice {
        AccessibilityNotification.Announcement("Logged \(payload.foodName), \(Int(payload.calories)) calories").post()
        return LoggedEntryNotice(entryID: entryID, name: payload.foodName, calories: payload.calories)
    }

    func announceRemoved() {
        AccessibilityNotification.Announcement("Removed \(name)").post()
    }
}

/// Asks how much of a dish was eaten, then logs it.
struct DishPortionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let todayTotal: Double
    let dailyLimit: Double?
    let onLog: (AddFoodEntryPayload) -> Void

    @State private var portion: DishPortion
    @State private var detent: PresentationDetent = .medium
    @FocusState private var isOtherFocused: Bool

    /// A nil `initialTime` is now.
    init(
        dish: DishPortionSnapshot,
        initialTime: Date? = nil,
        todayTotal: Double,
        dailyLimit: Double?,
        onLog: @escaping (AddFoodEntryPayload) -> Void
    ) {
        self.todayTotal = todayTotal
        self.dailyLimit = dailyLimit
        self.onLog = onLog
        _portion = State(initialValue: DishPortion(dish: dish, chosenTime: initialTime))
    }

    var body: some View {
        // One value for the picker and its upper bound, or "now" would start out past it.
        let now = Date.now

        NavigationStack {
            Form {
                Section {
                    header
                        .pasaRowBackground()
                }

                Section {
                    choices
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                Section {
                    if portion.choice == .other {
                        LabeledContent("Servings") {
                            TextField("0", text: $portion.otherText)
#if os(iOS)
                                .keyboardType(.decimalPad)
#endif
                                .multilineTextAlignment(.trailing)
                                .focused($isOtherFocused)
                                .accessibilityLabel("Servings")
                        }
                    }
                    DatePicker(
                        "Time",
                        selection: Binding(
                            get: { min(portion.chosenTime ?? now, now) },
                            set: { portion.chosenTime = $0 }
                        ),
                        in: ...now
                    )
                }
                .pasaRowBackground()

                Section {
                    logButton
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } header: {
                    remaining
                        .textCase(nil)
                        .frame(maxWidth: .infinity)
                }
            }
            .pasaListBackground()
            .listSectionSpacing(.compact)
            .contentMargins(.top, 8, for: .scrollContent)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Log Dish")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .onAppear {
            if dynamicTypeSize.isAccessibilitySize { detent = .large }
        }
        .onChange(of: isOtherFocused) { _, focused in
            if focused { detent = .large }
        }
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))

        return layout {
            VStack(alignment: .leading) {
                Text(portion.dish.name)
                    .font(.headline)
                Text("\(Int(portion.dish.caloriesPerServing.rounded()).formatted()) a serving")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let calories = portion.calories {
                Text("\(Int(calories).formatted()) cal")
                    .font(.title2)
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: calories))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var choices: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return layout {
            ForEach(DishCalculator.quickPortions, id: \.self) { value in
                choiceButton(
                    .quick(value),
                    title: DishCalculator.quantityText(value),
                    label: DishCalculator.servingsText(value)
                )
            }
            choiceButton(.other, title: "Other", label: "Other amount")
        }
    }

    private func choiceButton(_ choice: DishPortion.Choice, title: String, label: String) -> some View {
        let isSelected = portion.choice == choice
        let text = Text(title)
            .fontWeight(isSelected ? .semibold : .regular)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44)

        return Button {
            withAnimation { portion.choice = choice }
            isOtherFocused = choice == .other
        } label: {
            Group {
                if isSelected {
                    text.pasaProminentLabel()
                } else {
                    text
                }
            }
            .background(isSelected ? Color.pasaDaily : Color.pasaCard, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var remaining: some View {
        if let calories = portion.calories {
            // The entry forms' footer, so what's left reads the same everywhere.
            EntryFormFooter(
                validation: FoodEntryFormValidation(
                    name: portion.dish.name,
                    amount: portion.buttonTitle,
                    caloriesText: String(Int(calories))
                ),
                consumedAt: portion.chosenTime ?? .now,
                todayTotal: todayTotal,
                dailyLimit: dailyLimit
            )
            .font(.footnote)
        } else if let reason = portion.reason {
            Text(reason)
                .font(.footnote)
                .foregroundStyle(Color.pasaAbove)
        }
    }

    private var logButton: some View {
        Button {
            guard let payload = portion.payload(now: .now) else { return }
            onLog(payload)
            dismiss()
        } label: {
            Text(portion.buttonTitle)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .pasaProminentLabel()
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(portion.calories == nil)
    }
}

#if DEBUG
private func portionPreview(todayTotal: Double) -> some View {
    let data = try? DishIngredients.encode([
        DishIngredient(name: "Chicken Thighs", amountDescription: "1 kg", calories: 2_262)
    ])
    let dish = DishPortionSnapshot(Dish(name: "Chicken Adobo", servings: 6, ingredientsData: data ?? Data()))

    return Color.clear.sheet(isPresented: .constant(true)) {
        if let dish {
            DishPortionSheet(dish: dish, todayTotal: todayTotal, dailyLimit: 2_000, onLog: { _ in })
                .tint(.accentColor)
        }
    }
}

#Preview("Room left") {
    portionPreview(todayTotal: 1_115)
}

#Preview("Over today") {
    portionPreview(todayTotal: 1_900)
}
#endif
