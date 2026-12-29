import Foundation
import SwiftData

struct OnboardingSignals: Equatable {
    /// Setup was already decided on this device.
    var onboardingDone = false
    /// Setup was on screen and the app closed before it ended.
    var interrupted = false
    /// A profile finished setup, here or on another device.
    var quickStartDone = false
    /// An earlier build ran on this device.
    var ranBefore = false
    var hasEntries = false
    var hasYourFoods = false
    var hasWater = false
    var hasDishes = false
}

enum OnboardingDecision: Equatable {
    case show
    case skip
}

/// Decides whether first-launch setup appears. Anyone who has used Pasa never sees it.
enum OnboardingGate {
    static let doneKey = "onboarding.v1.done"
    static let pendingKey = "onboarding.v1.pending"
    /// Set when setup was skipped, so Home can say the target is a starting one.
    static let startingTargetKey = "onboarding.v1.startingTarget"
    /// Set when targets came from iCloud, which doesn't carry the body details. Until those are entered here,
    /// Home shows no estimates made from the default ones.
    static let asksForBodyKey = "onboarding.v1.asksForBody"

    /// Keys an earlier build may have written, on any version. One present means this isn't a new install.
    static let earlierBuildKeys = [
        LegacyProfilePreferencesMigrationService.markerKey,
        "lastHealthSyncSuccessAt",
        "lastHealthSyncError",
        "hasHealthKitAccess",
        "useCloudKitPersistence",
        "hasCompletedQuickStart",
        "useHealthSync",
        "useCloudKitSync",
        "enableReminders",
        "includeActiveCaloriesInMax",
        "autoSaveToCatalog"
    ]

    static func decide(_ signals: OnboardingSignals) -> OnboardingDecision {
        if signals.onboardingDone || signals.quickStartDone { return .skip }
        // An interrupted setup comes back. It can only have started on an install with no data, and by
        // now it may have written Health keys or pulled meals that would otherwise look like past use.
        if signals.interrupted { return .show }
        if signals.ranBefore || signals.hasEntries || signals.hasYourFoods || signals.hasWater || signals.hasDishes {
            return .skip
        }
        return .show
    }

    static func signals(in context: ModelContext, defaults: UserDefaults) throws -> OnboardingSignals {
        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        let userFoods = FetchDescriptor<FoodCatalogItem>(predicate: #Predicate { $0.isUserAdded })
        // Every earlier build seeded the catalog and created a profile on first launch.
        let hasStoredRows = try !profiles.isEmpty || context.fetchCount(FetchDescriptor<FoodCatalogItem>()) > 0

        return OnboardingSignals(
            onboardingDone: defaults.bool(forKey: doneKey),
            interrupted: defaults.bool(forKey: pendingKey),
            quickStartDone: profiles.contains { $0.hasCompletedQuickStart },
            ranBefore: hasStoredRows || earlierBuildKeys.contains { defaults.object(forKey: $0) != nil },
            hasEntries: try context.fetchCount(FetchDescriptor<FoodEntry>()) > 0,
            hasYourFoods: try context.fetchCount(userFoods) + context.fetchCount(FetchDescriptor<OnDeviceFood>()) > 0,
            hasWater: try context.fetchCount(FetchDescriptor<WaterEntry>()) > 0,
            hasDishes: try context.fetchCount(FetchDescriptor<Dish>()) > 0
        )
    }

    /// Runs the gate and remembers the answer. A store that can't be read skips setup, so it is never
    /// shown over data that might be there.
    static func evaluate(context: ModelContext, defaults: UserDefaults = .standard) -> OnboardingDecision {
        guard let signals = try? signals(in: context, defaults: defaults) else { return .skip }

        let decision = decide(signals)
        switch decision {
        case .show: defaults.set(true, forKey: pendingKey)
        case .skip: markDone(defaults: defaults)
        }
        return decision
    }

    static func markDone(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: doneKey)
        defaults.removeObject(forKey: pendingKey)
    }
}
