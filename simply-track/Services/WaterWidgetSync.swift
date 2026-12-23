import Combine
import SwiftData
import SwiftUI
import WidgetKit

/// The app's side of the water widgets: takes in what they logged and tells them what to show.
struct WaterWidgetSync {
    var store: WaterWidgetStore = .shared
    var reload: () -> Void = {
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
    }

    /// Moves widget logs into SwiftData under their own IDs. Files are removed only once the entries are
    /// saved and the snapshot counts them, so an interrupted run loses nothing and adds nothing twice.
    func importPending(
        into context: ModelContext,
        now: Date = .now,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) {
        let logs = store.inbox.pending()
        guard !logs.isEmpty else { return }
        let ids = logs.map(\.id)

        do {
            let stored = try context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { ids.contains($0.id) }))
            let storedIDs = Set(stored.map(\.id))
            for log in logs where !storedIDs.contains(log.id) {
                context.insert(
                    WaterEntry(id: log.id, milliliters: log.milliliters, consumedAt: log.date, updatedAt: log.date)
                )
            }
            try save(context)

            if var snapshot = store.snapshot() {
                let today = try entries(on: now, in: context)
                snapshot.targetMl = snapshot.displayTarget(now: now)
                snapshot.day = Calendar.current.startOfDay(for: now)
                snapshot.totalMl = WaterTargetCalculator.dailyTotal(from: today, on: now)
                snapshot.importedIDs = Self.sorted(Set(today.map(\.id)).union(ids))
                guard store.write(snapshot) else { return }
            }
        } catch {
            print("Warning: Could not import water logged from a widget: \(error)")
            return
        }

        store.inbox.remove(ids: ids)
        reload()
    }

    /// Writes the snapshot and reloads the widgets only when something changed.
    func publish(_ snapshot: WaterWidgetSnapshot) {
        guard store.snapshot() != snapshot, store.write(snapshot) else { return }
        reload()
    }

    /// Reads the store, not a view's query, which can lag behind an import.
    func publish(
        from context: ModelContext,
        profile: UserProfile,
        activeCalories: Double,
        units: BodyUnits,
        weather: DayWeather?,
        now: Date = .now
    ) {
        guard let today = try? entries(on: now, in: context) else { return }
        publish(Self.snapshot(
            profile: profile,
            entries: today,
            activeCalories: activeCalories,
            units: units,
            weather: weather,
            now: now
        ))
    }

    static func snapshot(
        profile: UserProfile,
        entries: [WaterEntry],
        activeCalories: Double,
        units: BodyUnits,
        weather: DayWeather?,
        now: Date
    ) -> WaterWidgetSnapshot {
        let calendar = Calendar.current
        let today = entries.filter { calendar.isDate($0.consumedAt, inSameDayAs: now) }

        return WaterWidgetSnapshot(
            isEnabled: profile.tracksWater,
            day: calendar.startOfDay(for: now),
            totalMl: WaterTargetCalculator.dailyTotal(from: today, on: now),
            targetMl: WaterTargetCalculator.target(for: profile, activeCaloriesToday: activeCalories, weather: weather).total,
            // For later days, which today's activity and weather say nothing about.
            baseTargetMl: WaterTargetCalculator.target(for: profile, activeCaloriesToday: 0, weather: nil).total,
            quickAmounts: WaterVolume.quickAmounts(units),
            usesUSUnits: units == .us,
            importedIDs: sorted(Set(today.map(\.id)))
        )
    }

    private func entries(on day: Date, in context: ModelContext) throws -> [WaterEntry] {
        let start = Calendar.current.startOfDay(for: day)
        let entries = try context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.consumedAt >= start }))
        return entries.filter { Calendar.current.isDate($0.consumedAt, inSameDayAs: day) }
    }

    /// A stable order, so an unchanged snapshot compares equal.
    private static func sorted(_ ids: Set<UUID>) -> [UUID] {
        ids.sorted { $0.uuidString < $1.uuidString }
    }
}

/// Keeps the widgets current while the app's main view is up.
private struct WaterWidgetSyncModifier: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""
    @AppStorage(DayWeather.defaultsKey) private var weatherData: Data?

    let profile: UserProfile?
    let entries: [WaterEntry]
    let activeCalories: Double
    let day: Date

    private var units: BodyUnits { BodyUnits.resolve(storedUnits) }
    private var weather: DayWeather? { DayWeather.cached(weatherData, on: day) }

    /// Changes whenever the widgets would show something else.
    private var shown: WaterWidgetSnapshot? {
        profile.map {
            WaterWidgetSync.snapshot(
                profile: $0, entries: entries, activeCalories: activeCalories, units: units, weather: weather, now: day
            )
        }
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: shown, initial: true) { _, _ in
                guard let profile else { return }
                WaterWidgetSync().publish(
                    from: modelContext, profile: profile, activeCalories: activeCalories, units: units, weather: weather
                )
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { WaterWidgetSync().importPending(into: modelContext) }
            }
            .onReceive(NotificationCenter.default.publisher(for: .waterLoggedOutsideApp).receive(on: RunLoop.main)) { _ in
                WaterWidgetSync().importPending(into: modelContext)
            }
    }
}

extension View {
    func waterWidgetSync(profile: UserProfile?, entries: [WaterEntry], activeCalories: Double, day: Date) -> some View {
        modifier(WaterWidgetSyncModifier(profile: profile, entries: entries, activeCalories: activeCalories, day: day))
    }
}
