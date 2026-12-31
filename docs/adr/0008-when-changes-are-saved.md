# ADR-0008: When changes are saved

**Status:** Accepted
**Date:** 2026-12-28

## Context

SwiftData's autosave can take seconds. A meal logged just before the app is closed would be lost.

## Decision

- Logging, editing or deleting a meal, a drink or a dish saves at once.
- A dish delete saves twice. The first save writes whatever else was waiting, so that a rollback after a failed delete takes back only the delete.
- A dish is encoded before anything is changed, and a failed save leaves the store as it was.
- Settings share one `SettingsSaveController`. Changes wait a moment, so a burst is written once. Leaving a page, or finishing a typed target, saves right away.
- A typed target goes into the profile while it is typed, so closing the app with the keyboard up doesn't lose it. One that is too large is limited at once, since more digits can't fix it. One that is too small may only be half typed, so it waits until the field loses focus or the page closes. Text that still says what is stored is never written back, because the shown number is rounded.
- Each Settings page gets the controller handed to it, because a pushed page doesn't inherit environment values set inside the list.

## Consequences

- New code that changes user data calls `save()` itself and handles the failure.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/DishDetailView.swift`
- `simply-track/Models/DishDraft.swift`
- `simply-track/Services/SettingsSaveController.swift`
- `simply-track/Services/TargetInput.swift`
- `simply-track/Settings/TargetsSettingsView.swift`
- `simply-track/Settings/WaterSettingsView.swift`
- `simply-track/SettingsView.swift`
