# ADR-0002: Health data stays on the device

**Status:** Accepted
**Date:** 2026-12-28

## Context

Apple Health already carries meals and water between a person's devices. Until schema V10, Pasa also sent them to iCloud, together with age, sex, height and weight. Pasa has to work fully with iCloud sync off.

## Decision

- Meals, water and the profile live in `default.store`, which is never opened with iCloud. Apple Health carries meals and water between devices.
- Dishes, Your Foods, targets and settings live in `synced.store`, which is a plain local file until iCloud sync is on.
- `SyncedSettings` is the copy of a profile's targets and settings that travels. It is written only while iCloud sync is on. **Never add body details, meals or water to it.**
- **Food data that came from Apple Health is only ever saved as an `OnDeviceFood`**, which iCloud can't sync. That includes foods from the Health import and any food logged again under a name that Health has given Pasa.
- The one way out is `YourFoods.update` with `savesToICloud`, which the user chooses in the Edit Food sheet and nowhere else. The food becomes a `FoodCatalogItem` with the same ID.
- Older builds didn't record which foods came from Health. When their store is split, a food may sync only if a meal logged in Pasa has its name and no meal from another app does. Any other stays on the device.
- A weather lookup keeps the day's heat and humidity, never a coordinate or a place.

## Consequences

- A new model, or a new field on a synced one, needs a decision about which side of this line it is on.
- Some foods that were typed in by hand stay on one device after the split, because Pasa can't tell. The user can move them.
- Code that offers foods reads both kinds through the `SavedFood` protocol.

## Applies to

- `simply-track/Models/Schemas/SimplyTrackSchemaV10.swift`
- `simply-track/Models/Schemas/SimplyTrackSchemaV11.swift`
- `simply-track/Services/StoreLayout.swift`
- `simply-track/Services/WaterWeather.swift`
- `simply-track/Services/YourFoods.swift`
- `simply-track/Settings/FoodEditorSheet.swift`
- `simply-track/Settings/HealthFoodImportModel.swift`
- `simply-trackTests/YourFoodsTests.swift`
