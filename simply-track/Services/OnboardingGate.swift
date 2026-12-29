import Foundation
import SwiftData

struct OnboardingSignals: Equatable {
    var onboardingDone = false
    var interrupted = false
    var quickStartDone = false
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

enum OnboardingGate {
    static let doneKey = "onboarding.v1.done"
    static let pendingKey = "onboarding.v1.pending"
    static let startingTargetKey = "onboarding.v1.startingTarget"
    static let asksForBodyKey = "onboarding.v1.asksForBody"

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
        if signals.interrupted { return .show }
        if signals.ranBefore || signals.hasEntries || signals.hasYourFoods || signals.hasWater || signals.hasDishes {
            return .skip
        }
        return .show
    }

    static func signals(in context: ModelContext, defaults: UserDefaults) throws -> OnboardingSignals {
        let profiles = try context.fetch(FetchDescriptor<UserProfile>())
        let userFoods = FetchDescriptor<FoodCatalogItem>(predicate: #Predicate { $0.isUserAdded })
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
