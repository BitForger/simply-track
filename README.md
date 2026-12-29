# Pasa

Pasa is a SwiftUI calorie tracking app built on SwiftData. It focuses on fast food logging, clear daily and weekly progress, and optional HealthKit integration.

## Highlights

- Daily and weekly calorie progress with fixed Sunday-start week boundaries.
- Home dashboard weekly status uses `CalorieSummaryCalculator.weeklyProgress(...)` for consistent progress math.
- Profile-driven targets with selectable TDEE equations (Mifflin-St Jeor, Harris-Benedict, Katch-McArdle).
- Optional burn-adjusted max calories (base target + percentage of active calories burned).
- First-launch setup for your daily target, with optional Apple Health, reminders and iCloud.
- Everything stored on the device. Optional iCloud sync for dishes, foods, targets and settings; meals and water sync through Apple Health.

## Requirements

- Xcode 16+
- iOS 18+ (or compatible Apple platform destination configured by the scheme)
- HealthKit and notification permissions are optional and only needed for those features

## Run Locally

1. Open `Pasa.xcodeproj` in Xcode.
2. Select the `Pasa` scheme.
3. Pick a simulator or connected device.
4. Build and run.

On first launch, the app runs setup, then creates a `UserProfile` and seeds base food catalog entries.

## Current Project Layout

```text
pasa/
├── ContentView.swift                    # Root container, tab wiring, orchestration
├── HomeDashboardView.swift              # Daily/weekly cards, streaks, metabolism summary
├── LogEntriesView.swift                 # Entry list, edit/delete flows, history shortcuts
├── SettingsView.swift                   # Profile, targets, sync toggles, Health import
├── FoodEntrySheet.swift                 # Add Entry and Edit Entry sheet
├── Onboarding/                          # First-launch setup steps
├── TDEEEquationSettingsView.swift       # TDEE equation + lean body mass config
├── Services/
│   ├── CalorieSummaryCalculator.swift
│   ├── HealthKitService.swift
│   ├── HealthKitSyncCoordinator.swift
│   ├── ReminderManager.swift
│   ├── ReminderSchedule.swift
│   └── StreakCalculator.swift
├── Models/
│   ├── EntryPayloads.swift
│   ├── FoodCatalogSeed.swift
│   ├── TDEEEquation.swift
│   ├── WeeklyAggregateStatus.swift
│   └── Schemas/
│       ├── SimplyTrackSchemaV1.swift
│       ├── SimplyTrackSchemaV2.swift
│       ├── SimplyTrackSchemaV3.swift
│       ├── SimplyTrackSchemaV4.swift
│       ├── SimplyTrackSchemaV5.swift
│       ├── SimplyTrackSchemaV6.swift
│       ├── SimplyTrackSchemaV7.swift
│       └── SimplyTrackMigrationPlan.swift
└── PasaApp.swift                        # App entry, model container setup, persistence fallback
```

## Data Model Snapshot

- `FoodEntry`: consumed item, calories, timestamps, source, optional HealthKit sample ID.
- `FoodCatalogItem`: reusable food templates for quick logging.
- `OnDeviceFood`: a saved food that came from Apple Health and stays out of iCloud.
- `UserProfile`: body metrics, target settings, goal mode, sync/reminder preferences. On the device only.
- `WaterEntry`: one drink of water.
- `Dish`: a meal made from ingredients, logged by the serving.
- `SyncedSettings`: the copy of targets and settings that iCloud sync carries.

Active schema is `SimplyTrackSchemaV10`.

## Testing

- Unit tests live in `PasaTests/PasaTests.swift`.
- Current shared scheme includes the `PasaTests` test bundle.
- Most recent run in this workspace context: 8 passed, 0 failed.

## Additional Docs

- Architecture and service details: `AGENTS.md`
- Privacy policy: `PRIVACY.md`
- License: `LICENSE`

## Support

If Pasa is useful to you, you can support development on [Ko-fi](https://ko-fi.com/bitforger).

## Sync UX Notes (Oct 2026)

- Home always shows a `Sync` status section with the last known HealthKit sync result.
- If Health sync is enabled, launch/resume performs a passive active-calorie pull to keep Home targets in sync.
