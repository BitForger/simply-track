import SwiftUI

/// One of Your Foods, copied when Edit Food opens, so iCloud can delete the food while the sheet is up.
struct FoodEditorTarget: Identifiable {
    let id: UUID
    let name: String
    let amount: String
    let calories: Double
    let staysOnDevice: Bool

    init(_ food: any SavedFood) {
        id = food.id
        name = food.name
        amount = food.defaultAmountDescription
        calories = food.caloriesPerDefaultAmount
        staysOnDevice = food.staysOnDevice
    }
}

struct FoodEdit {
    let name: String
    let amount: String
    let calories: Double
    let savesToICloud: Bool
}

/// Edit Food. A food that stays on this device can be saved in iCloud here, and nowhere else.
struct FoodEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("useCloudKitPersistence") private var useCloudKitPersistence = false

    let target: FoodEditorTarget
    let onSave: (FoodEdit) -> Void

    @State private var name: String
    @State private var amount: String
    @State private var caloriesText: String
    @State private var savesToICloud = false
    @FocusState private var focus: EntryFormField?

    init(target: FoodEditorTarget, onSave: @escaping (FoodEdit) -> Void) {
        self.target = target
        self.onSave = onSave
        _name = State(initialValue: target.name)
        _amount = State(initialValue: target.amount)
        _caloriesText = State(initialValue: Int(exactly: target.calories).map(String.init) ?? String(target.calories))
    }

    private var validation: FoodEntryFormValidation {
        FoodEntryFormValidation(name: name, amount: amount, caloriesText: caloriesText, allowsBlankHint: true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    EntryNameRow(
                        name: $name,
                        focus: $focus,
                        showsClear: false,
                        hasCatalog: false,
                        onClear: {},
                        onShowAllFoods: {},
                        prompt: "Name"
                    )
                    EntryAmountCaloriesRow(amount: $amount, caloriesText: $caloriesText, focus: $focus)
                    if let message = validation.caloriesMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(Color.pasaAbove)
                    }
                } footer: {
                    if let message = validation.missingFieldsMessage {
                        Text(message)
                    }
                }
                .pasaRowBackground()

                if target.staysOnDevice {
                    Section {
                        Toggle("Save in iCloud", isOn: $savesToICloud)
                            .pasaRowBackground()
                    } footer: {
                        Text(iCloudText)
                    }
                }
            }
            .pasaListBackground()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Edit Food")
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!validation.isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var iCloudText: String {
        guard savesToICloud else { return "This food stays on this device." }
        return useCloudKitPersistence
            ? "This food will sync to your other devices."
            : "iCloud sync is off. This food will sync if you turn it on in Settings, under Privacy & Sync."
    }

    private func save() {
        guard validation.isValid, let calories = validation.validCalories else { return }
        onSave(
            FoodEdit(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                amount: amount.trimmingCharacters(in: .whitespacesAndNewlines),
                calories: calories,
                savesToICloud: savesToICloud
            )
        )
        dismiss()
    }
}

#Preview("On this device") {
    Color.clear.sheet(isPresented: .constant(true)) {
        FoodEditorSheet(
            target: FoodEditorTarget(
                OnDeviceFood(name: "Greek Yogurt", defaultAmountDescription: "1 cup", caloriesPerDefaultAmount: 150)
            ),
            onSave: { _ in }
        )
        .tint(.accentColor)
    }
}
