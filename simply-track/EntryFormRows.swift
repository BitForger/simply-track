import SwiftUI

enum EntryFormField: Hashable {
    case name, amount, calories
}

/// The name field with its Clear and All Foods buttons. Shared by the Log form and the Add and Edit Entry sheet.
struct EntryNameRow: View {
    @Binding var name: String
    var focus: FocusState<EntryFormField?>.Binding
    let showsClear: Bool
    let hasCatalog: Bool
    let onClear: () -> Void
    let onShowAllFoods: () -> Void
    var prompt: String = "What did you eat?"

    var body: some View {
        HStack(spacing: 4) {
            TextField(prompt, text: $name)
                .focused(focus, equals: .name)
                .submitLabel(.next)
                .onSubmit { focus.wrappedValue = .amount }

            if showsClear {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.vertical, -QuickLogLayout.rowOverlap)
                .accessibilityLabel("Clear")
            }

            if hasCatalog {
                Button(action: onShowAllFoods) {
                    Image(systemName: "magnifyingglass")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.vertical, -QuickLogLayout.rowOverlap)
                .padding(.trailing, -QuickLogLayout.rowOverlap)
                .accessibilityLabel("All Foods")
            }
        }
    }
}

/// Amount and Calories side by side, stacked at accessibility sizes.
struct EntryAmountCaloriesRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding var amount: String
    @Binding var caloriesText: String
    var focus: FocusState<EntryFormField?>.Binding

    var body: some View {
        let amountField = TextField("Amount", text: $amount)
            .focused(focus, equals: .amount)
            .submitLabel(.next)
            .onSubmit { focus.wrappedValue = .calories }
        let caloriesField = TextField("Calories", text: $caloriesText)
#if os(iOS)
            .keyboardType(.decimalPad)
#endif
            .focused(focus, equals: .calories)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading) {
                amountField
                Divider()
                caloriesField
            }
        } else {
            HStack {
                amountField
                Divider()
                caloriesField
            }
        }
    }
}
