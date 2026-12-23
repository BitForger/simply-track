import AppIntents
import Foundation
import WidgetKit

nonisolated extension Notification.Name {
    /// Posted in whichever process runs the intent, so a running app imports at once.
    static let waterLoggedOutsideApp = Notification.Name("waterLoggedOutsideApp")
}

/// Used by the widget buttons, the Control Center control and Shortcuts.
struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let description = IntentDescription("Adds water to today in Pasa.")

    @Parameter(title: "Milliliters", default: 250, inclusiveRange: (1, 5_000))
    var milliliters: Double

    init() {}

    init(milliliters: Double) {
        self.milliliters = milliliters
    }

    func perform() async throws -> some IntentResult {
        if WaterWidgetStore.shared.log(milliliters: milliliters) {
            WidgetCenter.shared.reloadAllTimelines()
            NotificationCenter.default.post(name: .waterLoggedOutsideApp, object: nil)
        }
        return .result()
    }
}
