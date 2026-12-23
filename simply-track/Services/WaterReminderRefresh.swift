import Foundation
import SwiftData

/// Plans the water reminders again from what's in the store, and logs from a reminder's buttons.
enum WaterReminderRefresh {
    private static let activityDayKey = "waterReminderActivityDay"
    private static let activityCaloriesKey = "waterReminderActivityCalories"

    /// Kept so a launch from a notification button, which reads no Health data, plans with the same target.
    static func recordActiveCalories(_ calories: Double, now: Date = .now, defaults: UserDefaults = .standard) {
        guard calories > 0 else { return }
        defaults.set(Calendar.current.startOfDay(for: now), forKey: activityDayKey)
        defaults.set(calories, forKey: activityCaloriesKey)
    }

    private static func activeCalories(now: Date, defaults: UserDefaults) -> Double {
        guard let day = defaults.object(forKey: activityDayKey) as? Date,
              Calendar.current.isDate(day, inSameDayAs: now) else { return 0 }
        return defaults.double(forKey: activityCaloriesKey)
    }

    /// Nil when there's no profile or water isn't tracked.
    static func input(
        context: ModelContext,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) -> WaterReminderInput? {
        let profiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        guard let profile = ProfileStore.best(in: profiles), profile.tracksWater else { return nil }

        let today = Calendar.current.startOfDay(for: now)
        let descriptor = FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.consumedAt >= today })
        let entries = (try? context.fetch(descriptor)) ?? []
        let calories = profile.useHealthSync ? activeCalories(now: now, defaults: defaults) : 0

        return WaterReminderInput(
            schedule: .load(from: defaults),
            now: now,
            drinks: WaterTargetCalculator.unique(entries).map { WaterDrink(milliliters: $0.milliliters, date: $0.consumedAt) },
            target: WaterTargetCalculator.target(
                for: profile,
                activeCaloriesToday: calories,
                weather: DayWeather.cached(on: now, defaults: defaults)
            ).total,
            units: BodyUnits.resolve(defaults.string(forKey: BodyUnits.defaultsKey))
        )
    }

    /// Only a toggle or a button may pass `promptIfNeeded`.
    @discardableResult
    static func refresh(
        context: ModelContext,
        promptIfNeeded: Bool = false,
        manager: WaterReminderManager = .shared,
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) async -> WaterReminderManager.Status {
        await manager.update(
            input(context: context, now: now, defaults: defaults),
            promptIfNeeded: promptIfNeeded
        )
    }

    /// A tap on "Log 250 mL". Returns false, logging nothing, for any other action or with water off.
    @discardableResult
    static func handleAction(
        _ actionIdentifier: String,
        context: ModelContext,
        manager: WaterReminderManager = .shared,
        widgets: WaterWidgetSync = WaterWidgetSync(),
        now: Date = .now,
        defaults: UserDefaults = .standard
    ) async -> Bool {
        guard let milliliters = WaterReminderAction.milliliters(fromIdentifier: actionIdentifier),
              input(context: context, now: now, defaults: defaults) != nil else { return false }

        // Widget logs may still be waiting, and the plan should count them.
        widgets.importPending(into: context, now: now)
        context.insert(WaterEntry(milliliters: milliliters, consumedAt: now, updatedAt: now))
        do {
            try context.save()
        } catch {
            print("Warning: Could not save water from a reminder: \(error)")
            return false
        }
        let profiles = (try? context.fetch(FetchDescriptor<UserProfile>())) ?? []
        if let profile = ProfileStore.best(in: profiles) {
            widgets.publish(
                from: context,
                profile: profile,
                activeCalories: profile.useHealthSync ? activeCalories(now: now, defaults: defaults) : 0,
                units: BodyUnits.resolve(defaults.string(forKey: BodyUnits.defaultsKey)),
                weather: DayWeather.cached(on: now, defaults: defaults),
                now: now
            )
        }
        await refresh(context: context, manager: manager, now: now, defaults: defaults)
        return true
    }
}
