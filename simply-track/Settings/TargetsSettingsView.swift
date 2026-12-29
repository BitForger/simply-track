import SwiftUI
import SwiftData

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
            set: { text in
                dailyTargetInput = TargetInput.sanitize(text)
                if isEdited(text, from: profile.dailyCalorieTarget), let typed = TargetInput.typed(daily: text) {
                    profile.dailyCalorieTarget = typed
                }
            }
        )
    }

    private var weeklyTargetTextBinding: Binding<String> {
        Binding(
            get: { weeklyTargetInput },
            set: { text in
                weeklyTargetInput = TargetInput.sanitize(text)
                if isEdited(text, from: profile.weeklyCalorieTarget), let typed = TargetInput.typed(weekly: text) {
                    profile.weeklyCalorieTarget = typed
                }
            }
        )
    }

    private var burnAdjustmentMultiplier: Double {
        profile.nutritionGoal.burnMultiplier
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
        .onDisappear(perform: commitTargetFieldEdits)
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
            saveController.scheduleSave(modelContext)
        }
        .onChange(of: profile.weeklyCalorieTarget) { _, newValue in
            if focusedTargetField != .weekly {
                weeklyTargetInput = formattedCalories(newValue)
            }
            saveController.scheduleSave(modelContext)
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

    private func isEdited(_ text: String, from stored: Double) -> Bool {
        TargetInput.sanitize(text) != TargetInput.sanitize(formattedCalories(stored))
    }

    private func commitTargetFieldEdits() {
        if isEdited(dailyTargetInput, from: profile.dailyCalorieTarget),
           let daily = TargetInput.clamp(daily: dailyTargetInput) {
            profile.dailyCalorieTarget = daily
        }
        if isEdited(weeklyTargetInput, from: profile.weeklyCalorieTarget),
           let weekly = TargetInput.clamp(weekly: weeklyTargetInput) {
            profile.weeklyCalorieTarget = weekly
        }
        dailyTargetInput = formattedCalories(profile.dailyCalorieTarget)
        weeklyTargetInput = formattedCalories(profile.weeklyCalorieTarget)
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
