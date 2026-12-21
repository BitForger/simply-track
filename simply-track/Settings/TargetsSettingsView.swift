import SwiftUI
import SwiftData

/// Settings › Targets: daily and weekly calories, goal, recommendations and the active-calories bonus.
struct TargetsSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SettingsSaveController.self) private var saveController

    let profile: UserProfile

    @State private var dailyTargetInput = ""
    @State private var weeklyTargetInput = ""
    @FocusState private var focusedTargetField: TargetField?
    @ScaledMetric(relativeTo: .body) private var targetFieldWidth: CGFloat = 100
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""

    private enum TargetField {
        case daily, weekly
    }

    private var dailyTargetTextBinding: Binding<String> {
        Binding(
            get: { dailyTargetInput },
            set: { dailyTargetInput = TargetInput.sanitize($0) }
        )
    }

    private var weeklyTargetTextBinding: Binding<String> {
        Binding(
            get: { weeklyTargetInput },
            set: { weeklyTargetInput = TargetInput.sanitize($0) }
        )
    }

    private var burnAdjustmentMultiplier: Double {
        profile.nutritionGoal == .loseWeight ? 0.8 : 1.0
    }

    private var burnAdjustmentSummary: String {
        let percent = Int((burnAdjustmentMultiplier * 100).rounded())
        return "Adjusted max = base target + \(percent)% of active calories burned (today/week so far)."
    }

    var body: some View {
        @Bindable var saveController = saveController

        Form {
            Section("Your Targets") {
                LabeledContent("Daily target") {
                    HStack(spacing: 8) {
                        TextField("2,000", text: dailyTargetTextBinding)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedTargetField, equals: .daily)
                            .frame(minWidth: 80, idealWidth: targetFieldWidth, maxWidth: 200)
                        Text("cal")
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent("Weekly target") {
                    HStack(spacing: 8) {
                        TextField("14,000", text: weeklyTargetTextBinding)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($focusedTargetField, equals: .weekly)
                            .frame(minWidth: 80, idealWidth: targetFieldWidth, maxWidth: 200)
                        Text("cal")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .pasaRowBackground()

            Section("Goal") {
                Picker(
                    "Goal",
                    selection: Binding(
                        get: { profile.nutritionGoal },
                        set: { profile.nutritionGoal = $0 }
                    )
                ) {
                    ForEach(NutritionGoal.allCases) { goal in
                        Text(goal.title).tag(goal)
                    }
                }

                if profile.nutritionGoal == .loseWeight {
                    Picker(
                        "Weekly loss pace",
                        selection: Binding(
                            get: { profile.weightLossPace },
                            set: { profile.weightLossPace = $0 }
                        )
                    ) {
                        ForEach(WeightLossPace.allCases) { pace in
                            Text(pace.title(for: BodyUnits.resolve(storedUnits))).tag(pace)
                        }
                    }
                }
            }
            .pasaRowBackground()

            Section {
                LabeledContent("Recommended daily") {
                    Text("\(Int(profile.recommendedDailyTarget())) cal")
                        .foregroundStyle(.secondary)
                }

                LabeledContent("Recommended weekly") {
                    Text("\(Int(profile.recommendedWeeklyTarget())) cal")
                        .foregroundStyle(.secondary)
                }

                Button("Use Recommended Targets") {
                    profile.dailyCalorieTarget = profile.recommendedDailyTarget()
                    profile.weeklyCalorieTarget = profile.recommendedWeeklyTarget()
                    dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
                    weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
                    saveController.commitNow(modelContext)
                }
            } header: {
                Text("Recommendations")
            } footer: {
                Text("Based on your profile and TDEE equation.")
            }
            .pasaRowBackground()

            Section {
                Toggle("Adjust max with active calories burned", isOn: Binding(
                    get: { profile.includeActiveCaloriesInMax },
                    set: { profile.includeActiveCaloriesInMax = $0 }
                ))
            } header: {
                Text("Active Calories")
            } footer: {
                Text(burnAdjustmentSummary)
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .navigationTitle("Targets")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if focusedTargetField != nil {
                    Button("Done") {
                        commitTargetFieldEdits()
                        focusedTargetField = nil
                    }
                }
            }
        }
        .onAppear {
            dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
            weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
        }
        .onDisappear {
            // Tapping Back with a field still focused skips the focus change, so commit the text here.
            if hasUncommittedTargetEdits { commitTargetFieldEdits() }
            saveController.flush(modelContext)
        }
        .onChange(of: focusedTargetField) { oldValue, newValue in
            if oldValue != nil && newValue == nil {
                commitTargetFieldEdits()
            }
            if newValue == .daily {
                dailyTargetInput = TargetInput.sanitize(dailyTargetInput)
            }
            if newValue == .weekly {
                weeklyTargetInput = TargetInput.sanitize(weeklyTargetInput)
            }
        }
        .onChange(of: profile.dailyCalorieTarget) { _, newValue in
            if focusedTargetField != .daily {
                dailyTargetInput = formattedCalories(newValue)
            }
        }
        .onChange(of: profile.weeklyCalorieTarget) { _, newValue in
            if focusedTargetField != .weekly {
                weeklyTargetInput = formattedCalories(newValue)
            }
        }
        .onChange(of: profile.nutritionGoal) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.weightLossPace) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.includeActiveCaloriesInMax) { _, _ in saveController.scheduleSave(modelContext) }
        .alert("Couldn't Save Settings", isPresented: $saveController.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveController.saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
    }

    private var hasUncommittedTargetEdits: Bool {
        dailyTargetInput != formattedCalories(profile.dailyCalorieTarget)
            || weeklyTargetInput != formattedCalories(profile.weeklyCalorieTarget)
    }

    private func commitTargetFieldEdits() {
        if let daily = TargetInput.clamp(daily: dailyTargetInput) {
            profile.dailyCalorieTarget = daily
            dailyTargetInput = formattedCalories(daily)
        } else {
            dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
        }

        if let weekly = TargetInput.clamp(weekly: weeklyTargetInput) {
            profile.weeklyCalorieTarget = weekly
            weeklyTargetInput = formattedCalories(weekly)
        } else {
            weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
        }

        // An explicit edit saves right away instead of waiting for the debounce.
        saveController.commitNow(modelContext)
    }

    private func formattedCalories(_ value: Double) -> String {
        Self.calorieNumberFormatter.string(from: NSNumber(value: Int(value.rounded()))) ?? "\(Int(value.rounded()))"
    }

    private static let calorieNumberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = Locale.current.groupingSeparator
        formatter.usesGroupingSeparator = true
        formatter.maximumFractionDigits = 0
        return formatter
    }()
}
