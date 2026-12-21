import Foundation
import SwiftData

/// Writes a finished or skipped setup to the store.
@MainActor
enum OnboardingCompletion {
    static func finishFirstRun(
        _ model: OnboardingFlowModel,
        skipped: Bool,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) {
        let current = ProfileStore.current(in: context)
        // A new install has nothing in it, so entered data here arrived from iCloud during setup.
        let arrivedFromElsewhere = ProfileStore.hasOwnData(current)

        if !arrivedFromElsewhere {
            if skipped {
                model.commitSkip(to: current)
            } else {
                model.commit(to: current)
            }
        } else if !skipped {
            // Keep what arrived and add the answers beside it.
            let profile = UserProfile(useHealthSync: false)
            context.insert(profile)
            model.commit(to: profile)
        }
        save(context)

        defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        defaults.set(skipped && !arrivedFromElsewhere, forKey: OnboardingGate.startingTargetKey)
        FirstUseDay.record(now, defaults: defaults)
        OnboardingGate.markDone(defaults: defaults)
    }

    /// Run Setup Again and Personalize Target, on a profile that exists.
    static func finishAgain(
        _ model: OnboardingFlowModel,
        context: ModelContext,
        defaults: UserDefaults = .standard
    ) {
        model.commit(to: ProfileStore.current(in: context))
        save(context)

        defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        defaults.set(false, forKey: OnboardingGate.startingTargetKey)
    }

    /// Whether a restore has brought enough back to show Home.
    static func restoreHasArrived(profiles: [UserProfile], hasEntries: Bool) -> Bool {
        hasEntries && profiles.contains { $0.hasCompletedQuickStart || $0.dailyCalorieTarget > 0 }
    }

    private static func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            // The main context autosaves, so the answers get another chance.
            print("Warning: Could not save setup: \(error)")
        }
    }
}
