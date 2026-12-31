# ADR-0020: Main-actor classes have a nonisolated deinit

**Status:** Accepted
**Date:** 2026-12-28

## Context

The project isolates everything to the main actor by default. The Swift runtime in iOS 18.6 and 26.2 can crash with "pointer being freed was not allocated" when one main-actor object is released inside another's isolated deinit. The deployment target is iOS 18.6.

## Decision

Every main-actor class that isn't a `@Model` declares `nonisolated deinit {}`, even though it looks empty and unneeded.

## Consequences

- Don't remove these as dead code.
- They can go once the deployment target is past every iOS version with the fault.

## Applies to

- `simply-track/Services/FoodEntryHealthQueue.swift`
- `simply-track/Services/HealthBodyReader.swift`
- `simply-track/Services/HealthKitService.swift`
- `simply-track/Services/HealthKitSyncCoordinator.swift`
- `simply-track/Services/OnboardingFlowModel.swift`
- `simply-track/Services/SettingsSaveController.swift`
- `simply-track/Services/WaterHealthStore.swift`
- `simply-track/Services/WaterHealthSync.swift`
- `simply-track/Settings/HealthFoodImportModel.swift`
- `simply-track/Settings/WaterHealthAccessRow.swift`
- `simply-track/simply_trackApp.swift`
