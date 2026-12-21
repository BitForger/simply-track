import SwiftUI

/// Step 3: the goal and the daily target it gives.
struct TargetStepView: View {
    @Bindable var model: OnboardingFlowModel
    let showsStepNumber: Bool
    let buttonTitle: String
    let onContinue: () -> Void

    @FocusState private var isTyping: Bool
    @ScaledMetric(relativeTo: .title2) private var fieldWidth: CGFloat = 100

    var body: some View {
        Form {
            Section {
                Picker("Goal", selection: $model.goal) {
                    ForEach(NutritionGoal.allCases) { goal in
                        Text(goal.title).tag(goal)
                    }
                }
                .pickerStyle(.inline)

                if model.goal == .loseWeight {
                    Picker("Pace", selection: $model.pace) {
                        ForEach(WeightLossPace.allCases) { pace in
                            Text(pace.title(for: model.units)).tag(pace)
                        }
                    }
                    .pickerStyle(.menu)
                }
            } header: {
                if showsStepNumber {
                    Text("Step 3 of 4").font(.caption)
                }
            }
            .pasaRowBackground()

            Section {
                dailyRow

                if model.estimatedDailyTarget != nil {
                    Button(model.showsOwnNumber ? "Use Estimate" : "Use My Own Number") {
                        if model.showsOwnNumber {
                            model.useEstimate()
                            isTyping = false
                        } else {
                            model.useOwnNumber()
                            isTyping = true
                        }
                    }
                }
            } header: {
                Text("Daily Target")
            } footer: {
                Text(dailyFooter)
            }
            .pasaRowBackground()

            Section {
                LabeledContent("This week") {
                    Text(model.weeklyTarget.map { "\(Int($0).formatted()) cal" } ?? "—")
                        .monospacedDigit()
                }
            } header: {
                Text("Weekly Target")
            } footer: {
                Text("Seven days of your daily target. You can set it separately in Settings › Targets.")
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Your Target")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isTyping = false }
            }
        }
        .safeAreaInset(edge: .bottom) {
            OnboardingButtonBar {
                OnboardingPrimaryButton(title: buttonTitle) {
                    isTyping = false
                    onContinue()
                }
                .disabled(model.dailyTarget == nil)
            }
        }
    }

    private var dailyRow: some View {
        LabeledContent("Each day") {
            if model.showsOwnNumber {
                HStack(spacing: 6) {
                    TextField("2,000", text: Binding(
                        get: { model.ownNumberText },
                        set: { model.ownNumberText = TargetInput.sanitize($0) }
                    ))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .focused($isTyping)
                    .frame(minWidth: 80, idealWidth: fieldWidth, maxWidth: 200)
                    .accessibilityLabel("Daily target")
                    Text("cal")
                        .foregroundStyle(.secondary)
                }
            } else if let target = model.dailyTarget {
                Text("\(Int(target).formatted()) cal")
                    .font(.title2.weight(.bold))
                    .fontDesign(.rounded)
                    .monospacedDigit()
                    .foregroundStyle(Color.pasaDaily)
                    .contentTransition(.numericText(value: target))
            }
        }
    }

    private var dailyFooter: String {
        if !model.showsOwnNumber, let bmr = model.estimatedBMR {
            return "Estimated from your body and activity (\(model.equation.title)). Your BMR is \(Int(bmr.rounded()).formatted())."
        }
        if let typed = Double(model.ownNumberText), !TargetInput.dailyRange.contains(typed), let used = model.dailyTarget {
            return "Pasa takes 800 to 6,000, so this counts as \(Int(used).formatted())."
        }
        return "Your number."
    }
}
