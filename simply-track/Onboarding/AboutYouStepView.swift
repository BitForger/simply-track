import SwiftUI

/// Step 2: the body answers behind the estimate.
struct AboutYouStepView: View {
    @Bindable var model: OnboardingFlowModel
    let showsStepNumber: Bool
    let onContinue: () -> Void

    var body: some View {
        Form {
            Section {
                Picker("Units", selection: $model.units) {
                    ForEach(BodyUnits.allCases) { units in
                        Text(units.title).tag(units)
                    }
                }
                .pickerStyle(.segmented)
                .pasaRowBackground()
            } header: {
                if showsStepNumber {
                    Text("Step 2 of 4").font(.caption)
                }
            }

            Section {
                FillFromHealthButton { model.fill(from: $0) }
            } footer: {
                if model.mode == .restored {
                    Text("Your targets, dishes and foods are back. iCloud never holds the details below, so add them once on each device.")
                }
            }
            .pasaRowBackground()

            Section {
                sexRow

                BodyMeasurementRows(
                    age: $model.age,
                    heightCm: $model.heightCm,
                    weightKg: $model.weightKg,
                    units: model.units
                )

                Picker("Activity", selection: Binding(
                    get: { ActivityLevel.closest(to: model.activityMultiplier) },
                    set: { model.activityMultiplier = $0.multiplier }
                )) {
                    ForEach(ActivityLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
            } header: {
                Text("For Your Estimate")
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pasa uses these only to estimate your daily target. They stay on this device and never go to iCloud.")
                    if let message = model.missingMessage {
                        Text(message)
                    }
                }
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .navigationTitle("About You")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            OnboardingButtonBar {
                OnboardingPrimaryButton(title: "Continue", action: onContinue)
                    .disabled(!model.canContinueFromAboutYou)
            }
        }
    }

    /// A menu rather than a Picker, so nothing is selected until the user picks.
    private var sexRow: some View {
        Menu {
            Picker("Sex", selection: $model.sex) {
                ForEach(BiologicalSex.allCases) { sex in
                    Text(sex.rawValue.capitalized).tag(BiologicalSex?.some(sex))
                }
            }
        } label: {
            LabeledContent {
                HStack(spacing: 4) {
                    Text(model.sex?.rawValue.capitalized ?? "Choose")
                        .foregroundStyle(model.sex == nil ? Color.secondary.opacity(0.6) : Color.accentColor)
                    Image(systemName: "chevron.up.chevron.down")
                        .imageScale(.small)
                        .foregroundStyle(.tertiary)
                }
            } label: {
                Text("Sex")
                    .foregroundStyle(Color.primary)
            }
            .contentShape(Rectangle())
        }
    }
}
