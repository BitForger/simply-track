import SwiftUI

/// The one-line entry form at the top of the Log list. Returns list sections, so it belongs inside a `List`.
struct LogEntryForm: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let sectionSpacing = QuickLogLayout.sectionSpacing

    @Binding var draft: FoodEntryDraft
    let isOpen: Bool
    var focus: FocusState<EntryFormField?>.Binding
    let recents: [FoodSuggestion]
    let catalog: [FoodCatalogItem]
    let dishes: [Dish]
    let savesByDefault: Bool
    let todayTotal: Double
    let dailyLimit: Double?
    let notice: LoggedEntryNotice?
    let onAdd: () -> Void
    let onLogRecent: (FoodSuggestion) -> Void
    let onPick: (FoodSuggestion) -> Void
    let onShowAllFoods: () -> Void
    let onClear: () -> Void
    let onUndo: () -> Void

    var body: some View {
        Section {
            nameRow
            if isOpen {
                ForEach(suggestions) { food in
                    Button {
                        onPick(food)
                    } label: {
                        FoodRow(name: food.name, amount: food.amountDescription, calories: food.calories)
                    }
                    .foregroundStyle(.primary)
                }
                amountAndCaloriesRow
                if let message = draft.validation.caloriesMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Color.pasaAbove)
                }
                if FoodSuggestionService.isNewFood(draft.name, catalog: catalog, dishes: dishes) {
                    Toggle("Save to Your Foods", isOn: saveToCatalog)
                }
                actionRow
            }
        } footer: {
            if isOpen {
                EntryFormFooter(
                    validation: draft.validation,
                    consumedAt: draft.consumedAt ?? .now,
                    todayTotal: todayTotal,
                    dailyLimit: dailyLimit
                )
            }
        }
        .pasaRowBackground()
        .listSectionSpacing(sectionSpacing)

        if !isOpen && !recents.isEmpty {
            Section {
                RecentFoodChips(recents: recents, onLog: onLogRecent)
            }
            .listSectionSpacing(sectionSpacing)
        }

        if let notice {
            Section {
                LoggedEntryRow(notice: notice, onUndo: onUndo)
            }
            .listSectionSpacing(sectionSpacing)
        }
    }

    // MARK: Rows

    private var nameRow: some View {
        EntryNameRow(
            name: $draft.name,
            focus: focus,
            showsClear: isOpen,
            hasCatalog: !catalog.isEmpty || !dishes.isEmpty,
            onClear: onClear,
            onShowAllFoods: onShowAllFoods
        )
    }

    private var amountAndCaloriesRow: some View {
        EntryAmountCaloriesRow(amount: $draft.amount, caloriesText: $draft.caloriesText, focus: focus)
    }

    @ViewBuilder
    private var actionRow: some View {
        let time = timeControl
        let add = Button(action: onAdd) {
            Text("Add")
                .pasaProminentLabel()
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .disabled(draft.payload(now: .now, savesByDefault: savesByDefault) == nil)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                time
                add
            }
        } else {
            HStack {
                time
                Spacer()
                add
            }
        }
    }

    @ViewBuilder
    private var timeControl: some View {
        if draft.consumedAt == nil {
            Button {
                draft.consumedAt = .now
            } label: {
                Text("Now")
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("Time, now")
            .accessibilityHint("Sets a different time.")
        } else {
            HStack(spacing: 0) {
                DatePicker("Time", selection: chosenTime)
                    .labelsHidden()
                Button {
                    draft.consumedAt = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Use current time")
            }
        }
    }

    // MARK: Values

    private var suggestions: [FoodSuggestion] {
        guard focus.wrappedValue == .name else { return [] }
        return FoodSuggestionService.inlineMatches(
            query: draft.name,
            recents: recents,
            catalog: catalog,
            dishes: dishes,
            amount: draft.amount,
            calories: draft.validation.parsedCalories
        )
    }

    private var saveToCatalog: Binding<Bool> {
        Binding(
            get: { draft.saveToCatalog ?? savesByDefault },
            set: { draft.saveToCatalog = $0 }
        )
    }

    private var chosenTime: Binding<Date> {
        Binding(
            get: { draft.consumedAt ?? .now },
            set: { draft.consumedAt = $0 }
        )
    }
}
