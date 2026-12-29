# ADR-0014: The water target and the weather

**Status:** Accepted
**Date:** 2026-12-28

## Context

Water tracking is optional. Its target is an estimate from body details, activity and heat.

## Decision

**The estimate**
- Water turnover comes from Yamada et al. 2022, *Science*, equation 1. The athlete, altitude and development-index terms are left at 0.
- 85% of turnover comes from drinks and food, and 20% of that is assumed to be food, so drinks are 0.85 × 0.80 of it.
- The activity level is already in the base. Only active energy beyond what it implies adds water, at 1 mL a kcal.
- Sweat level scales only the additions for heat and activity.
- The additions share a cap. Activity gives way first.
- A person's own number replaces the estimate. Without one the target follows the estimate.

**The weather**
- The day's weather, when the profile asks for it, stands in for the typical climate.
- The hourly forecast is used. The daily one only has the lowest and highest humidity, not the one that goes with the highest temperature.
- Weather is looked up at most once a day, on return to the app or when the setting is switched on, and only where location is already allowed. The setting is shared between devices but works only on those.
- Location is approximate, while in use, one reading at a time. Its delegate is also called when the manager is made, before anyone has answered, and that call is ignored.
- Errors aren't printed, because a location or weather error can name the place.
- The Apple Weather mark and legal link are required wherever weather data shows.

**Entries**
- A drink is a `WaterEntry`, not a `FoodEntry`, which counts toward streaks, logged days and recents.
- The day moves at midnight and on return to the app, so an app left open doesn't show yesterday's water. `ContentView` queries from yesterday on, because Log shows both days. That lower bound only gets older while the app stays open, so it never cuts off a later day.

## Consequences

- The target is an estimate for healthy adults. Settings says so and links to the source.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/Models/Schemas/SimplyTrackSchemaV8.swift`
- `simply-track/Models/SweatLevel.swift`
- `simply-track/Models/WaterClimate.swift`
- `simply-track/Services/WaterTargetCalculator.swift`
- `simply-track/Services/WaterWeather.swift`
- `simply-track/Settings/WaterSettingsView.swift`
- `simply-track/Settings/WaterWeatherViews.swift`
