import Foundation
import SwiftData

/// The one place a `UserProfile` is chosen, created and de-duplicated.
///
/// Older builds could insert several profiles on first launch, and iCloud can bring a second one in from
/// another device. The store picks the best one and deletes another only when nothing would be lost.
enum ProfileStore {
    /// What a profile holds when nobody has set a target: the Mifflin-St Jeor TDEE of the init defaults.
    static let factoryDailyTarget = 2335.78125
    /// What skipping setup writes.
    static let startingDailyTarget = 2_000.0
    static let startingWeeklyTarget = 14_000.0

    // MARK: - What a profile holds

    /// True when age, sex, height and weight are still the init defaults, so nobody has entered them.
    static func hasDefaultBody(_ profile: UserProfile) -> Bool {
        profile.age == 30
            && profile.sexRawValue == BiologicalSex.male.rawValue
            && isClose(profile.heightCm, 175)
            && isClose(profile.weightKg, 75)
    }

    private static func hasDefaultMetabolismAndGoal(_ profile: UserProfile) -> Bool {
        hasDefaultBody(profile)
            && isClose(profile.activityMultiplier, 1.375, tolerance: 0.0001)
            && profile.nutritionGoalRawValue == NutritionGoal.maintain.rawValue
            && profile.weightLossPaceRawValue == WeightLossPace.onePoundPerWeek.rawValue
            && (profile.tdeeEquationRawValue ?? TDEEEquation.mifflinStJeor.rawValue) == TDEEEquation.mifflinStJeor.rawValue
            && profile.leanBodyMassKg == nil
    }

    private static func hasFactoryTargets(_ profile: UserProfile) -> Bool {
        (isClose(profile.dailyCalorieTarget, 0) || isClose(profile.dailyCalorieTarget, factoryDailyTarget))
            && (isClose(profile.weeklyCalorieTarget, 0) || isClose(profile.weeklyCalorieTarget, factoryDailyTarget * 7))
    }

    private static func hasStartingTargets(_ profile: UserProfile) -> Bool {
        isClose(profile.dailyCalorieTarget, startingDailyTarget)
            && isClose(profile.weeklyCalorieTarget, startingWeeklyTarget)
    }

    /// True when the profile holds something a person entered: body, goal or their own targets.
    static func hasOwnData(_ profile: UserProfile) -> Bool {
        !hasDefaultMetabolismAndGoal(profile) || !(hasFactoryTargets(profile) || hasStartingTargets(profile))
    }

    private static func isClose(_ lhs: Double, _ rhs: Double, tolerance: Double = 0.5) -> Bool {
        abs(lhs - rhs) < tolerance
    }

    // MARK: - Choosing

    /// Entered data outranks a finished setup, which outranks settings someone switched.
    /// `useHealthSync` is left out: older builds defaulted it on and this one defaults it off, so it
    /// says nothing about which profile the person used.
    private static func score(_ profile: UserProfile) -> Int {
        var score = 0
        if hasOwnData(profile) { score += 100_000 }
        if profile.hasCompletedQuickStart { score += 10_000 }
        if profile.enableReminders { score += 1_000 }
        if profile.includeActiveCaloriesInMax { score += 100 }
        if profile.tracksWater { score += 50 }
        if !profile.autoSaveToCatalog { score += 10 }
        if !hasFactoryTargets(profile) { score += 1 }
        return score
    }

    /// The profile to show and edit. Ties keep the first one, which is the one earlier builds showed.
    /// Two finished profiles are ordered by ID instead, so every device picks the same one.
    static func best(in profiles: [UserProfile]) -> UserProfile? {
        guard var best = profiles.first else { return nil }
        for candidate in profiles.dropFirst() {
            let candidateScore = score(candidate)
            let bestScore = score(best)
            let winsTie = candidateScore == bestScore
                && candidate.hasCompletedQuickStart
                && candidate.id.uuidString < best.id.uuidString
            if candidateScore > bestScore || winsTie {
                best = candidate
            }
        }
        return best
    }

    /// True only when deleting `loser` cannot lose anything: it holds nothing a person entered, no
    /// setting is switched in it that `winner` doesn't also have, and `winner` holds its water choices.
    static func isRedundant(_ loser: UserProfile, keeping winner: UserProfile) -> Bool {
        guard hasDefaultMetabolismAndGoal(loser) else { return false }

        let sameTargets = isClose(loser.dailyCalorieTarget, winner.dailyCalorieTarget)
            && isClose(loser.weeklyCalorieTarget, winner.weeklyCalorieTarget)

        return (hasFactoryTargets(loser) || sameTargets)
            && (!loser.hasCompletedQuickStart || winner.hasCompletedQuickStart)
            && (!loser.useHealthSync || winner.useHealthSync)
            && (!loser.enableReminders || winner.enableReminders)
            && (!loser.includeActiveCaloriesInMax || winner.includeActiveCaloriesInMax)
            && (loser.autoSaveToCatalog || !winner.autoSaveToCatalog)
            && keepsWaterChoices(of: loser, in: winner)
    }

    /// True when every water field in `loser` is either the default or the same in `winner`.
    private static func keepsWaterChoices(of loser: UserProfile, in winner: UserProfile) -> Bool {
        (!loser.tracksWater || winner.tracksWater)
            && (loser.customWaterTargetMl == nil || loser.customWaterTargetMl == winner.customWaterTargetMl)
            && (loser.waterClimate == .mild || loser.waterClimateRawValue == winner.waterClimateRawValue)
            && (loser.sweatLevel == .typical || loser.sweatLevelRawValue == winner.sweatLevelRawValue)
            && (!loser.adjustsWaterForActivity || winner.adjustsWaterForActivity)
            && (!loser.adjustsWaterForWeather || winner.adjustsWaterForWeather)
    }

    // MARK: - Store

    /// Removes redundant profiles and returns the one to use. Never creates one.
    @discardableResult
    static func deduplicate(in context: ModelContext) -> UserProfile? {
        guard let profiles = try? context.fetch(FetchDescriptor<UserProfile>()),
              let winner = best(in: profiles) else {
            return nil
        }

        let redundant = profiles.filter { $0 !== winner && isRedundant($0, keeping: winner) }
        if !redundant.isEmpty {
            redundant.forEach(context.delete)
            save(context)
        }
        return winner
    }

    /// The profile to use, creating one if the store has none. New profiles start with Health sync off
    /// unless this device already had Health access.
    @discardableResult
    static func current(in context: ModelContext, newProfileUsesHealth: Bool = false) -> UserProfile {
        if let existing = deduplicate(in: context) { return existing }

        let profile = UserProfile(useHealthSync: newProfileUsesHealth)
        context.insert(profile)
        save(context)
        return profile
    }

    private static func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            print("Warning: Could not save the profile: \(error)")
        }
    }
}
