import SwiftUI
import SwiftData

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
                    profile.enterBody(values.sex, \.biologicalSex)
                    profile.enterBody(values.age, \.age)
                    profile.enterBody(values.heightCm, \.heightCm)
                    profile.enterBody(values.weightKg, \.weightKg)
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
                        set: { profile.enterBody($0, \.biologicalSex) }
                    )
                ) {
                    ForEach(BiologicalSex.allCases) { sex in
                        Text(sex.rawValue.capitalized).tag(sex)
                    }
                }

                BodyMeasurementRows(
                    age: Binding(get: { profile.age }, set: { profile.enterBody($0, \.age) }),
                    heightCm: Binding(get: { profile.heightCm }, set: { profile.enterBody($0, \.heightCm) }),
                    weightKg: Binding(get: { profile.weightKg }, set: { profile.enterBody($0, \.weightKg) }),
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
        .onDisappear { saveController.commitNow(modelContext) }
        .onChange(of: profile.hasEnteredBody) { _, _ in saveController.scheduleSave(modelContext) }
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
