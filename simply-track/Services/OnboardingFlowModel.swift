import Foundation
import Observation

/// The answers given during setup, held until the flow finishes. Nothing here writes to the store;
/// `OnboardingCompletion` does.
@MainActor
@Observable
final class OnboardingFlowModel: Identifiable {
    // See "Main-actor classes" in AGENTS.md.
    nonisolated deinit {}

    enum Mode: Equatable {
        /// First launch on a new install.
        case firstRun
        /// Settings › Privacy & Sync › Run Setup Again.
        case rerun
        /// Home's Personalize Target, after setup was skipped.
        case personalize
        /// After a restore from iCloud: the body details and permissions, which iCloud doesn't carry.
        case restored
    }

    /// Where an optional permission stands on the last step.
    enum Permission: Equatable {
        case undecided
        case on
        case notNow
        case refused(String)
    }

    let mode: Mode

    var units: BodyUnits
    var sex: BiologicalSex?
    var age: Int?
    var heightCm: Double?
    var weightKg: Double?
    var activityMultiplier = ActivityLevel.lightlyActive.multiplier
    var goal = NutritionGoal.maintain
    var pace = WeightLossPace.onePoundPerWeek

    private(set) var usesOwnNumber = false
    var ownNumberText = ""

    var health = Permission.undecided
    var reminder = Permission.undecided
    var includeActiveCalories = false
    var iCloudSync = false

    /// Set on first run while the welcome step asks iCloud for earlier data. Nil until it answers.
    var hasICloudData: Bool?

    private(set) var equation = TDEEEquation.mifflinStJeor
    private var leanBodyMassKg: Double?
    /// The target shown when the flow opened on a profile that already has one. Targets are written only
    /// if the number on screen has moved from it, so running setup again doesn't reset anything.
    private var openingDailyTarget: Int?

    init(
        mode: Mode,
        profile: UserProfile? = nil,
        units: BodyUnits? = nil,
        hasHealthAccess: Bool = false,
        iCloudSync: Bool = false
    ) {
        self.mode = mode
        self.units = units ?? BodyUnits.resolve(UserDefaults.standard.string(forKey: BodyUnits.defaultsKey))
        self.iCloudSync = iCloudSync
        if let profile, mode != .firstRun {
            prefill(from: profile, hasHealthAccess: hasHealthAccess)
        }
    }

    private func prefill(from profile: UserProfile, hasHealthAccess: Bool) {
        // Default body values were never entered, so they stay "Choose" instead of posing as answers.
        if !ProfileStore.hasDefaultBody(profile) {
            sex = profile.biologicalSex
            age = profile.age
            heightCm = profile.heightCm
            weightKg = profile.weightKg
        }
        activityMultiplier = profile.activityMultiplier
        goal = profile.nutritionGoal
        pace = profile.weightLossPace
        equation = profile.tdeeEquation
        leanBodyMassKg = profile.leanBodyMassKg
        includeActiveCalories = profile.includeActiveCaloriesInMax
        health = profile.useHealthSync && hasHealthAccess ? .on : .undecided
        reminder = profile.enableReminders ? .on : .undecided

        guard mode == .rerun || mode == .restored else { return }
        let followsEstimate = draftProfile.map { abs($0.recommendedDailyTarget() - profile.dailyCalorieTarget) < 10 }
        if followsEstimate != true {
            usesOwnNumber = true
            ownNumberText = String(Int(profile.dailyCalorieTarget.rounded()))
        }
        openingDailyTarget = dailyTarget.map(Int.init)
    }

    // MARK: - About you

    var missingFields: [String] {
        var fields: [String] = []
        if sex == nil { fields.append("sex") }
        if age == nil { fields.append("age") }
        if heightCm == nil { fields.append("height") }
        if weightKg == nil { fields.append("weight") }
        return fields
    }

    /// With a target already set, setup can go on without the body answers and keep it.
    var canContinueFromAboutYou: Bool {
        missingFields.isEmpty || openingDailyTarget != nil
    }

    var missingMessage: String? {
        guard !canContinueFromAboutYou, let last = missingFields.last else { return nil }
        let rest = missingFields.dropLast().joined(separator: ", ")
        return "Choose \(rest.isEmpty ? last : "\(rest) and \(last)") to continue."
    }

    /// Takes over what Apple Health had and leaves the rest as it is.
    func fill(from health: HealthBodyValues) {
        sex = health.sex ?? sex
        age = health.age ?? age
        heightCm = health.heightCm ?? heightCm
        weightKg = health.weightKg ?? weightKg
    }

    // MARK: - Target

    /// An unsaved profile holding the answers, so the math stays in the model.
    private var draftProfile: UserProfile? {
        guard let sex, let age, let heightCm, let weightKg else { return nil }
        return UserProfile(
            age: age,
            sexRawValue: sex.rawValue,
            heightCm: heightCm,
            weightKg: weightKg,
            activityMultiplier: activityMultiplier,
            nutritionGoalRawValue: goal.rawValue,
            weightLossPaceRawValue: pace.rawValue,
            tdeeEquationRawValue: equation.rawValue,
            leanBodyMassKg: leanBodyMassKg,
            useHealthSync: false
        )
    }

    var estimatedBMR: Double? {
        draftProfile?.estimatedBMR()
    }

    /// The recommended target to the nearest 10, within what Settings accepts.
    var estimatedDailyTarget: Double? {
        draftProfile.map {
            let rounded = ($0.recommendedDailyTarget() / 10).rounded() * 10
            return min(max(rounded, TargetInput.dailyRange.lowerBound), TargetInput.dailyRange.upperBound)
        }
    }

    var showsOwnNumber: Bool {
        usesOwnNumber || estimatedDailyTarget == nil
    }

    /// Nil while the own-number field is empty.
    var dailyTarget: Double? {
        showsOwnNumber ? TargetInput.clamp(daily: ownNumberText) : estimatedDailyTarget
    }

    var weeklyTarget: Double? {
        dailyTarget.map { $0 * 7 }
    }

    func useOwnNumber() {
        ownNumberText = dailyTarget.map { String(Int($0)) } ?? ""
        usesOwnNumber = true
    }

    func useEstimate() {
        usesOwnNumber = false
    }

    // MARK: - Writing

    /// Writes the answers. Anything left unanswered stays as the profile has it.
    func commit(to profile: UserProfile) {
        if let sex { profile.biologicalSex = sex }
        if let age { profile.age = age }
        if let heightCm { profile.heightCm = heightCm }
        if let weightKg { profile.weightKg = weightKg }
        profile.activityMultiplier = activityMultiplier
        profile.nutritionGoal = goal
        profile.weightLossPace = pace

        if let dailyTarget, openingDailyTarget != Int(dailyTarget) {
            profile.dailyCalorieTarget = dailyTarget
            profile.weeklyCalorieTarget = dailyTarget * 7
        }

        commitPermissions(to: profile)
        profile.hasCompletedQuickStart = true
    }

    /// Skipping first-run setup: a starting target and nothing about the person.
    func commitSkip(to profile: UserProfile) {
        profile.dailyCalorieTarget = ProfileStore.startingDailyTarget
        profile.weeklyCalorieTarget = ProfileStore.startingWeeklyTarget
        commitPermissions(to: profile)
        profile.hasCompletedQuickStart = true
    }

    private func commitPermissions(to profile: UserProfile) {
        if health == .on {
            profile.useHealthSync = true
            profile.includeActiveCaloriesInMax = includeActiveCalories
        }
        if reminder == .on {
            profile.enableReminders = true
        }
    }
}
