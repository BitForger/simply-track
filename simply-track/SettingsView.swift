//
//  SettingsView.swift
//  simply-track
//
//  Created by Noah on 8/27/26.
//

import SwiftUI
import SwiftData

/// The Settings root: a short list that opens Profile, Targets, Privacy & Sync and Your Foods.
struct SettingsView: View {
    @Environment(\.openURL) private var openURL
    @Query private var profiles: [UserProfile]
    @Query(sort: \FoodCatalogItem.name) private var foodCatalog: [FoodCatalogItem]

    /// Shared by the pages so edits made on any of them are saved the same way. Pushed pages don't inherit
    /// environment values set inside the list, so each destination gets it explicitly.
    @State private var saveController = SettingsSaveController()
    /// Owned here so Health import results stay cached when Your Foods is closed and re-opened.
    @State private var importModel = HealthFoodImportModel()
    @AppStorage(BodyUnits.defaultsKey) private var storedUnits = ""

    let onOpenQuickStart: () -> Void
    let onRequestHealthKit: () async -> Void
    let hasHealthKitAccess: Bool

    init(
        onOpenQuickStart: @escaping () -> Void,
        onRequestHealthKit: @escaping () async -> Void,
        hasHealthKitAccess: Bool
    ) {
        self.onOpenQuickStart = onOpenQuickStart
        self.onRequestHealthKit = onRequestHealthKit
        self.hasHealthKitAccess = hasHealthKitAccess
    }

    private var profile: UserProfile? {
        ProfileStore.best(in: profiles)
    }

    private var savedFoodCount: Int {
        foodCatalog.filter { $0.isUserAdded }.count
    }

    var body: some View {
        List {
            if let profile, !profile.hasCompletedQuickStart {
                Section("Quick Start") {
                    Text("Finish the 3-step privacy setup when you are ready.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                    Button("Open Quick Start") {
                        onOpenQuickStart()
                    }
                    .pasaRowBackground()
                }
            }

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
                        PrivacySyncSettingsView(
                            profile: profile,
                            hasHealthKitAccess: hasHealthKitAccess,
                            onOpenQuickStart: onOpenQuickStart,
                            onRequestHealthKit: onRequestHealthKit
                        )
                        .environment(saveController)
                    } label: {
                        row(
                            "Privacy & Sync",
                            systemImage: "lock.shield",
                            color: .pasaWeekly,
                            value: SettingsSummary.privacyValue(useHealthSync: profile.useHealthSync)
                        )
                    }
                    .pasaRowBackground()

                    NavigationLink {
                        YourFoodsSettingsView(
                            profile: profile,
                            hasHealthKitAccess: hasHealthKitAccess,
                            onRequestHealthKit: onRequestHealthKit,
                            importModel: importModel
                        )
                        .environment(saveController)
                    } label: {
                        row(
                            "Your Foods",
                            systemImage: "fork.knife",
                            color: .pasaDaily,
                            value: savedFoodCount.formatted()
                        )
                    }
                    .pasaRowBackground()
                }
            } else {
                // Only after restoring from iCloud, until the profile arrives.
                Section {
                    Text("Your settings are still arriving from iCloud.")
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                }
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

    private func row(_ title: String, systemImage: String, color: Color, value: String) -> some View {
        LabeledContent {
            Text(value)
                .foregroundStyle(.secondary)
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

#Preview {
    NavigationStack {
        SettingsView(
            onOpenQuickStart: {},
            onRequestHealthKit: {},
            hasHealthKitAccess: false
        )
    }
    .modelContainer(for: [UserProfile.self, FoodCatalogItem.self, FoodEntry.self], inMemory: true)
}
