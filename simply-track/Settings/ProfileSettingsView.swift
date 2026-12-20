import SwiftUI
import SwiftData

/// Settings › Profile: the body measurements and the metabolism numbers they feed.
struct ProfileSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SettingsSaveController.self) private var saveController

    let profile: UserProfile

    @State private var isAgeExpanded = false
    @State private var isHeightExpanded = false
    @State private var isWeightExpanded = false

    private struct ActivityLevel: Identifiable {
        let id: String
        let title: String
        let multiplier: Double
    }

    private let activityLevels: [ActivityLevel] = [
        ActivityLevel(id: "sedentary", title: "Sedentary", multiplier: 1.2),
        ActivityLevel(id: "lightlyActive", title: "Lightly Active", multiplier: 1.375),
        ActivityLevel(id: "moderatelyActive", title: "Moderately Active", multiplier: 1.55),
        ActivityLevel(id: "veryActive", title: "Very Active", multiplier: 1.725),
        ActivityLevel(id: "extraActive", title: "Extra Active", multiplier: 1.9)
    ]

    private var selectedActivityLevelID: Binding<String> {
        Binding(
            get: {
                let closest = activityLevels.min {
                    abs($0.multiplier - profile.activityMultiplier) < abs($1.multiplier - profile.activityMultiplier)
                }
                return closest?.id ?? activityLevels[0].id
            },
            set: { newID in
                guard let selected = activityLevels.first(where: { $0.id == newID }) else { return }
                profile.activityMultiplier = selected.multiplier
            }
        )
    }

    var body: some View {
        @Bindable var saveController = saveController

        Form {
            Section {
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

                expandableRow("Age", value: "\(profile.age) years", isExpanded: isAgeExpanded) {
                    toggleExpandedPicker(.age)
                }
                if isAgeExpanded {
                    Picker("Age", selection: Binding(
                        get: { profile.age },
                        set: { profile.age = $0 }
                    )) {
                        ForEach(13...100, id: \.self) { age in
                            Text("\(age) years").tag(age)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                    .frame(height: 120)
                }

                expandableRow("Height", value: "\(Int(profile.heightCm.rounded())) cm", isExpanded: isHeightExpanded) {
                    toggleExpandedPicker(.height)
                }
                if isHeightExpanded {
                    Picker("Height", selection: Binding(
                        get: { Int(profile.heightCm.rounded()) },
                        set: { profile.heightCm = Double($0) }
                    )) {
                        ForEach(120...230, id: \.self) { height in
                            Text("\(height) cm").tag(height)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                    .frame(height: 120)
                }

                expandableRow("Weight", value: "\(Int(profile.weightKg.rounded())) kg", isExpanded: isWeightExpanded) {
                    toggleExpandedPicker(.weight)
                }
                if isWeightExpanded {
                    Picker("Weight", selection: Binding(
                        get: { Int(profile.weightKg.rounded()) },
                        set: { profile.weightKg = Double($0) }
                    )) {
                        ForEach(35...250, id: \.self) { weight in
                            Text("\(weight) kg").tag(weight)
                        }
                    }
                    .pickerStyle(.wheel)
                    .labelsHidden()
                    .frame(height: 120)
                }

                Picker("Activity Level", selection: selectedActivityLevelID) {
                    ForEach(activityLevels) { level in
                        Text(level.title).tag(level.id)
                    }
                }
            } header: {
                Text("Body")
            } footer: {
                Text("Used to estimate your daily energy needs. Activity multiplier: \(profile.activityMultiplier.formatted(.number.precision(.fractionLength(3)))).")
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
                    Text("\(Int(profile.estimatedBMR()).formatted()) cal/day")
                }
                LabeledContent("Estimated TDEE") {
                    Text("\(Int(profile.estimatedTDEE()).formatted()) cal/day")
                }
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .navigationTitle("Profile")
        .animation(.easeInOut(duration: 0.2), value: isAgeExpanded)
        .animation(.easeInOut(duration: 0.2), value: isHeightExpanded)
        .animation(.easeInOut(duration: 0.2), value: isWeightExpanded)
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

    private func expandableRow(_ title: String, value: String, isExpanded: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(value)
                    .foregroundStyle(.secondary)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .foregroundStyle(.tertiary)
            }
            // Without this, only the text is tappable and the gap in the middle of the row is dead.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private enum ExpandedPickerField {
        case age, height, weight
    }

    private func toggleExpandedPicker(_ field: ExpandedPickerField) {
        withAnimation {
            switch field {
            case .age:
                isAgeExpanded.toggle()
                if isAgeExpanded {
                    isHeightExpanded = false
                    isWeightExpanded = false
                }
            case .height:
                isHeightExpanded.toggle()
                if isHeightExpanded {
                    isAgeExpanded = false
                    isWeightExpanded = false
                }
            case .weight:
                isWeightExpanded.toggle()
                if isWeightExpanded {
                    isAgeExpanded = false
                    isHeightExpanded = false
                }
            }
        }
    }
}
