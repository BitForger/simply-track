# ADR-0006: Apple Health sync rules

**Status:** Accepted
**Date:** 2026-12-28

## Context

Health is how meals and water move between devices (ADR-0002). It is also shared with other apps, it reports nothing instead of failing when access is missing, and it can't be read while the phone is locked. A wrong rule here loses someone's history or counts a meal twice.

## Decision

**Whose sample it is**
- Pasa writes `localEntryID` into its samples. A valid one marks Pasa's own entry (`manual`, with that ID). Any other sample belongs to another app (`healthKit`, with the sample's UUID as its ID).
- Another app's sample always has an ID equal to its sample ID, and Pasa's never does. `FoodEntrySourceRepair` uses that to fix entries older builds labeled as Health's, without any stored state.
- Another app's meals and water are never written back. They would count twice in Health, or return after that app deleted them.

**What is read**
- Every launch pulls the last 2 days, so meals added in other apps show in Log's Today and Yesterday even if Pasa wasn't opened.
- Pasa's own samples also come from Health's change feed, however old. The first look on a device has no anchor and brings the whole history back. Other apps' samples come only from the 2-day pull, not from years of someone else's history.
- An anchor is saved only once its changes are in the store. It is a file left out of backups, because it belongs to one device's Health data and a restored phone must read its history afresh.
- Body details, including lean body mass, are read once, when the user asks, and never written. A missing value can mean that Health has none or that Pasa may not read it, because HealthKit doesn't say which. Values outside what Pasa's pickers offer are left out.

**What is deleted**
- An entry is deleted only when Health reports its sample deleted and no other sample for it is left, since an edit replaces the sample and reports the old one as deleted.
- The first look deletes nothing. Health also lists deletions from before Pasa followed them, and those entries were kept until now.
- When more than 3 entries and more than half of all matched ones would go at once, nothing is deleted. That is Health data being erased, or Health's iCloud sync being switched off with "Delete from iPhone", not someone deleting meals.
- The newest thousand IDs deleted in Pasa are remembered between launches, so a sample still in Health, or a sync that started earlier, can't bring one back. Another app's entries aren't remembered. Pasa can't delete their samples, so the next pull brings them back.

**What is written**
- Writes run one at a time, in order. Water has its own queue.
- Health's changes are applied before a push, so an entry deleted on another device isn't written again.
- A replacement is saved before the old sample is deleted. Otherwise an edited entry would be missing from Health for a moment, which looks like a deletion.
- The newer `updatedAt` wins. When both are the same version, only the sample ID is noted, because it is how a later deletion is recognized. The store is saved after a sync for the same reason.
- Water is pushed for the last 14 days, so widget and reminder logs still reach Health after some days away. An edited drink is pushed however old it is.

**What it reports**
- Without access HealthKit returns nothing instead of failing. That isn't recorded as a sync.
- A change feed or water sync that can't be read is skipped, usually because the phone is locked. The next one catches up.
- A failed read of active calories doesn't change the sync status. Home shows a note and Sync details says "Unavailable".
- Water access is separate from meal access.

## Consequences

- A sample that is merely missing never deletes anything, so an entry can outlive its sample.
- Changing the shape of the metadata breaks the link to every sample already written.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/Services/FoodEntryHealthQueue.swift`
- `simply-track/Services/FoodEntrySourceRepair.swift`
- `simply-track/Services/HealthBodyReader.swift`
- `simply-track/Services/HealthChanges.swift`
- `simply-track/Services/HealthKitService.swift`
- `simply-track/Services/HealthKitSyncCoordinator.swift`
- `simply-track/Services/WaterHealthStore.swift`
- `simply-track/Services/WaterHealthSync.swift`
- `simply-track/TDEEEquationSettingsView.swift`
- `simply-trackTests/HealthChangesTests.swift`
