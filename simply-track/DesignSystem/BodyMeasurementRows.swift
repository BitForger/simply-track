import SwiftUI

/// Age, height and weight as rows that open a wheel, shared by Settings › Profile and first-launch setup.
/// A nil value reads "Choose"; opening its wheel picks a starting value that can then be changed.
/// Height and weight are bound in centimetres and kilograms whatever the units.
struct BodyMeasurementRows: View {
    @Binding var age: Int?
    @Binding var heightCm: Double?
    @Binding var weightKg: Double?
    let units: BodyUnits

    private enum Field {
        case age, height, weight
    }

    @State private var expanded: Field?

    private static let startingAge = 30
    private static let startingHeightCm = (metric: 170.0, us: BodyUnits.centimeters(fromInches: 66))
    private static let startingWeightKg = (metric: 70.0, us: BodyUnits.kilograms(fromPounds: 154))

    var body: some View {
        row("Age", value: age.map { "\($0) years" }, field: .age)
        if expanded == .age {
            wheel("Age", selection: Binding(get: { age ?? Self.startingAge }, set: { age = $0 })) {
                ForEach(13...100, id: \.self) { Text("\($0) years").tag($0) }
            }
        }

        row("Height", value: heightCm.map { units.heightText(centimeters: $0) }, field: .height)
        if expanded == .height {
            switch units {
            case .metric:
                wheel("Height", selection: centimeters) {
                    ForEach(BodyUnits.metricHeightRange, id: \.self) { Text("\($0) cm").tag($0) }
                }
            case .us:
                HStack(spacing: 0) {
                    wheel("Feet", selection: feet) {
                        ForEach(4...7, id: \.self) { Text("\($0) ft").tag($0) }
                    }
                    wheel("Inches", selection: inchesPart) {
                        ForEach(0...11, id: \.self) { Text("\($0) in").tag($0) }
                    }
                }
            }
        }

        row("Weight", value: weightKg.map { units.weightText(kilograms: $0) }, field: .weight)
        if expanded == .weight {
            switch units {
            case .metric:
                wheel("Weight", selection: kilograms) {
                    ForEach(BodyUnits.metricWeightRange, id: \.self) { Text("\($0) kg").tag($0) }
                }
            case .us:
                wheel("Weight", selection: pounds) {
                    ForEach(BodyUnits.usWeightRange, id: \.self) { Text("\($0) lb").tag($0) }
                }
            }
        }
    }

    // MARK: - Wheel values

    private var centimeters: Binding<Int> {
        Binding(
            get: { Int((heightCm ?? Self.startingHeightCm.metric).rounded()) },
            set: { heightCm = Double($0) }
        )
    }

    private var totalInches: Int {
        BodyUnits.inches(fromCentimeters: heightCm ?? Self.startingHeightCm.us)
    }

    private func setInches(_ inches: Int) {
        let range = BodyUnits.usHeightRange
        heightCm = BodyUnits.centimeters(fromInches: min(max(inches, range.lowerBound), range.upperBound))
    }

    private var feet: Binding<Int> {
        Binding(get: { totalInches / 12 }, set: { setInches($0 * 12 + totalInches % 12) })
    }

    private var inchesPart: Binding<Int> {
        Binding(get: { totalInches % 12 }, set: { setInches(totalInches / 12 * 12 + $0) })
    }

    private var kilograms: Binding<Int> {
        Binding(
            get: { Int((weightKg ?? Self.startingWeightKg.metric).rounded()) },
            set: { weightKg = Double($0) }
        )
    }

    private var pounds: Binding<Int> {
        Binding(
            get: { BodyUnits.pounds(fromKilograms: weightKg ?? Self.startingWeightKg.us) },
            set: { weightKg = BodyUnits.kilograms(fromPounds: $0) }
        )
    }

    // MARK: - Rows

    private func row(_ title: String, value: String?, field: Field) -> some View {
        let isExpanded = expanded == field
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                expanded = isExpanded ? nil : field
                if !isExpanded { chooseStartingValue(for: field) }
            }
        } label: {
            LabeledContent {
                HStack {
                    Text(value ?? "Choose")
                        .foregroundStyle(value == nil ? .tertiary : .secondary)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(.tertiary)
                }
            } label: {
                Text(title)
            }
            // Without this, only the text is tappable and the gap in the middle of the row is dead.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The wheel shows a value as soon as it opens, so the row has to say the same.
    private func chooseStartingValue(for field: Field) {
        switch field {
        case .age:
            if age == nil { age = Self.startingAge }
        case .height:
            if heightCm == nil {
                heightCm = units == .us ? Self.startingHeightCm.us : Self.startingHeightCm.metric
            }
        case .weight:
            if weightKg == nil {
                weightKg = units == .us ? Self.startingWeightKg.us : Self.startingWeightKg.metric
            }
        }
    }

    private func wheel<Content: View>(
        _ title: String,
        selection: Binding<Int>,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Picker(title, selection: selection, content: content)
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .frame(height: 120)
            .clipped()
    }
}
