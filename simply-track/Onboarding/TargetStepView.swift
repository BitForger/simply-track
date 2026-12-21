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
                ForEach(NutritionGoal.allCases) { goal in
                    goalRow(goal)
                }

                if model.goal == .loseWeight {
                    Picker("Pace", selection: $model.pace) {
                        ForEach(WeightLossPace.allCases) { pace in
                            Text(pace.title(for: model.units)).tag(pace)
                        }
                    }
                    .pickerStyle(.menu)
                }
            } header: {
                VStack(alignment: .leading, spacing: 12) {
                    if showsStepNumber {
                        Text("Step 3 of 4").font(.caption)
                    }
                    Text("Goal")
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

    /// A radio row, so each goal reads as something to tap.
    private func goalRow(_ goal: NutritionGoal) -> some View {
        let isSelected = model.goal == goal
        return Button {
            model.goal = goal
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? Color.pasaDaily : Color.secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.title)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .foregroundStyle(.primary)
                    Text(detail(for: goal))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func detail(for goal: NutritionGoal) -> String {
        switch goal {
        case .maintain: return "Eat about what you use each day."
        case .loseWeight: return "Eat a bit less, at a pace you choose."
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
