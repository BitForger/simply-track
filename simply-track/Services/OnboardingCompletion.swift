import Foundation
import SwiftData

@MainActor
enum OnboardingCompletion {
    typealias Save = (ModelContext) throws -> Void

    static func finishFirstRun(
        _ model: OnboardingFlowModel,
        skipped: Bool,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now,
        save: Save = { try $0.save() }
    ) throws {
        let current = ProfileStore.current(in: context)
        let hasEarlierData = ProfileStore.hasOwnData(current)

        try apply(in: context, save: save) {
            if !hasEarlierData {
                if skipped {
                    model.commitSkip(to: current)
                } else {
                    model.commit(to: current)
                }
            } else if !skipped {
                let profile = UserProfile(useHealthSync: false)
                context.insert(profile)
                model.commit(to: profile)
            }
        }
        if !skipped {
            SettingsSync.recordSetup(at: now, defaults: defaults)
        }

        defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        defaults.set(skipped && !hasEarlierData, forKey: OnboardingGate.startingTargetKey)
        FirstUseDay.record(now, defaults: defaults)
        OnboardingGate.markDone(defaults: defaults)
    }

    static func finishAgain(
        _ model: OnboardingFlowModel,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        save: Save = { try $0.save() }
    ) throws {
        let profile = ProfileStore.current(in: context)
        try apply(in: context, save: save) { model.commit(to: profile) }

        defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        defaults.set(false, forKey: OnboardingGate.startingTargetKey)
    }

    static func adoptRestoredSettings(context: ModelContext, defaults: UserDefaults = .standard) -> UserProfile {
        let profile = ProfileStore.current(in: context)
        SettingsSync.reconcile(in: context, defaults: defaults)
        return profile
    }

    static func finishRestore(
        _ model: OnboardingFlowModel?,
        context: ModelContext,
        defaults: UserDefaults = .standard,
        now: Date = .now,
        save: Save = { try $0.save() }
    ) throws {
        let profile = ProfileStore.current(in: context)
        try apply(in: context, save: save) {
            if let model {
                model.commit(to: profile)
            } else {
                OnboardingFlowModel(mode: .firstRun).commitSkip(to: profile)
            }
        }

        if let model {
            defaults.set(model.units.rawValue, forKey: BodyUnits.defaultsKey)
        }
        defaults.set(model == nil, forKey: OnboardingGate.startingTargetKey)
        defaults.set(true, forKey: OnboardingGate.asksForBodyKey)
        FirstUseDay.record(now, defaults: defaults)
        OnboardingGate.markDone(defaults: defaults)
    }

    private static func apply(in context: ModelContext, save: Save, _ answers: () -> Void) throws {
        try save(context)
        answers()
        do {
            try save(context)
        } catch {
            context.rollback()
            _ = try? context.fetch(FetchDescriptor<UserProfile>())
            throw error
        }
    }
}
