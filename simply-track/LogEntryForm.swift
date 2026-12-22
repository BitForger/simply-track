import SwiftUI

enum LogEntryField: Hashable {
    case name, amount, calories
}

/// What the last log from the Log tab was, so one row can offer to undo it.
struct LoggedEntryNotice: Equatable {
    let entryID: UUID
    let name: String
    let calories: Double
}

/// The one-line entry form at the top of the Log list. Returns list sections, so it belongs inside a `List`.
struct LogEntryForm: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Lets the 44 pt icon buttons reach into the row's own padding, so the row keeps its normal height.
    private let rowOverlap: CGFloat = 11
    private let sectionSpacing: CGFloat = 12

    @Binding var draft: FoodEntryDraft
    let isOpen: Bool
    var focus: FocusState<LogEntryField?>.Binding
    let recents: [FoodSuggestion]
    let catalog: [FoodCatalogItem]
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
                if FoodSuggestionService.isNewFood(draft.name, catalog: catalog) {
                    Toggle("Save to Your Foods", isOn: saveToCatalog)
                }
                actionRow
            }
        } footer: {
            if isOpen {
                footer
            }
        }
        .pasaRowBackground()
        .listSectionSpacing(sectionSpacing)

        if !isOpen && !recents.isEmpty {
            Section {
                recentChips
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
            }
            .listSectionSpacing(sectionSpacing)
        }

        if let notice {
            Section {
                loggedRow(notice)
                    .pasaRowBackground()
            }
            .listSectionSpacing(sectionSpacing)
        }
    }

    // MARK: Footer

    /// What's left of today after this meal, above what's still missing.
    @ViewBuilder
    private var footer: some View {
        let remaining = CalorieSummaryCalculator.remainingAfterMeal(
            calories: draft.validation.validCalories,
            consumedAt: draft.consumedAt ?? .now,
            now: .now,
            todayTotal: todayTotal,
            dailyLimit: dailyLimit
        )
        let missing = draft.validation.missingFieldsMessage
        if remaining != nil || missing != nil {
            VStack(alignment: .leading, spacing: 4) {
                if let remaining {
                    remainingText(remaining)
                }
                if let missing {
                    Text(missing)
                }
            }
        }
    }

    private func remainingText(_ remaining: Double) -> some View {
        let isOver = remaining < 0
        let number = Int(abs(remaining)).formatted()
        return Text(isOver ? "\(number) over today after this" : "\(number) left today after this")
            .fontDesign(.rounded)
            .monospacedDigit()
            .foregroundStyle(isOver ? Color.pasaAbove : Color.secondary)
            .contentTransition(.numericText(value: remaining))
    }

    // MARK: Rows

    private var nameRow: some View {
        HStack(spacing: 4) {
            TextField("What did you eat?", text: $draft.name)
                .focused(focus, equals: .name)
                .submitLabel(.next)
                .onSubmit { focus.wrappedValue = .amount }

            if isOpen {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.vertical, -rowOverlap)
                .accessibilityLabel("Clear")
            }

            if !catalog.isEmpty {
                Button(action: onShowAllFoods) {
                    Image(systemName: "magnifyingglass")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.vertical, -rowOverlap)
                .padding(.trailing, -rowOverlap)
                .accessibilityLabel("All Foods")
            }
        }
    }

    @ViewBuilder
    private var amountAndCaloriesRow: some View {
        let amount = TextField("Amount", text: $draft.amount)
            .focused(focus, equals: .amount)
            .submitLabel(.next)
            .onSubmit { focus.wrappedValue = .calories }
        let calories = TextField("Calories", text: $draft.caloriesText)
#if os(iOS)
            .keyboardType(.decimalPad)
#endif
            .focused(focus, equals: .calories)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading) {
                amount
                Divider()
                calories
            }
        } else {
            HStack {
                amount
                Divider()
                calories
            }
        }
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

    private var recentChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(recents) { food in
                    chip(food)
                }
            }
        }
        .scrollClipDisabled()
    }

    private func chip(_ food: FoodSuggestion) -> some View {
        let calories = Int(food.calories).formatted()

        return Button {
            onLogRecent(food)
        } label: {
            HStack(spacing: 6) {
                Text(food.name)
                Text(calories)
                    .font(.subheadline)
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.pasaDaily)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.pasaCard, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(food.name), \(food.amountDescription), \(calories) calories")
    }

    private func loggedRow(_ notice: LoggedEntryNotice) -> some View {
        HStack {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.pasaDaily)
                .accessibilityHidden(true)
            Text("Logged \(notice.name)")
            Spacer()
            Button(action: onUndo) {
                Text("Undo")
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .padding(.vertical, -rowOverlap)
            .accessibilityLabel("Undo \(notice.name)")
        }
    }

    // MARK: Values

    private var suggestions: [FoodSuggestion] {
        guard focus.wrappedValue == .name else { return [] }
        return FoodSuggestionService.inlineMatches(
            query: draft.name,
            recents: recents,
            catalog: catalog,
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
