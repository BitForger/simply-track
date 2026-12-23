import SwiftUI

/// Logs an amount of water other than the one-tap ones, now or earlier, or edits one already logged.
struct WaterAmountSheet: View {
    private static let allowedMilliliters = 1.0...3_000.0

    @Environment(\.dismiss) private var dismiss

    let units: BodyUnits
    /// Millilitres and when it was drunk.
    let onSave: (Double, Date) -> Void

    @State private var amountText: String
    @State private var consumedAt: Date
    private let original: (milliliters: Double, text: String)?

    init(units: BodyUnits, onSave: @escaping (Double, Date) -> Void) {
        self.units = units
        self.onSave = onSave
        original = nil
        _amountText = State(initialValue: "")
        _consumedAt = State(initialValue: .now)
    }

    init(editing entry: WaterEntry, units: BodyUnits, onSave: @escaping (Double, Date) -> Void) {
        self.units = units
        self.onSave = onSave
        let text = String(WaterVolume.displayValue(milliliters: entry.milliliters, units: units))
        original = (entry.milliliters, text)
        _amountText = State(initialValue: text)
        _consumedAt = State(initialValue: entry.consumedAt)
    }

    private var amountBinding: Binding<String> {
        Binding(
            get: { amountText },
            set: { amountText = TargetInput.sanitize($0) }
        )
    }

    private var validMilliliters: Double? {
        // An untouched amount isn't converted back, which would nudge it in fluid ounces.
        if let original, original.text == amountText { return original.milliliters }
        guard let value = Double(amountText) else { return nil }
        let milliliters = WaterVolume.milliliters(fromDisplayValue: value, units: units)
        return Self.allowedMilliliters.contains(milliliters) ? milliliters : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Amount") {
                        HStack(spacing: 8) {
                            TextField("0", text: amountBinding)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .accessibilityLabel("Amount in \(units == .us ? "fluid ounces" : "milliliters")")
                            Text(WaterVolume.unit(units))
                                .foregroundStyle(.secondary)
                        }
                    }
                    DatePicker("Time", selection: $consumedAt, in: ...Date.now)
                }
                .pasaRowBackground()
            }
            .pasaListBackground()
            .navigationTitle(original == nil ? "Log Water" : "Edit Water")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let validMilliliters else { return }
                        onSave(validMilliliters, consumedAt)
                        dismiss()
                    }
                    .disabled(validMilliliters == nil)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

#Preview {
    Color.clear.sheet(isPresented: .constant(true)) {
        WaterAmountSheet(units: .metric, onSave: { _, _ in })
    }
}
