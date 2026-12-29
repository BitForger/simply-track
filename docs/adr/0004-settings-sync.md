# ADR-0004: Settings sync by three-way merge

**Status:** Accepted
**Date:** 2026-12-28

## Context

Targets and settings should match on every device, but the profile also holds body details that must not leave the device (ADR-0002).

## Decision

- The profile on the device is the one the app reads. `SyncedSettings` is only its copy in iCloud. With iCloud off, or before anything arrives, the app has everything it needs.
- Age, sex, height, weight and lean body mass are left out on purpose. So is `useHealthSync`, because Health permission belongs to each device.
- Each device remembers what it and iCloud last agreed on (`settingsSyncBaseline`). What changed here since then stays, and everything else follows iCloud. Two devices that each change a different setting both keep their change.
- A device without a baseline is joining. Its own settings win only if they were set up after the last change in iCloud (`settingsSyncSetupDate`). Finishing setup clears the baseline, so answers given just now beat older settings.
- What a new profile or a skipped setup holds isn't anyone's choice. It is never sent and never wins over settings that arrive. When real targets replace the placeholder, the placeholder flag is cleared.
- When there are several records, every device picks the same one: the newest edit, then the oldest record, then the lowest ID. Records nobody has edited since sync was turned on tie, and then the first device's stays. The extra records are harmless and are left alone.
- A new version is never dated earlier than the one it replaces, even if another device's clock runs ahead.
- Changes are collected for half a second, because typing a target or turning a wheel changes the profile many times.
- When a sync fails, nothing is recorded as agreed, so the next change or launch tries again.

## Consequences

- Call `SettingsSync.reconcile` only while iCloud sync is on.
- A new synced setting has to be added to `SyncedSettings`, to `SharedSettingsValues` with its merge, and to the CloudKit schema.

## Applies to

- `simply-track/Services/SettingsSync.swift`
