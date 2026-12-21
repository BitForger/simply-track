import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

/// Settings › Privacy & Sync: iCloud, Apple Health, reminders and Quick Start.
struct PrivacySyncSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(SettingsSaveController.self) private var saveController

    let profile: UserProfile
    let hasHealthKitAccess: Bool
    let onOpenQuickStart: () -> Void
    let onRequestHealthKit: () async -> Void

    @AppStorage("useCloudKitPersistence") private var useCloudKitPersistence = false
    @State private var isUpdatingReminderPreference = false
    @State private var reminderPermissionMessage: String?
    private let reminderManager = ReminderManager()
    private let healthKitService = HealthKitService()

    var body: some View {
        @Bindable var saveController = saveController

        Form {
            Section {
                Toggle(isOn: $useCloudKitPersistence) {
                    Label {
                        Text("Sync with iCloud")
                    } icon: {
                        Image(systemName: "icloud")
                            .foregroundStyle(Color.pasaWeekly)
                    }
                }
            } header: {
                Text("iCloud")
            } footer: {
                Text("Data stays on disk either way. Turn this on to sync through iCloud after you relaunch the app.")
            }
            .pasaRowBackground()

            if HealthKitService.isHealthDataAvailable {
                Section {
                    Toggle(isOn: Binding(
                        get: { profile.useHealthSync },
                        set: { profile.useHealthSync = $0 }
                    )) {
                        Label {
                            Text("Enable Health sync")
                        } icon: {
                            Image(systemName: "heart.fill")
                                .foregroundStyle(Color.pasaAbove)
                        }
                    }
                    if healthKitService.isSharingDenied() {
                        // iOS won't show the Health sheet again, so a button here would do nothing.
                        Text(HealthKitSyncCoordinator.deniedMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if !profile.useHealthSync {
                        Text("Turn on Health sync to request and use Health access.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if hasHealthKitAccess {
                        Text("Health access is on.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Allow Health Access") {
                            Task { await onRequestHealthKit() }
                        }
                    }
                } header: {
                    Text("Apple Health")
                }
                .pasaRowBackground()
            }

            Section("Reminders") {
                Toggle(isOn: Binding(
                    get: { profile.enableReminders },
                    set: { newValue in
                        Task {
                            await updateReminderPreference(enabled: newValue)
                        }
                    }
                )) {
                    Label {
                        Text("Enable reminders")
                    } icon: {
                        Image(systemName: "bell")
                            .foregroundStyle(Color.pasaBelow)
                    }
                }
                if let reminderPermissionMessage {
                    Text(reminderPermissionMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Open Notification Settings") {
                        openNotificationSettings()
                    }
                    .font(.caption)
                }
            }
            .pasaRowBackground()

            Section("Quick Start") {
                if profile.hasCompletedQuickStart {
                    Label {
                        Text("Completed")
                            .foregroundStyle(Color.pasaDaily)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Color.pasaDaily)
                    }
                } else {
                    Label {
                        Text("Not completed")
                    } icon: {
                        Image(systemName: "exclamationmark.circle")
                            .foregroundStyle(Color.pasaBelow)
                    }
                }
                Button("Open Quick Start") {
                    onOpenQuickStart()
                }
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .navigationTitle("Privacy & Sync")
        .onDisappear { saveController.flush(modelContext) }
        .onChange(of: profile.useHealthSync) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.enableReminders) { _, _ in saveController.scheduleSave(modelContext) }
        .alert("Couldn't Save Settings", isPresented: $saveController.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveController.saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
    }

    @MainActor
    private func updateReminderPreference(enabled: Bool) async {
        guard !isUpdatingReminderPreference else { return }
        isUpdatingReminderPreference = true
        defer { isUpdatingReminderPreference = false }

        if !enabled {
            profile.enableReminders = false
            reminderPermissionMessage = nil
            _ = await reminderManager.updateReminderSchedule(enabled: false)
            saveController.commitNow(modelContext)
            return
        }

        let status = await reminderManager.updateReminderSchedule(enabled: true)
        switch status {
        case .scheduled:
            profile.enableReminders = true
            reminderPermissionMessage = nil
        case .disabled, .notDetermined:
            profile.enableReminders = false
            reminderPermissionMessage = nil
        case .denied:
            profile.enableReminders = false
            reminderPermissionMessage = "Notifications are off. Turn them on in Settings to enable reminders."
        case .error(let error):
            profile.enableReminders = false
            reminderPermissionMessage = "Reminder setup failed: \(error.localizedDescription)"
        }

        saveController.commitNow(modelContext)
    }

    private func openNotificationSettings() {
#if canImport(UIKit)
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(settingsURL)
#endif
    }
}
