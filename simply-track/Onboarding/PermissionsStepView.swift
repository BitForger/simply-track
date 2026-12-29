import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Step 4: Apple Health, the reminder and iCloud. Each asks only after saying why, on a tap.
struct PermissionsStepView: View {
    @Bindable var model: OnboardingFlowModel
    let requestHealth: () async -> Bool
    let onReminderOn: () -> Void
    let onFinish: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var isAsking = false
    @State private var notificationsAreOff = false

    private let healthKitService = HealthKitService()
    private let reminderManager = ReminderManager()

    var body: some View {
        Form {
            if HealthKitService.isHealthDataAvailable {
                healthSection
            }
            reminderSection
            if model.mode != .restored {
                iCloudSection
            }
        }
        .pasaListBackground()
        .navigationTitle("Optional")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // A reminder that is on elsewhere still needs permission here, so offer the button.
            // So does one with every meal off, which would never arrive.
            if model.reminder == .on {
                let isAllowed = await reminderManager.permission() == .allowed
                if !isAllowed || ReminderSchedule.load().enabledMeals.isEmpty {
                    model.reminder = .undecided
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            OnboardingButtonBar {
                OnboardingPrimaryButton(title: model.mode == .rerun ? "Done" : "Start Using Pasa", action: onFinish)
                    .disabled(isAsking)
            }
        }
    }

    // MARK: - Apple Health

    private var healthSection: some View {
        Section {
            rowTitle("Apple Health", systemImage: "heart.fill", color: .pasaAbove)
            Text(model.mode == .restored
                 ? "Brings back the meals and water you saved to Apple Health, and saves new ones there."
                 : "Save your meals to Apple Health and bring in meals from other apps. It also carries them to your other devices.")

            switch model.health {
            case .undecided:
                Button("Connect Apple Health") {
                    Task { await connectHealth() }
                }
                .bold()
                .disabled(isAsking)
                Button("Not Now") { model.health = .notNow }
                    .disabled(isAsking)
            case .on:
                connectedRow("Connected")
                Toggle("Raise target on active days", isOn: $model.includeActiveCalories)
            case .notNow:
                note("You can connect later in Settings › Privacy & Sync.")
            case .refused(let message):
                note(message)
            }
        } header: {
            if model.mode == .firstRun || model.mode == .rerun {
                Text("Step 4 of 4").font(.caption)
            }
        } footer: {
            if model.health == .on {
                Text("Adds 100% of active energy to that day's target (80% when losing weight).")
            }
        }
        .pasaRowBackground()
    }

    private func connectHealth() async {
        guard !healthKitService.isSharingDenied() else {
            model.health = .refused(HealthKitSyncCoordinator.deniedMessage)
            return
        }
        isAsking = true
        defer { isAsking = false }

        model.health = await requestHealth()
            ? .on
            : .refused("Not connected. You can connect later in Settings › Privacy & Sync.")
    }

    // MARK: - Reminder

    /// What turning reminders on here gives: Evening at 20:00, or the times already chosen in Settings.
    private var reminderSchedule: ReminderSchedule {
        var schedule = ReminderSchedule.load()
        schedule.ensureOneIsOn()
        return schedule
    }

    private var reminderSection: some View {
        Section {
            rowTitle("Reminder", systemImage: "bell", color: .pasaBelow)
            Text("Reminds you every day at \(reminderSchedule.timesText()). Change the times in Settings › Privacy & Sync.")

            switch model.reminder {
            case .undecided:
                Button("Turn On Reminder") {
                    Task { await turnOnReminder() }
                }
                .bold()
                .disabled(isAsking)
                Button("Not Now") { model.reminder = .notNow }
                    .disabled(isAsking)
            case .on:
                connectedRow("On at \(reminderSchedule.timesText())")
            case .notNow:
                note("You can turn it on later in Settings › Privacy & Sync.")
            case .refused(let message):
                note(message)
                if notificationsAreOff {
                    Button("Open Notification Settings") {
                        openNotificationSettings()
                    }
                }
            }
        }
        .pasaRowBackground()
    }

    private func turnOnReminder() async {
        isAsking = true
        defer { isAsking = false }

        reminderSchedule.save()
        switch await reminderManager.updateReminderSchedule(enabled: true) {
        case .scheduled:
            model.reminder = .on
            onReminderOn()
        case .denied:
            notificationsAreOff = true
            model.reminder = .refused("Notifications are off. Turn them on in Settings to enable reminders.")
        case .error(let error):
            model.reminder = .refused("Reminder setup failed: \(error.localizedDescription)")
        case .disabled, .notDetermined:
            break
        }
    }

    private func openNotificationSettings() {
#if canImport(UIKit)
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
#endif
    }

    // MARK: - iCloud

    private var iCloudSection: some View {
        Section {
            Toggle(isOn: $model.iCloudSync) {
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
            // Running setup again only records the choice, like the Settings toggle.
            Text(model.mode == .firstRun
                 ? "Keeps your dishes, foods, targets and settings the same on your iPhone and iPad. Meals, water and body details never go to iCloud."
                 : "Keeps your dishes, foods, targets and settings the same on your iPhone and iPad. Meals, water and body details never go to iCloud. Takes effect the next time you open Pasa.")
        }
        .pasaRowBackground()
    }

    // MARK: - Rows

    private func rowTitle(_ title: String, systemImage: String, color: Color) -> some View {
        Label {
            Text(title).font(.headline)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func connectedRow(_ title: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color.pasaDaily)
        }
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}
