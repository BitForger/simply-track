# ADR-0007: Permission prompts only follow a tap

**Status:** Accepted
**Date:** 2026-12-28

## Context

iOS shows each permission sheet once. After a refusal the user has to find the switch in the Settings or Health app. Settings also arrive from other devices, where permission was a separate question.

## Decision

- Only a button or a toggle may raise a Health, notification or location prompt. Launch, a resume, a profile that just loaded and a setting that arrived from iCloud never do.
- Functions that could prompt say so: `promptIfNeeded`, `requestAuthorizationIfNeeded`, `requestAccess`, `requestPermission`. Pass `false` wherever the user didn't just ask. `WaterWeather.requestPermission` is the only call that may show the location prompt.
- Setup asks for each permission only after saying why.
- One Health sheet asks for everything likely to be needed: meals with active energy, plus water when it is tracked. Turning on a bonus later then needs no second sheet. Reading body details has its own sheet, on its own button, and so does lean body mass.
- Once iOS won't show a sheet again there is no button for it, only a line that says where to turn it on.
- A device that is refused doesn't turn the shared setting off. It stays on for the devices that can use it, and Settings says why this one can't.

## Consequences

- A setting can be on while this device can't act on it. Each such setting needs a line that says so.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/Onboarding/PermissionsStepView.swift`
- `simply-track/RootView.swift`
- `simply-track/Services/HealthBodyReader.swift`
- `simply-track/Services/HealthKitService.swift`
- `simply-track/Services/ReminderManager.swift`
- `simply-track/Services/WaterHealthStore.swift`
- `simply-track/Services/WaterReminderRefresh.swift`
- `simply-track/Services/WaterWeather.swift`
- `simply-track/Settings/PrivacySyncSettingsView.swift`
- `simply-track/Settings/WaterHealthAccessRow.swift`
- `simply-track/Settings/WaterWeatherViews.swift`
- `simply-track/TDEEEquationSettingsView.swift`
