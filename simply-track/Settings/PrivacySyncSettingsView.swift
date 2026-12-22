import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

/// Settings › Privacy & Sync: iCloud, Apple Health, reminders and setup.
struct PrivacySyncSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(SettingsSaveController.self) private var saveController

    let profile: UserProfile
    let hasHealthKitAccess: Bool
    let onRunSetup: () -> Void
    let onRequestHealthKit: () async -> Void

    @AppStorage("useCloudKitPersistence") private var useCloudKitPersistence = false
    @AppStorage(ReminderSchedule.defaultsKey) private var reminderScheduleData: Data?
    @State private var isUpdatingReminderPreference = false
    @State private var reminderPermissionMessage: String?
    @State private var reminderPermission: ReminderManager.Permission?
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

            Section {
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
                if profile.enableReminders, reminderPermission == .notAsked {
                    // On, but from another device: iOS hasn't been asked on this one.
                    Text("Allow notifications to get reminders on this device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Allow Notifications") {
                        Task { await allowNotifications() }
                    }
                    .font(.caption)
                } else if let message = reminderMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Open Notification Settings") {
                        openNotificationSettings()
                    }
                    .font(.caption)
                }
                if profile.enableReminders {
                    ForEach(ReminderMeal.allCases) { meal in
                        reminderRow(meal)
                    }
                }
            } header: {
                Text("Reminders")
            } footer: {
                if profile.enableReminders {
                    Text(reminderSchedule.enabledMeals.isEmpty
                         ? "No reminders are set. Turn on the meals you want a reminder for."
                         : "Turn on the meals you want a reminder for. Times are set on each device.")
                }
            }
            .pasaRowBackground()

            Section("Setup") {
                Button("Run Setup Again", action: onRunSetup)
            }
            .pasaRowBackground()
        }
        .pasaListBackground()
        .navigationTitle("Privacy & Sync")
        .onDisappear { saveController.flush(modelContext) }
        .task { await refreshReminderPermission() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await refreshReminderPermission() }
        }
        .onChange(of: profile.useHealthSync) { _, _ in saveController.scheduleSave(modelContext) }
        .onChange(of: profile.enableReminders) { _, _ in saveController.scheduleSave(modelContext) }
        .alert("Couldn't Save Settings", isPresented: $saveController.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveController.saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
    }

    private var reminderSchedule: ReminderSchedule {
        ReminderSchedule(data: reminderScheduleData)
    }

    /// Name, time and switch in one row. At accessibility text sizes the time goes under the name.
    @ViewBuilder
    private func reminderRow(_ meal: ReminderMeal) -> some View {
        let isOn = reminderSchedule.isOn(meal)

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading) {
                Toggle(meal.title, isOn: reminderIsOn(meal))
                if isOn { reminderTimePicker(meal) }
            }
        } else {
            HStack {
                Text(meal.title)
                    .accessibilityHidden(true)
                Spacer()
                if isOn { reminderTimePicker(meal) }
                Toggle(meal.title, isOn: reminderIsOn(meal))
                    .labelsHidden()
            }
        }
    }

    private func reminderTimePicker(_ meal: ReminderMeal) -> some View {
        DatePicker("\(meal.title) time", selection: reminderTime(meal), displayedComponents: .hourAndMinute)
            .labelsHidden()
    }

    private func reminderIsOn(_ meal: ReminderMeal) -> Binding<Bool> {
        Binding(
            get: { reminderSchedule.isOn(meal) },
            set: { isOn in changeSchedule { $0.setOn(isOn, for: meal) } }
        )
    }

    private func reminderTime(_ meal: ReminderMeal) -> Binding<Date> {
        Binding(
            get: { reminderSchedule.time(for: meal) },
            set: { time in changeSchedule { $0.setTime(time, for: meal) } }
        )
    }

    private func changeSchedule(_ change: (inout ReminderSchedule) -> Void) {
        var schedule = reminderSchedule
        change(&schedule)
        reminderScheduleData = schedule.data

        Task {
            let status = await reminderManager.updateReminderSchedule(
                enabled: profile.enableReminders,
                promptIfNeeded: false
            )
            if case .error(let error) = status {
                reminderPermissionMessage = "Reminder setup failed: \(error.localizedDescription)"
            } else {
                reminderPermissionMessage = nil
            }
        }
    }

    private var reminderMessage: String? {
        if profile.enableReminders, reminderPermission == .off {
            return "Notifications are off. Turn them on in Settings to get your reminders."
        }
        return reminderPermissionMessage
    }

    private func refreshReminderPermission() async {
        reminderPermission = await reminderManager.permission()
    }

    /// For a reminder that is already on. Saying no leaves it on for the other devices.
    private func allowNotifications() async {
        if case .error(let error) = await reminderManager.updateReminderSchedule(enabled: true) {
            reminderPermissionMessage = "Reminder setup failed: \(error.localizedDescription)"
        }
        await refreshReminderPermission()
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

        var schedule = reminderSchedule
        schedule.ensureOneIsOn()
        reminderScheduleData = schedule.data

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
        await refreshReminderPermission()
    }

    private func openNotificationSettings() {
#if canImport(UIKit)
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(settingsURL)
#endif
    }
}
