# ADR-0003: Two stores, the split and startup recovery

**Status:** Accepted
**Date:** 2026-12-28

## Context

ADR-0002 needs two stores. Every earlier build kept everything in `default.store`, and nothing in it may be lost on the way.

## Decision

**Opening**
- Both stores are opened with full URLs. Without one, SwiftData puts a store in the App Group once the app has one, which would open an empty store in place of the user's history.
- SwiftData makes every table in both files, but reads and writes each model only in the store its configuration names. A test reads `synced.store` to check that no meal, drink or profile is in it.
- Turning iCloud on or off opens the same two files and moves nothing.
- V8 to V11 only add models and fields, so a store migrates without a migration plan. A test opens a V7 store the way the app does.

**The split**
- The old store itself says whether a split is needed: it is while `default.store` still holds foods or dishes. No separate flag can get out of step with it, even after a restored backup. A table that can't be read counts as holding rows; a store without the dish table counts as holding none.
- That check opens the file read-write, because a store that wasn't closed cleanly can't be read otherwise.
- The check and the snapshot wait up to 2 seconds for a lock. iOS 27 can still hold one while it closes the previous container, and a locked table would otherwise count as holding rows.
- The split copies foods and dishes, checks through a new container that they are on disk, and only then removes the originals. It matches by ID, so one that was cut short can run again. A dish that changed since then is copied again.
- Ingredient data is copied as it is, so ingredients this build can't read survive.
- If the split fails, `default.store` is opened whole, on this device only, so nothing is out of reach. The next launch tries again. Until it succeeds iCloud can't be turned on, because the single store still holds meals and body details.

**Recovery**
- The local store is the default, and the fallback when iCloud can't be opened.
- When it can't be opened, launch takes a consistent SQLite snapshot, removes the store's `-shm` and `-wal` files and tries once more. Those files can hold the newest writes, so a store that opens by itself keeps them.
- Snapshots are for the split and for recovery, not for every launch. Six are kept, enough for three of each store.
- A failure to create Application Support is only printed, because opening the store reports the same problem properly a moment later.
- `AppPersistence.enableCloudSync` reopens the stores while the app runs. It never runs recovery, which must not remove files from a store that is open. If it fails, the current container stays.
- Views are keyed on `AppPersistence.generation`, so they remount against the new container.

**When iCloud is full or can't be opened**
- The Settings tab gets a badge, the Privacy & Sync row says what is wrong, and the reason is under the iCloud switch. Everything stays usable on the device, so nothing interrupts, covers or moves the app. The banner this replaced covered the title and the Back button of every screen.
- Turning the switch off clears all three, because then nothing is waiting to sync.
- Opening the store doesn't contact iCloud, so it succeeds even when iCloud is full. The failure comes later, in the event Core Data posts when an upload ends. `AppPersistence` listens for that from launch, and the reason stays until an upload succeeds.
- Only `CKError.quotaExceeded` counts, whether it is the error itself, one of the errors by item, or an underlying error. `limitExceeded` is about the size of one request.
- iOS can report the failure as a bare `partialFailure` with no errors inside. [Developers have reported this, and one sees the full error from iOS 27.2](https://developer.apple.com/forums/thread/830420). A bare one could have any cause, so Pasa says nothing rather than guess.

## Consequences

- Backup, recovery and the split all assume the stores are in the app's own Application Support folder.
- Queries see nothing of the foods and dishes an old build left in `default.store` until `StoreLayout.split(in:)` has run.

## Applies to

- `simply-track/Models/Schemas/SimplyTrackSchemaV10.swift`
- `simply-track/Models/Schemas/SimplyTrackSchemaV11.swift`
- `simply-track/Models/Schemas/SimplyTrackSchemaV9.swift`
- `simply-track/ContentView.swift`
- `simply-track/Services/CloudStorageQuota.swift`
- `simply-track/Services/SettingsSummary.swift`
- `simply-track/Services/StoreLayout.swift`
- `simply-track/Settings/PrivacySyncSettingsView.swift`
- `simply-track/SettingsView.swift`
- `simply-track/simply_trackApp.swift`
- `simply-trackTests/CloudStorageQuotaTests.swift`
- `simply-trackTests/StoreLayoutTests.swift`
- `simply-trackTests/WaterTests.swift`
