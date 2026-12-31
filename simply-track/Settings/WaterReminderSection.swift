import SwiftUI
import SwiftData

/// Settings › Water › Reminders.
struct WaterReminderSection: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(WaterReminderSchedule.defaultsKey) private var scheduleData: Data?
    @State private var permission: ReminderManager.Permission?
    @State private var failureMessage: String?
    @State private var isTurningOn = false

    private var schedule: WaterReminderSchedule {
        WaterReminderSchedule(data: scheduleData)
    }

    var body: some View {
        Section {
            Toggle("Remind me when I'm behind", isOn: Binding(
                get: { schedule.isOn },
                set: { isOn in Task { await setOn(isOn) } }
            ))

            NotificationPermissionNotice(
                needsPermission: schedule.isOn && permission == .notAsked,
                message: message,
                onAllow: { await turnOn() }
            )

            if schedule.isOn {
                DatePicker("From", selection: time(\.startMinutes) { $0.setStart($1) },
                           displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: time(\.endMinutes) { $0.setEnd($1) },
                           displayedComponents: .hourAndMinute)
                Picker("At most", selection: Binding(
                    get: { schedule.maxPerDay },
                    set: { count in change { $0.setMaxPerDay(count) } }
                )) {
                    ForEach(Array(WaterReminderSchedule.maxPerDayChoices), id: \.self) { count in
                        Text("\(count) a day").tag(count)
                    }
                }
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text("Pasa spreads your target between these times and stays quiet while you're keeping up.")
        }
        .pasaRowBackground()
        .task { await refreshPermission() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await refreshPermission() }
        }
    }

    private var message: String? {
        if schedule.isOn, permission == .off {
            return "Notifications are off. Turn them on in Settings to get your reminders."
        }
        return failureMessage
    }

    private func time(
        _ minutes: KeyPath<WaterReminderSchedule, Int>,
        set: @escaping (inout WaterReminderSchedule, Int) -> Void
    ) -> Binding<Date> {
        Binding(
            get: { WaterReminderSchedule.time(minutes: schedule[keyPath: minutes]) },
            set: { time in change { set(&$0, WaterReminderSchedule.minutes(of: time)) } }
        )
    }

    private func save(_ change: (inout WaterReminderSchedule) -> Void) {
        var changed = schedule
        change(&changed)
        scheduleData = changed.data
    }

    private func change(_ change: (inout WaterReminderSchedule) -> Void) {
        save(change)
        Task {
            if case .error(let error) = await WaterReminderRefresh.refresh(context: modelContext) {
                failureMessage = "Reminder setup failed: \(error.localizedDescription)"
            } else {
                failureMessage = nil
            }
        }
    }

    private func setOn(_ isOn: Bool) async {
        if isOn {
            await turnOn()
        } else {
            save { $0.isOn = false }
            failureMessage = nil
            await WaterReminderRefresh.refresh(context: modelContext)
        }
    }

    /// Asks for permission if iOS hasn't been asked, and stays off without it.
    private func turnOn() async {
        guard !isTurningOn else { return }
        isTurningOn = true
        defer { isTurningOn = false }

        save { $0.isOn = true }
        switch await WaterReminderRefresh.refresh(context: modelContext, promptIfNeeded: true) {
        case .scheduled, .superseded:
            failureMessage = nil
        case .disabled, .notDetermined:
            save { $0.isOn = false }
            failureMessage = nil
        case .denied:
            save { $0.isOn = false }
            failureMessage = "Notifications are off. Turn them on in Settings to enable reminders."
        case .error(let error):
            save { $0.isOn = false }
            failureMessage = "Reminder setup failed: \(error.localizedDescription)"
        }
        await refreshPermission()
    }

    private func refreshPermission() async {
        permission = await ReminderManager().permission()
    }
}
