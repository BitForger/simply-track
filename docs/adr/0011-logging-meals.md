# ADR-0011: Logging meals

**Status:** Accepted
**Date:** 2026-12-28

## Context

Meals are logged from Home, Log, the Kitchen and a sheet, often with one tap. The screens stay open for a long time.

## Decision

- "Now" is stored as no time and resolved at the moment of logging. A time chosen when the screen opened would be hours old. Where a picker needs a value and an upper bound, both come from the same instant, or "now" would start out past its own limit.
- A time the user chose survives filling the form from a food.
- The Log draft belongs to `LogEntriesView`, so it outlives Edit mode, which hides the form.
- A food logged with one tap stays logged, so the sheet's Cancel becomes Done. Logging a dish finishes the sheet, as Save does.
- When editing an entry, today's total leaves that entry out, so the footer counts it once.
- A suggestion that matches what is already in the form isn't offered again.
- Every saved entry plays one success haptic, including one-tap logging while the sheet is up. Deleting and Undo play none.
- "No Meals Yet" means that both days are empty, water included.
- Every device seeds its own Suggested foods, so iCloud can deliver a second copy at any time. Copies that match in name, amount and calories are removed, keeping the lowest ID so that every device keeps the same one. Your Foods are never touched.

## Consequences

- A new way to log goes through `ContentView.addEntry`, which saves, plays the haptic and queues the Health write.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/DishPortionSheet.swift`
- `simply-track/FoodEntrySheet.swift`
- `simply-track/LogEntriesView.swift`
- `simply-track/Models/FoodEntryDraft.swift`
- `simply-track/Services/CatalogSeeder.swift`
- `simply-track/Services/FoodSuggestionService.swift`
