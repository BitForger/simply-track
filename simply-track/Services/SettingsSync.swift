import SwiftData
import SwiftUI

nonisolated struct SharedSettingsValues: Codable, Equatable {
    var dailyCalorieTarget: Double
    var weeklyCalorieTarget: Double
    var activityMultiplier: Double
    var nutritionGoalRawValue: String
    var weightLossPaceRawValue: String
    var tdeeEquationRawValue: String
    var includeActiveCaloriesInMax: Bool
    var autoSaveToCatalog: Bool
    var enableReminders: Bool
    var tracksWater: Bool
    var customWaterTargetMl: Double?
    var waterClimateRawValue: String
    var sweatLevelRawValue: String
    var adjustsWaterForActivity: Bool
    var adjustsWaterForWeather: Bool

    func merged(base: Self, remote: Self) -> Self {
        var result = remote
        func keep<Value: Equatable>(_ field: WritableKeyPath<Self, Value>) {
            if self[keyPath: field] != base[keyPath: field] { result[keyPath: field] = self[keyPath: field] }
        }
        keep(\.dailyCalorieTarget)
        keep(\.weeklyCalorieTarget)
        keep(\.activityMultiplier)
        keep(\.nutritionGoalRawValue)
        keep(\.weightLossPaceRawValue)
        keep(\.tdeeEquationRawValue)
        keep(\.includeActiveCaloriesInMax)
        keep(\.autoSaveToCatalog)
        keep(\.enableReminders)
        keep(\.tracksWater)
        keep(\.customWaterTargetMl)
        keep(\.waterClimateRawValue)
        keep(\.sweatLevelRawValue)
        keep(\.adjustsWaterForActivity)
        keep(\.adjustsWaterForWeather)
        return result
    }
}

extension SharedSettingsValues {
    init(_ profile: UserProfile) {
        self.init(
            dailyCalorieTarget: profile.dailyCalorieTarget,
            weeklyCalorieTarget: profile.weeklyCalorieTarget,
            activityMultiplier: profile.activityMultiplier,
            nutritionGoalRawValue: profile.nutritionGoalRawValue,
            weightLossPaceRawValue: profile.weightLossPaceRawValue,
            tdeeEquationRawValue: profile.tdeeEquation.rawValue,
            includeActiveCaloriesInMax: profile.includeActiveCaloriesInMax,
            autoSaveToCatalog: profile.autoSaveToCatalog,
            enableReminders: profile.enableReminders,
            tracksWater: profile.tracksWater,
            customWaterTargetMl: profile.customWaterTargetMl,
            waterClimateRawValue: profile.waterClimateRawValue,
            sweatLevelRawValue: profile.sweatLevelRawValue,
            adjustsWaterForActivity: profile.adjustsWaterForActivity,
            adjustsWaterForWeather: profile.adjustsWaterForWeather
        )
    }

    init(_ record: SyncedSettings) {
        self.init(
            dailyCalorieTarget: record.dailyCalorieTarget,
            weeklyCalorieTarget: record.weeklyCalorieTarget,
            activityMultiplier: record.activityMultiplier,
            nutritionGoalRawValue: record.nutritionGoalRawValue,
            weightLossPaceRawValue: record.weightLossPaceRawValue,
            tdeeEquationRawValue: record.tdeeEquationRawValue,
            includeActiveCaloriesInMax: record.includeActiveCaloriesInMax,
            autoSaveToCatalog: record.autoSaveToCatalog,
            enableReminders: record.enableReminders,
            tracksWater: record.tracksWater,
            customWaterTargetMl: record.customWaterTargetMl,
            waterClimateRawValue: record.waterClimateRawValue,
            sweatLevelRawValue: record.sweatLevelRawValue,
            adjustsWaterForActivity: record.adjustsWaterForActivity,
            adjustsWaterForWeather: record.adjustsWaterForWeather
        )
    }

    func write(to profile: UserProfile) {
        profile.dailyCalorieTarget = dailyCalorieTarget
        profile.weeklyCalorieTarget = weeklyCalorieTarget
        profile.activityMultiplier = activityMultiplier
        profile.nutritionGoalRawValue = nutritionGoalRawValue
        profile.weightLossPaceRawValue = weightLossPaceRawValue
        profile.tdeeEquationRawValue = tdeeEquationRawValue
        profile.includeActiveCaloriesInMax = includeActiveCaloriesInMax
        profile.autoSaveToCatalog = autoSaveToCatalog
        profile.enableReminders = enableReminders
        profile.tracksWater = tracksWater
        profile.customWaterTargetMl = customWaterTargetMl
        profile.waterClimateRawValue = waterClimateRawValue
        profile.sweatLevelRawValue = sweatLevelRawValue
        profile.adjustsWaterForActivity = adjustsWaterForActivity
        profile.adjustsWaterForWeather = adjustsWaterForWeather
    }

    func write(to record: SyncedSettings) {
        record.dailyCalorieTarget = dailyCalorieTarget
        record.weeklyCalorieTarget = weeklyCalorieTarget
        record.activityMultiplier = activityMultiplier
        record.nutritionGoalRawValue = nutritionGoalRawValue
        record.weightLossPaceRawValue = weightLossPaceRawValue
        record.tdeeEquationRawValue = tdeeEquationRawValue
        record.includeActiveCaloriesInMax = includeActiveCaloriesInMax
        record.autoSaveToCatalog = autoSaveToCatalog
        record.enableReminders = enableReminders
        record.tracksWater = tracksWater
        record.customWaterTargetMl = customWaterTargetMl
        record.waterClimateRawValue = waterClimateRawValue
        record.sweatLevelRawValue = sweatLevelRawValue
        record.adjustsWaterForActivity = adjustsWaterForActivity
        record.adjustsWaterForWeather = adjustsWaterForWeather
    }

    var isUntouched: Bool {
        for (daily, weekly) in [
            (ProfileStore.startingDailyTarget, ProfileStore.startingWeeklyTarget),
            (ProfileStore.factoryDailyTarget, ProfileStore.factoryDailyTarget * 7),
            (0, 0)
        ] {
            let profile = UserProfile(dailyCalorieTarget: daily, weeklyCalorieTarget: weekly)
            if self == SharedSettingsValues(profile) { return true }
        }
        return false
    }
}

@MainActor
enum SettingsSync {
    static let baselineKey = "settingsSyncBaseline"
    static let setupDateKey = "settingsSyncSetupDate"

    static func recordSetup(at date: Date = .now, defaults: UserDefaults = .standard) {
        defaults.set(date.timeIntervalSinceReferenceDate, forKey: setupDateKey)
        defaults.removeObject(forKey: baselineKey)
    }

    static func newest(of records: [SyncedSettings]) -> SyncedSettings? {
        records.min {
            if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    static func hasArrived(in context: ModelContext) -> Bool {
        ((try? context.fetchCount(FetchDescriptor<SyncedSettings>())) ?? 0) > 0
    }

    static func reconcile(in context: ModelContext, defaults: UserDefaults = .standard, now: Date = .now) {
        do {
            guard let profile = ProfileStore.best(in: try context.fetch(FetchDescriptor<UserProfile>())) else { return }
            let record = newest(of: try context.fetch(FetchDescriptor<SyncedSettings>()))
            let local = SharedSettingsValues(profile)
            let base = defaults.data(forKey: baselineKey).flatMap { try? JSONDecoder().decode(SharedSettingsValues.self, from: $0) }

            let result: SharedSettingsValues
            if let record {
                result = resolve(local: local, base: base, remote: SharedSettingsValues(record), remoteDate: record.updatedAt, defaults: defaults)
                if result != SharedSettingsValues(record) {
                    result.write(to: record)
                    record.updatedAt = max(now, record.updatedAt.addingTimeInterval(1))
                }
                if result != local {
                    result.write(to: profile)
                }
                if !profile.hasCompletedQuickStart { profile.hasCompletedQuickStart = true }
            } else {
                guard !local.isUntouched else { return }
                result = local
                let new = SyncedSettings(createdAt: now, updatedAt: setupDate(defaults) ?? .distantPast)
                local.write(to: new)
                context.insert(new)
            }

            if context.hasChanges { try context.save() }
            defaults.set(try JSONEncoder().encode(result), forKey: baselineKey)
            if result != local, defaults.bool(forKey: OnboardingGate.startingTargetKey) {
                defaults.set(false, forKey: OnboardingGate.startingTargetKey)
                defaults.set(true, forKey: OnboardingGate.asksForBodyKey)
            }
        } catch {
            print("Warning: Could not sync settings: \(error)")
        }
    }

    private static func resolve(
        local: SharedSettingsValues,
        base: SharedSettingsValues?,
        remote: SharedSettingsValues,
        remoteDate: Date,
        defaults: UserDefaults
    ) -> SharedSettingsValues {
        if let base { return local.merged(base: base, remote: remote) }
        guard !local.isUntouched, let setupDate = setupDate(defaults), setupDate > remoteDate else { return remote }
        return local
    }

    private static func setupDate(_ defaults: UserDefaults) -> Date? {
        guard defaults.object(forKey: setupDateKey) != nil else { return nil }
        return Date(timeIntervalSinceReferenceDate: defaults.double(forKey: setupDateKey))
    }
}

private struct SettingsSyncModifier: ViewModifier {
    @Environment(\.modelContext) private var modelContext
    @Environment(PersistenceStatus.self) private var persistenceStatus
    @Query private var records: [SyncedSettings]

    let profile: UserProfile?

    private struct Inputs: Equatable {
        var isOn: Bool
        var local: SharedSettingsValues?
        var remote: SharedSettingsValues?
    }

    private var inputs: Inputs {
        Inputs(
            isOn: persistenceStatus.mode == .cloudKitBacked,
            local: profile.map { SharedSettingsValues($0) },
            remote: SettingsSync.newest(of: records).map { SharedSettingsValues($0) }
        )
    }

    func body(content: Content) -> some View {
        content.task(id: inputs) {
            guard inputs.isOn else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            SettingsSync.reconcile(in: modelContext)
        }
    }
}

extension View {
    func settingsSync(profile: UserProfile?) -> some View {
        modifier(SettingsSyncModifier(profile: profile))
    }
}
