import AppIntents
import SwiftUI
import WidgetKit

/// Control Center, the Lock Screen and the Action button: logs the first quick amount.
struct WaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "LogWater", provider: WaterControlProvider()) { value in
            ControlWidgetButton(action: LogWaterIntent(milliliters: value.amount)) {
                Label(value.title, systemImage: "drop.fill")
            }
        }
        .displayName("Log Water")
        .description("Logs a drink of water in Pasa.")
    }
}

nonisolated struct WaterControlValue {
    var amount: Double
    var title: String
}

nonisolated struct WaterControlProvider: ControlValueProvider {
    var previewValue: WaterControlValue {
        WaterControlValue(amount: 250, title: "Log Water")
    }

    func currentValue() async throws -> WaterControlValue {
        guard let snapshot = WaterWidgetStore.shared.snapshot(), let amount = snapshot.quickAmounts.first else {
            return WaterControlValue(amount: 250, title: "Open Pasa to Start")
        }
        guard snapshot.isEnabled else {
            return WaterControlValue(amount: amount, title: "Water Is Off")
        }
        return WaterControlValue(amount: amount, title: "Log \(WaterVolume.text(milliliters: amount, units: snapshot.units))")
    }
}
