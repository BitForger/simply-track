import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @Query private var profiles: [UserProfile]

    @State private var saveController = SettingsSaveController()
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""
    @AppStorage(DayWeather.defaultsKey) private var weatherData: Data?

    let onRunSetup: () -> Void
    let onRequestHealthKit: () async -> Void
    let hasHealthKitAccess: Bool
    let iCloudError: PersistenceStatus.PersistenceError?
    let todayActiveCalories: Double

    init(
        onRunSetup: @escaping () -> Void,
        onRequestHealthKit: @escaping () async -> Void,
        hasHealthKitAccess: Bool,
        iCloudError: PersistenceStatus.PersistenceError?,
        todayActiveCalories: Double
    ) {
        self.onRunSetup = onRunSetup
        self.onRequestHealthKit = onRequestHealthKit
        self.hasHealthKitAccess = hasHealthKitAccess
        self.iCloudError = iCloudError
        self.todayActiveCalories = todayActiveCalories
    }

    private var profile: UserProfile? {
        ProfileStore.best(in: profiles)
    }

    var body: some View {
        List {
            if let profile {
                Section {
                    NavigationLink {
                        ProfileSettingsView(profile: profile)
                            .environment(saveController)
                    } label: {
                        row(
                            "Profile",
                            systemImage: "person.crop.circle",
                            color: .pasaDaily,
                            value: SettingsSummary.profileValue(
                                age: profile.age,
                                heightCm: profile.heightCm,
                                weightKg: profile.weightKg,
                                units: BodyUnits.resolve(storedUnits)
                            )
                        )
                    }
                    .pasaRowBackground()

                    NavigationLink {
                        TargetsSettingsView(profile: profile)
                            .environment(saveController)
                    } label: {
                        row(
                            "Targets",
                            systemImage: "target",
                            color: .pasaDaily,
                            value: SettingsSummary.targetsValue(daily: profile.dailyCalorieTarget)
                        )
                    }
                    .pasaRowBackground()

                    NavigationLink {
                        WaterSettingsView(profile: profile, todayActiveCalories: todayActiveCalories)
                            .environment(saveController)
                    } label: {
                        row(
                            "Water",
                            systemImage: "drop.fill",
                            color: .pasaWater,
                            value: SettingsSummary.waterValue(
                                tracksWater: profile.tracksWater,
                                targetMl: WaterTargetCalculator.target(
                                    for: profile,
                                    activeCaloriesToday: todayActiveCalories,
                                    weather: DayWeather.cached(weatherData, on: .now)
                                ).total,
                                units: BodyUnits.resolve(storedUnits)
                            )
                        )
                    }
                    .pasaRowBackground()

                    NavigationLink {
                        PrivacySyncSettingsView(
                            profile: profile,
                            hasHealthKitAccess: hasHealthKitAccess,
                            iCloudError: iCloudError,
                            onRunSetup: onRunSetup,
                            onRequestHealthKit: onRequestHealthKit
                        )
                        .environment(saveController)
                    } label: {
                        row(
                            "Privacy & Sync",
                            systemImage: "lock.shield",
                            color: .pasaWeekly,
                            value: SettingsSummary.privacyValue(useHealthSync: profile.useHealthSync, iCloudError: iCloudError),
                            needsAttention: iCloudError != nil
                        )
                    }
                    .pasaRowBackground()
                }
            } else {
                SettingsLoadingSection()
            }

            Section {
                Button {
                    if let url = URL(string: "https://ko-fi.com/bitforger") {
                        openURL(url)
                    }
                } label: {
                    Label {
                        Text("Support the Developer")
                    } icon: {
                        Image(systemName: "heart")
                            .foregroundStyle(Color.pasaAbove)
                    }
                }
                .pasaRowBackground()
            } footer: {
                Text("Pasa is free. Tips on Ko-fi keep it that way.")
            }
        }
        .pasaListBackground()
        .navigationTitle("Settings")
    }

    private func row(
        _ title: String,
        systemImage: String,
        color: Color,
        value: String,
        needsAttention: Bool = false
    ) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                if needsAttention {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(Color.pasaAbove)
                        .accessibilityHidden(true)
                }
                Text(value)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(color)
            }
        }
    }
}

struct SettingsLoadingSection: View {
    var body: some View {
        Section {
            Text("Your settings are loading.")
                .foregroundStyle(.secondary)
                .pasaRowBackground()
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView(
            onRunSetup: {},
            onRequestHealthKit: {},
            hasHealthKitAccess: false,
            iCloudError: .cloudKitQuotaExceeded,
            todayActiveCalories: 0
        )
    }
    .modelContainer(for: [UserProfile.self, FoodCatalogItem.self, OnDeviceFood.self, FoodEntry.self], inMemory: true)
}
