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
        // A new install has nothing in it, so this only guards against setup showing where it shouldn't.
        let hasEarlierData = ProfileStore.hasOwnData(current)

        if !hasEarlierData {
            if skipped {
                model.commitSkip(to: current)
            } else {
                model.commit(to: current)
            }
        } else if !skipped {
            // Keep what was there and add the answers beside it.
            let profile = UserProfile(useHealthSync: false)
            context.insert(profile)
            model.commit(to: profile)
        }
        save(context)
        if !skipped {
            SettingsSync.recordSetup(at: now, defaults: defaults)
        }

        defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        defaults.set(skipped && !hasEarlierData, forKey: OnboardingGate.startingTargetKey)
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

    /// The profile a restore starts from: this device's own, with the targets and settings that arrived.
    static func adoptRestoredSettings(context: ModelContext, defaults: UserDefaults = .standard) -> UserProfile {
        let profile = ProfileStore.current(in: context)
        SettingsSync.reconcile(in: context, defaults: defaults)
        return profile
    }

    /// The end of a restore. `model` is nil when the user went on before anything arrived; then the target is
    /// a placeholder that gives way to the real one when it comes.
    static func finishRestore(
        _ model: OnboardingFlowModel?,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now
    ) {
        let profile = ProfileStore.current(in: context)
        if let model {
            model.commit(to: profile)
            defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        } else {
            OnboardingFlowModel(mode: .firstRun).commitSkip(to: profile)
        }
        save(context)

        defaults.set(model == nil, forKey: OnboardingGate.startingTargetKey)
        defaults.set(true, forKey: OnboardingGate.asksForBodyKey)
        FirstUseDay.record(now, defaults: defaults)
        OnboardingGate.markDone(defaults: defaults)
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
