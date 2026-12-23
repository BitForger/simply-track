import SwiftUI
import Combine
import SwiftData

/// Plans the water reminders again on launch, on return to the app and when anything they depend on changes.
struct WaterReminderRefresher: ViewModifier {
    /// Today's active energy from Health, or 0 before it has been read.
    let activeCalories: Double

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [UserProfile]
    @Query(WaterReminderRefresher.recentWater) private var entries: [WaterEntry]
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""
    @AppStorage(DayWeather.defaultsKey) private var weatherData: Data?
    @State private var day = Calendar.current.startOfDay(for: .now)

    private static var recentWater: FetchDescriptor<WaterEntry> {
        let cutoff = Calendar.current.startOfDay(for: .now)
        return FetchDescriptor(predicate: #Predicate { $0.consumedAt >= cutoff })
    }

    /// What the plan is made from.
    private struct Inputs: Equatable {
        var day: Date
        var tracksWater: Bool
        var target: Double
        var units: String
        var drinks: [WaterDrink]
    }

    private var inputs: Inputs {
        let profile = ProfileStore.best(in: profiles)
        return Inputs(
            day: day,
            tracksWater: profile?.tracksWater ?? false,
            target: profile.map {
                WaterTargetCalculator.target(
                    for: $0,
                    activeCaloriesToday: activeCalories,
                    weather: DayWeather.cached(weatherData, on: day)
                ).total
            } ?? 0,
            units: storedUnits,
            drinks: entries
                .filter { $0.consumedAt >= day }
                .sorted { ($0.consumedAt, $0.milliliters) < ($1.consumedAt, $1.milliliters) }
                .map { WaterDrink(milliliters: $0.milliliters, date: $0.consumedAt) }
        )
    }

    func body(content: Content) -> some View {
        content
            .task(id: inputs) {
                WaterReminderRefresh.recordActiveCalories(activeCalories)
                await WaterReminderRefresh.refresh(context: modelContext)
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                day = Calendar.current.startOfDay(for: .now)
                Task { await WaterReminderRefresh.refresh(context: modelContext) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                day = Calendar.current.startOfDay(for: .now)
            }
    }
}
