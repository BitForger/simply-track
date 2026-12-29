import SwiftUI
import SwiftData

/// Settings › Profile: the body measurements and the metabolism numbers they feed.
struct ProfileSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SettingsSaveController.self) private var saveController

    let profile: UserProfile

    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""

    private var units: BodyUnits { BodyUnits.resolve(storedUnits) }

    private var selectedActivityLevel: Binding<ActivityLevel> {
        Binding(
            get: { ActivityLevel.closest(to: profile.activityMultiplier) },
            set: { profile.activityMultiplier = $0.multiplier }
        )
    }

    var body: some View {
        @Bindable var saveController = saveController

        Form {
            Section {
                FillFromHealthButton { values in
                    if let sex = values.sex { profile.biologicalSex = sex }
                    if let age = values.age { profile.age = age }
                    if let heightCm = values.heightCm { profile.heightCm = heightCm }
                    if let weightKg = values.weightKg { profile.weightKg = weightKg }
                }

                Picker(
                    "Units",
                    selection: Binding(get: { units }, set: { storedUnits = $0.rawValue })
                ) {
                    ForEach(BodyUnits.allCases) { units in
                        Text(units.title).tag(units)
                    }
                }

                Picker(
                    "Biological Sex",
                    selection: Binding(
                        get: { profile.biologicalSex },
                        set: { profile.biologicalSex = $0 }
                    )
                ) {
                    ForEach(BiologicalSex.allCases) { sex in
                        Text(sex.rawValue.capitalized).tag(sex)
                    }
                }

                BodyMeasurementRows(
                    age: Binding(get: { profile.age }, set: { if let age = $0 { profile.age = age } }),
                    heightCm: Binding(get: { profile.heightCm }, set: { if let cm = $0 { profile.heightCm = cm } }),
                    weightKg: Binding(get: { profile.weightKg }, set: { if let kg = $0 { profile.weightKg = kg } }),
                    units: units
                )

                Picker("Activity Level", selection: selectedActivityLevel) {
                    ForEach(ActivityLevel.allCases) { level in
                        Text(level.title).tag(level)
                    }
                }
            } header: {
                Text("Body")
            } footer: {
                Text("Used to estimate your daily energy needs. Sex, age, height and weight stay on this device. Activity multiplier: \(profile.activityMultiplier.formatted(.number.precision(.fractionLength(3)))).")
            }
            .pasaRowBackground()

            Section("Metabolism") {
                NavigationLink {
                    TDEEEquationSettingsView(profile: profile)
                } label: {
                    LabeledContent("TDEE Equation") {
                        Text(profile.tdeeEquation.title)
                            .foregroundStyle(.secondary)
                    }
                }

                LabeledContent("Estimated BMR") {
                    Text("\(Int(profile.estimatedBMR().rounded()).formatted()) cal/day")
                }
                LabeledContent("Estimated TDEE") {
                    Text("\(Int(profile.estimatedTDEE().rounded()).formatted()) cal/day")
                }
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .navigationTitle("Profile")
        .onDisappear { saveController.flush(modelContext) }
        .onChange(of: profile.age) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.heightCm) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.weightKg) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.activityMultiplier) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.biologicalSex) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.tdeeEquationRawValue) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.leanBodyMassKg) { _, _ in saveController.scheduleSave(modelContext) }
        .alert("Couldn't Save Settings", isPresented: $saveController.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveController.saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
    }
}
