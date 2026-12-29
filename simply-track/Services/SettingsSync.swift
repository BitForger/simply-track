import SwiftData
import SwiftUI

/// The targets and settings that may go to iCloud. Age, sex, height, weight and lean body mass are left out on
/// purpose, and so is `useHealthSync`, because Health permission belongs to each device.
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

    /// Three-way merge: what changed here since `base` stays, and everything else follows `remote`. So two
    /// devices that each change a different setting both keep their change.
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

    /// True for what a new profile or a skipped setup holds. It isn't anyone's choice, so it's never sent and
    /// never wins over settings that arrive.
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

/// Keeps the profile's targets and settings the same on every device with iCloud sync on.
///
/// The profile on the device is always the one the app reads. `SyncedSettings` is only its copy in iCloud, so
/// with iCloud off, or before anything arrives, the app has everything it needs.
@MainActor
enum SettingsSync {
    /// What the profile and iCloud last agreed on, on this device.
    static let baselineKey = "settingsSyncBaseline"
    /// When targets were last set up here before this device had a baseline.
    static let setupDateKey = "settingsSyncSetupDate"

    /// Setup answers given just now win over older settings that are already in iCloud.
    static func recordSetup(at date: Date = .now, defaults: UserDefaults = .standard) {
        defaults.set(date.timeIntervalSinceReferenceDate, forKey: setupDateKey)
        defaults.removeObject(forKey: baselineKey)
    }

    /// The newest edit. Settings nobody has edited since sync was turned on tie, and then the first device's stay.
    /// Every device picks the same one. Extra records are harmless and are left alone.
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

    /// Call only while iCloud sync is on.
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
                    // Never older than what it replaces, even if another device's clock runs ahead.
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
                // The placeholder gave way to a real target.
                defaults.set(false, forKey: OnboardingGate.startingTargetKey)
                defaults.set(true, forKey: OnboardingGate.asksForBodyKey)
            }
        } catch {
            // Nothing is recorded as agreed, so the next change or launch tries again.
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
        // This device joins. Its own settings win only if they were set up after the last change in iCloud.
        guard !local.isUntouched, let setupDate = setupDate(defaults), setupDate > remoteDate else { return remote }
        return local
    }

    private static func setupDate(_ defaults: UserDefaults) -> Date? {
        guard defaults.object(forKey: setupDateKey) != nil else { return nil }
        return Date(timeIntervalSinceReferenceDate: defaults.double(forKey: setupDateKey))
    }
}

/// Runs `SettingsSync` when either side changes, and never while iCloud sync is off.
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
            // Typing a target or turning a wheel changes the profile many times.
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
