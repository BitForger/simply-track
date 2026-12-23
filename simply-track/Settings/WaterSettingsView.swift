import SwiftUI
import SwiftData

/// Settings › Water: the tracking switch, how today's target adds up and what adjusts it.
struct WaterSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SettingsSaveController.self) private var saveController

    let profile: UserProfile
    let todayActiveCalories: Double

    @State private var customInput = ""
    @State private var healthAccess = WaterHealthAccessModel()
    @FocusState private var isCustomFocused: Bool
    @ScaledMetric(relativeTo: .body) private var targetFieldWidth: CGFloat = 100
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""
    @AppStorage(DayWeather.defaultsKey) private var weatherData: Data?

    private static let sourceURL = URL(string: "https://pmc.ncbi.nlm.nih.gov/articles/PMC9764345/")!

    private var units: BodyUnits { BodyUnits.resolve(storedUnits) }

    private var target: WaterTarget {
        WaterTargetCalculator.target(for: profile, activeCaloriesToday: todayActiveCalories, weather: weather)
    }

    /// Nil when the climate preset is in use.
    private var weather: DayWeather? {
        profile.adjustsWaterForWeather ? DayWeather.cached(weatherData, on: .now) : nil
    }

    private var customInputBinding: Binding<String> {
        Binding(
            get: { customInput },
            set: { customInput = TargetInput.sanitize($0) }
        )
    }

    var body: some View {
        @Bindable var saveController = saveController

        Form {
            Section {
                Toggle("Track water", isOn: Binding(
                    get: { profile.tracksWater },
                    set: { isOn in
                        profile.tracksWater = isOn
                        Task { await healthAccess.requestIfNeeded(useHealthSync: profile.useHealthSync, tracksWater: isOn) }
                    }
                ))
                WaterHealthAccessRow(model: healthAccess, profile: profile)
            } footer: {
                Text("Adds water to Home. Turning this off keeps what you've logged.")
            }
            .pasaRowBackground()

            if profile.tracksWater {
                totalSection
                if !target.isCustom {
                    breakdownSection
                }
                adjustSection
                WaterReminderSection()
                customSection
            }
        }
        .pasaListBackground()
        .navigationTitle("Water")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isCustomFocused {
                    Button("Done") {
                        commitCustomTarget()
                        isCustomFocused = false
                    }
                }
            }
        }
        .onAppear { customInput = formattedCustomTarget }
        .onDisappear {
            // Tapping Back with the field still focused skips the focus change, so commit the text here.
            if hasUncommittedEdit { commitCustomTarget() }
            saveController.flush(modelContext)
        }
        .onChange(of: isCustomFocused) { _, focused in
            if focused {
                customInput = TargetInput.sanitize(customInput)
            } else {
                commitCustomTarget()
            }
        }
        .onChange(of: profile.customWaterTargetMl) { _, _ in
            if !isCustomFocused { customInput = formattedCustomTarget }
            saveController.scheduleSave(modelContext)
        }
        .onChange(of: profile.tracksWater) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.waterClimateRawValue) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.sweatLevelRawValue) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.adjustsWaterForActivity) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.adjustsWaterForWeather) { _, _ in saveController.scheduleSave(modelContext) }
        .alert("Couldn't Save Settings", isPresented: $saveController.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveController.saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
    }

    private var totalSection: some View {
        Section {
            VStack(spacing: 4) {
                Text(WaterVolume.text(milliliters: target.total, units: units))
                    .font(.largeTitle.weight(.bold))
                    .fontDesign(.rounded)
                Text(target.isCustom ? "Your daily target" : "Today's target, an estimate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
        }
        .pasaRowBackground()
    }

    private var breakdownSection: some View {
        let parts = WaterVolume.displayParts(of: target, units: units)

        return Section {
            breakdownRow("You", caption: personCaption, value: parts.base.formatted())
            breakdownRow(weather == nil ? "Climate" : "Weather", caption: climateCaption, value: "+ \(parts.heat.formatted())")
            if profile.adjustsWaterForActivity {
                breakdownRow("Extra activity", caption: nil, value: "+ \(parts.activity.formatted())")
            }
        } header: {
            Text("How It Adds Up")
        } footer: {
            if weather != nil {
                WeatherAttributionView()
            }
        }
        .pasaRowBackground()
    }

    private func breakdownRow(_ title: String, caption: String?, value: String) -> some View {
        LabeledContent {
            Text(value)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } label: {
            Text(title)
            if let caption {
                Text(caption)
            }
        }
    }

    private var personCaption: String {
        let weight = units.weightText(kilograms: profile.weightKg)
        let activity = ActivityLevel.closest(to: profile.activityMultiplier).title
        return "\(profile.age.formatted()) · \(weight) · \(activity)"
    }

    private var climateCaption: String {
        DayWeather.caption(
            temperatureC: weather?.highTemperatureC ?? profile.waterClimate.temperatureC,
            humidityPercent: weather?.humidityPercent ?? profile.waterClimate.humidityPercent,
            units: units
        )
    }

    private var adjustSection: some View {
        Section("Adjust For") {
            WaterWeatherToggle(profile: profile)

            Picker(WaterWeather.shared.isOn(profile) ? "Climate when weather isn't available" : "Climate", selection: Binding(
                get: { profile.waterClimate },
                set: { profile.waterClimate = $0 }
            )) {
                ForEach(WaterClimate.allCases) { climate in
                    Text(climate.title).tag(climate)
                }
            }

            Picker("How much you sweat", selection: Binding(
                get: { profile.sweatLevel },
                set: { profile.sweatLevel = $0 }
            )) {
                ForEach(SweatLevel.allCases) { level in
                    Text(level.title).tag(level)
                }
            }

            Toggle(isOn: Binding(
                get: { profile.adjustsWaterForActivity },
                set: { profile.adjustsWaterForActivity = $0 }
            )) {
                Text("Active days")
                Text("Uses active energy from Apple Health")
            }
            .disabled(!profile.useHealthSync)

            if !profile.useHealthSync {
                Text("Turn on Apple Health in Privacy & Sync to use this.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .pasaRowBackground()
    }

    private var customSection: some View {
        Section {
            Toggle("Use my own number", isOn: Binding(
                get: { profile.customWaterTargetMl != nil },
                set: { isOn in
                    // With no own number set, the total is the estimate.
                    profile.customWaterTargetMl = isOn
                        ? WaterTargetCalculator.clampedCustomTarget(target.total)
                        : nil
                    if !isOn { isCustomFocused = false }
                }
            ))

            if profile.customWaterTargetMl != nil {
                LabeledContent("Daily target") {
                    HStack(spacing: 8) {
                        TextField("", text: customInputBinding)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($isCustomFocused)
                            .frame(minWidth: 80, idealWidth: targetFieldWidth, maxWidth: 200)
                            .accessibilityLabel("Daily water target")
                        Text(WaterVolume.unit(units))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text("An estimate from your age, sex, weight, activity and climate. Follow your doctor's advice if you're pregnant, breastfeeding or have been told to limit fluids.")
                Link("About this estimate", destination: Self.sourceURL)
            }
        }
        .pasaRowBackground()
    }

    private var formattedCustomTarget: String {
        guard let custom = profile.customWaterTargetMl else { return "" }
        return WaterVolume.numberText(milliliters: custom, units: units)
    }

    /// Compares digits, so an untouched number is never converted back and nudged in fluid ounces.
    private var hasUncommittedEdit: Bool {
        profile.customWaterTargetMl != nil
            && TargetInput.sanitize(customInput) != TargetInput.sanitize(formattedCustomTarget)
    }

    private func commitCustomTarget() {
        if hasUncommittedEdit, let typed = WaterTargetCalculator.customTarget(fromInput: customInput, units: units) {
            profile.customWaterTargetMl = typed
        }
        customInput = formattedCustomTarget
        saveController.commitNow(modelContext)
    }
}
