# ADR-0015: Reminders

**Status:** Accepted
**Date:** 2026-12-28

## Context

Meal reminders repeat every day at fixed times. Water reminders should come only when someone is behind, but iOS can't check progress when a notification fires.

## Decision

**Both**
- Schedules are kept in UserDefaults, so each device has its own. `UserProfile.enableReminders` is the switch over all meal reminders and is shared between devices, while permission belongs to each. `ReminderManager` never changes that switch.
- Every launch schedules what was turned on on another device and clears what was turned off there. Returning to the app schedules again, in case notifications were allowed in iOS Settings meanwhile.
- A reminder that is on elsewhere still needs permission here, so the button is offered. So it is when every meal is off, since a reminder would never arrive.
- Times are built on a fixed winter day, so a daylight saving change can't shift them.

**Meals**
- Evening keeps the identifier of the single reminder in earlier builds, so updating replaces it.
- Turning reminders on with every meal off turns Evening back on, because nothing would happen otherwise.
- The schedule is read again for each meal, since it can change while an earlier one is being added. If one can't be added, all are removed, so a failed setup leaves none behind.

**Water**
- The app plans again after every change. Today's reminder is kept only when the total is more than 250 mL behind pace.
- After 1,000 mL within an hour, reminders wait until an hour after it. The text never suggests more than 500 mL (16 fl oz). Pasa doesn't tell anyone to catch up fast.
- A time skipped by daylight saving moves later and can land on the next one, so repeats are dropped.
- Updates run one at a time and only the newest waiting one is applied, but one that may prompt is never skipped. That order holds only within one instance, so the app uses `WaterReminderManager.shared`. It never touches meal reminders.
- Turning water reminders on asks for permission if iOS hasn't been asked, and they stay off without it.

**The "Log 250 mL" buttons**
- Each button carries its millilitres in its identifier, so changing units later can't log a different amount.
- The notification delegate is installed before launch finishes, so a tap that starts the app in the background isn't lost. It looks up the container at the time of the tap, because turning on iCloud replaces it.
- A launch from a button reads no Health data, so today's active calories are remembered for the plan. Waiting widget logs are imported first, so the plan counts them.
- Nothing is shown while the app is open, as without a delegate.

## Consequences

- If the app isn't opened, water reminders stop after the two days that were planned.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/Onboarding/PermissionsStepView.swift`
- `simply-track/Services/ReminderManager.swift`
- `simply-track/Services/ReminderSchedule.swift`
- `simply-track/Services/WaterNotificationDelegate.swift`
- `simply-track/Services/WaterReminderManager.swift`
- `simply-track/Services/WaterReminderPlanner.swift`
- `simply-track/Services/WaterReminderRefresh.swift`
- `simply-track/Services/WaterReminderSchedule.swift`
- `simply-track/Settings/PrivacySyncSettingsView.swift`
- `simply-track/Settings/WaterReminderSection.swift`
