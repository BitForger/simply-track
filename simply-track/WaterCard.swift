import SwiftUI

/// Home's water card: today's total against the target and one-tap amounts.
struct WaterCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Millilitres.
    let total: Double
    /// Millilitres.
    let target: Double
    let units: BodyUnits
    let onLog: (Double) -> Void
    let onOther: () -> Void

    var body: some View {
        // Compared as shown, so "98 of 98 fl oz" never reads as still short.
        let shownTotal = WaterVolume.displayValue(milliliters: total, units: units)
        let remaining = WaterVolume.displayValue(milliliters: target, units: units) - shownTotal

        VStack(alignment: .leading, spacing: 8) {
            (Text(WaterVolume.numberText(milliliters: total, units: units))
                + Text(" / \(WaterVolume.text(milliliters: target, units: units))").foregroundStyle(.secondary))
                .font(.title3.weight(.semibold))
                .fontDesign(.rounded)
                .contentTransition(.numericText(value: Double(shownTotal)))
                .animation(reduceMotion ? nil : .default, value: shownTotal)
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: max(0, min(1, total / max(target, 1))))
                .tint(Color.pasaWater)
            if remaining > 0 {
                Text("\(remaining.formatted()) left today")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("Target reached")
                    .font(.caption)
                    .foregroundStyle(Color.pasaWater)
            }
            buttons
                .padding(.top, 4)
        }
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return layout {
            ForEach(WaterVolume.quickAmounts(units), id: \.self) { amount in
                button("+ \(WaterVolume.numberText(milliliters: amount, units: units))") {
                    onLog(amount)
                }
                .accessibilityLabel("Log \(WaterVolume.spokenText(milliliters: amount, units: units)) of water")
            }
            button("Other", action: onOther)
                .accessibilityLabel("Log another amount of water")
        }
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .fontWeight(.semibold)
                .fontDesign(.rounded)
                .foregroundStyle(Color.pasaWater)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.pasaWater.opacity(0.12), in: Capsule())
                .contentShape(Capsule())
        }
        // Keeps each button's tap separate from the list row's.
        .buttonStyle(.plain)
    }
}
