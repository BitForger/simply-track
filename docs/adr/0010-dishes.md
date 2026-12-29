# ADR-0010: Dishes

**Status:** Accepted
**Date:** 2026-12-28

## Context

A dish is made of ingredients and logged by the serving. It syncs through iCloud, may be opened by an older or newer Pasa, and comes back from Health as an ordinary meal.

## Decision

**Storage**
- Ingredients are stored as JSON inside the dish. As separate records, iCloud could deliver a dish with only some of them, and it would show too few calories.
- The JSON has a version, so a later format is recognized instead of misread. Data that can't be read decodes to nil, which must never be treated as "no ingredients". Such a dish can't be logged or edited, only deleted.
- An ingredient is a copy. Changing the food it came from doesn't change the dish.
- An amount is free text, as everywhere in Pasa, and may be empty. A quantity multiplies it, so two cups of a food saved as "1 cup" need no retyping. Zero calories is fine: water, salt.

**Logging**
- Calories per serving are kept exact and rounded once, after multiplying by the portion.
- A logged dish is a snapshot, so later edits to the dish leave the log alone.
- A dish is never saved to Your Foods, where it would be a second copy. That includes one logged again from a recent chip, and one that comes back through the Health import, whose cached results are filtered again.
- While typing, a dish replaces a recent with the same name, because only the dish can ask for a portion. Two dishes may share a name, so suggestions identify them by ID.
- A dish can't be an ingredient, and an existing entry can't be turned into a dish. Neither form offers them.

**Editing**
- A quantity alone doesn't count as something typed, since nothing is lost with it.
- Decimal commas and points both work.
- Calories are formatted without converting to `Int`, which would crash on a number too large for it.

## Consequences

- Changing the ingredient format means raising its version and still reading the old one.

## Applies to

- `simply-track/DishIngredientForm.swift`
- `simply-track/DishPortionSheet.swift`
- `simply-track/FoodEntrySheet.swift`
- `simply-track/Models/DishDraft.swift`
- `simply-track/Models/DishIngredient.swift`
- `simply-track/Models/Schemas/SimplyTrackSchemaV9.swift`
- `simply-track/Services/DishCalculator.swift`
- `simply-track/Services/FoodSuggestionService.swift`
- `simply-track/Services/HealthImportCandidateService.swift`
- `simply-track/Services/YourFoods.swift`
- `simply-track/Settings/HealthFoodImportModel.swift`
