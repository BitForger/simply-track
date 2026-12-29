# ADR-0009: Views hold values, not live models

**Status:** Accepted
**Date:** 2026-12-28

## Context

iCloud and Health change the store while screens are open. Reading a deleted model can crash, and a `@Query` array can be out of date after an `await`.

## Decision

- A sheet or alert that outlives the row it came from keeps a copy of the values it shows (`DishPortionSnapshot`, `DishEditorTarget`, `FoodEditorTarget`, `KitchenView.PendingDelete`), because the model can be deleted while it is up. The dish editor looks its dish up by ID when it saves or deletes. A dish that is gone by then isn't made again: the save fails and says so.
- A pushed page runs its own query by ID. It doesn't reliably hear of changes to what its parent passed in. Its result can still hold a dish that was just deleted, so the page skips one without a `modelContext`.
- Code that runs after an `await` fetches from the store again. Merging into an old array inserts the same entry twice.
- The recent foods are a snapshot in `@State`, so chips and rows don't move under the finger while someone logs. They refresh on appear, when the app becomes active, and when entries change while the list is empty.
- Numbers a sheet only shows, such as today's total, are plain `let`s, so they stay current while it is open.
- State that should survive closing a page belongs to the view above it. The Kitchen tab owns the Health import, so its 10-minute cache outlives Your Foods.

## Consequences

- A new sheet for something stored takes an ID and values, never the model.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/DishDetailView.swift`
- `simply-track/DishEditorSheet.swift`
- `simply-track/DishPortionSheet.swift`
- `simply-track/FoodEntrySheet.swift`
- `simply-track/HomeDashboardView.swift`
- `simply-track/KitchenView.swift`
- `simply-track/LogEntriesView.swift`
- `simply-track/Models/DishDraft.swift`
- `simply-track/Services/WaterHealthSync.swift`
- `simply-track/Settings/FoodEditorSheet.swift`
- `simply-track/Settings/HealthFoodImportModel.swift`
