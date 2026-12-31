# Pasa Architecture Guide

This document describes the current architecture and major data flows for Pasa.

## Overview

Pasa is a SwiftUI + SwiftData app with four primary user surfaces:

- `HomeDashboardView` for the day's progress, water (when tracked), the week's consistency and weekly guardrail.
- `LogEntriesView` for entry CRUD, with the inline entry form at the top.
- `KitchenView` for dishes (make, read, log) and Your Foods.
- `SettingsView` for profile, targets, water, sync and reminders.

`ContentView` orchestrates these surfaces, coordinating persistence and HealthKit-related refresh actions. `RootView` shows first-launch setup on a new install and `ContentView` otherwise.

## Comments and Decisions

- Code here has no comments, including documentation comments, `MARK:` labels and file headers (`docs/adr/0001-no-comments-in-code.md`). Say what code does with names and tests.
- The reasons behind the code are in `docs/adr/`. **Before changing a file, search that folder for its name** (`grep -l HealthKitService.swift docs/adr/*.md`). Record a new decision there in the same PR, and file an issue for a shortcut.
- `python3 Scripts/comments.py lint` enforces this on every PR. `Scripts/comments-baseline.json` holds how many comment lines each file may still have; `update` only lowers it. The `/delete-comment` skill (`.claude/skills/delete-comment/`) sorts and removes comments that get in, and a hook in `.claude/settings.json` stops Claude from opening a pull request until that is done.

## Workspace Structure

```text
pasa/
├── RootView.swift
├── ContentView.swift
├── HomeDashboardView.swift
├── LogEntriesView.swift
├── SettingsView.swift
├── FoodEntrySheet.swift
├── AllFoodsSheet.swift
├── KitchenView.swift
├── DishDetailView.swift
├── DishEditorSheet.swift
├── DishIngredientForm.swift
├── DishPortionSheet.swift
├── LogEntryForm.swift
├── EntryFormRows.swift
├── QuickLogRow.swift
├── WaterCard.swift
├── WaterAmountSheet.swift
├── WaterDayView.swift
├── WaterReminderRefresher.swift
├── EntryFormFooter.swift
├── Onboarding/
│   ├── OnboardingFlowView.swift
│   ├── WelcomeStepView.swift
│   ├── AboutYouStepView.swift
│   ├── TargetStepView.swift
│   ├── PermissionsStepView.swift
│   ├── RestoreWaitingView.swift
│   ├── SetupSaveAlert.swift
│   └── OnboardingChrome.swift
├── SyncDetailsView.swift
├── TDEEEquationSettingsView.swift
├── Settings/
│   ├── FoodEditorSheet.swift
│   ├── HealthFoodImportModel.swift
│   ├── PrivacySyncSettingsView.swift
│   ├── NotificationPermissionNotice.swift
│   ├── ProfileSettingsView.swift
│   ├── TargetsSettingsView.swift
│   ├── WaterSettingsView.swift
│   ├── WaterReminderSection.swift
│   ├── WaterWeatherViews.swift
│   └── YourFoodsSettingsView.swift
├── Services/
│   ├── CalorieSummaryCalculator.swift
│   ├── CatalogSeeder.swift
│   ├── CloudStorageQuota.swift
│   ├── DishCalculator.swift
│   ├── FirstUseDay.swift
│   ├── FoodEntryDeletionService.swift
│   ├── FoodEntryHealthQueue.swift
│   ├── FoodEntrySourceRepair.swift
│   ├── FoodSuggestionService.swift
│   ├── HealthKitService.swift
│   ├── HealthKitSyncCoordinator.swift
│   ├── HealthBodyReader.swift
│   ├── HealthChanges.swift
│   ├── ICloudRestoreDetector.swift
│   ├── OnboardingCompletion.swift
│   ├── OnboardingFlowModel.swift
│   ├── OnboardingGate.swift
│   ├── ProfileStore.swift
│   ├── QuickLogSession.swift
│   ├── ReminderManager.swift
│   ├── ReminderSchedule.swift
│   ├── SettingsSaveController.swift
│   ├── SettingsSummary.swift
│   ├── SettingsSync.swift
│   ├── StoreLayout.swift
│   ├── StreakCalculator.swift
│   ├── SyncStatusFormatter.swift
│   ├── TargetInput.swift
│   ├── TodayStrokeAnimation.swift
│   ├── WaterNotificationDelegate.swift
│   ├── WaterReminderManager.swift
│   ├── WaterReminderPlanner.swift
│   ├── WaterReminderRefresh.swift
│   ├── WaterReminderSchedule.swift
│   ├── WaterTargetCalculator.swift
│   ├── WaterWeather.swift
│   ├── WaterWidgetSync.swift
│   ├── WeekConsistencyCalculator.swift
│   └── YourFoods.swift
├── Models/
│   ├── ActivityLevel.swift
│   ├── BiologicalSex.swift
│   ├── DishDraft.swift
│   ├── DishIngredient.swift
│   ├── EntryPayloads.swift
│   ├── FoodCatalogSeed.swift
│   ├── FoodEntryDraft.swift
│   ├── FoodEntryFormValidation.swift
│   ├── NutritionGoal.swift
│   ├── TDEEEquation.swift
│   ├── UnnamedHealthMeal.swift
│   ├── WeightLossPace.swift
│   ├── WaterClimate.swift
│   ├── SweatLevel.swift
│   └── Schemas/
│       ├── SimplyTrackSchemaV1.swift
│       ├── SimplyTrackSchemaV2.swift
│       ├── SimplyTrackSchemaV3.swift
│       ├── SimplyTrackSchemaV4.swift
│       ├── SimplyTrackSchemaV5.swift
│       ├── SimplyTrackSchemaV6.swift
│       ├── SimplyTrackSchemaV7.swift
│       ├── SimplyTrackSchemaV8.swift
│       ├── SimplyTrackSchemaV9.swift
│       ├── SimplyTrackSchemaV10.swift
│       ├── SimplyTrackSchemaV11.swift
│       └── SimplyTrackMigrationPlan.swift
└── PasaApp.swift
PasaShared/            (app and widget extension)
├── BodyUnits.swift
├── WaterVolume.swift
├── WaterInbox.swift
├── WaterWidgetSnapshot.swift
├── WaterWidgetStore.swift
└── LogWaterIntent.swift
PasaWidgets/           (widget extension)
├── PasaWidgetsBundle.swift
├── WaterWidget.swift
├── WaterTimeline.swift
├── WaterWidgetViews.swift
├── WaterGlass.swift
├── WaterControl.swift
├── Assets.xcassets
├── Info.plist
└── PasaWidgets.entitlements
```

## What is stored where

**Pasa must work fully with iCloud sync off, which is the default, and with Apple Health off.** Everything it shows is read from the two stores on the device.

| Data | On the device | Between devices |
| --- | --- | --- |
| Meals, water | `default.store` | Apple Health only |
| Age, sex, height, weight, lean body mass | `default.store` (`UserProfile`) | Never. Entered on each device, or filled in from Health on request |
| Targets and settings | `default.store` (`UserProfile`) | iCloud, as a copy (`SyncedSettings`) |
| Dishes, foods typed in Pasa, Suggested foods | `synced.store` | iCloud |
| Foods from Apple Health (`OnDeviceFood`) | `default.store` | Never, unless the user saves one in iCloud |

App Review guideline 5.1.3 doesn't allow personal health information in iCloud. **Never put a meal, a drink, or a body detail in a model listed in `SimplyTrackSchemaV11.syncedModels`.** The same goes for food data from Apple Health: it's saved as an `OnDeviceFood`, and only the user moves one to iCloud, with Save in iCloud in Edit Food. One used as a dish ingredient is copied into the dish, which syncs.

## Core Domain Models

### FoodEntry

- Stored in SwiftData.
- Represents one consumed item.
- Includes calorie value, consumed time, source (`manual` or `healthKit`), and optional HealthKit sample ID.

### FoodCatalogItem

- Food template shown in All Foods and inline suggestions. `isUserAdded` = Your Foods.
- Supports seeded entries and user-added entries (`isUserAdded`).

### OnDeviceFood and `YourFoods` (`Services/YourFoods.swift`)

- One of Your Foods that came from Apple Health, or may have. Views and services take `[any SavedFood]`, which is both kinds together (`ContentView.savedFoods`).
- The Health import always makes these. `YourFoods.addIfNew` does too when a logged food has the name of another app's meal, so tapping a recent can't send it to iCloud.
- `YourFoods.update(... savesToICloud:)` is the only way one becomes a `FoodCatalogItem`.

### Dish

- Stored in SwiftData. `name`, `servings` (1–100), `ingredientsData`, `recipeText` (one step per line). One kind covers a pot that makes 6 and a usual breakfast that makes 1.
- Ingredients (`DishIngredient`: name, free-text amount, calories for that amount, quantity) are versioned JSON inside the dish (`DishIngredients`), not records of their own, so iCloud can't deliver a dish with only some of them.
- `dish.ingredients` is nil when the data can't be read. **Never treat that as 0 calories, log it, edit it or write over it**; it can only be deleted.
- Logging one adds a single plain `FoodEntry` (a snapshot, rounded once after multiplying). Editing or deleting a dish never changes logged entries, and a dish never goes into Your Foods: `YourFoods.addIfNew` skips dish names, and so does the Health import.

### WaterEntry

- Stored in SwiftData. One drink of water: `milliliters`, `consumedAt`, `updatedAt`, `source`, `healthKitSampleIdentifier` (unused until Health water sync).
- Not a `FoodEntry`, which would count toward streaks, logged days and recents. Water never goes through the food Health queue.

### UserProfile

- Stores demographics, activity multiplier, goal mode, and personalization flags.
- Stores manual targets (`dailyCalorieTarget`, `weeklyCalorieTarget`) and recommendation inputs.
- Stores privacy/sync flags (`useHealthSync`, `enableReminders`, `includeActiveCaloriesInMax`, `autoSaveToCatalog`).
- Supports TDEE equation choice + optional lean body mass.
- Water: `tracksWater` (off), `customWaterTargetMl` (nil follows the estimate), `waterClimate`, `sweatLevel`, `adjustsWaterForActivity`, `adjustsWaterForWeather` (off).
- Water volumes are always stored in mL. `WaterVolume` shows mL or fl oz following `BodyUnits`.
- Height and weight are always stored in cm and kg. `BodyUnits` (UserDefaults `bodyUnits`, US by default in US-measurement locales) only changes how they're shown.
- `hasEnteredBody` records that someone gave their body details. Set them through `enterBody(_:_:)`, and ask `ProfileStore.hasBody(_:)`, which also counts a body from before V11 that differs from the defaults. Never compare with the defaults directly.
- Read it through `ProfileStore.best(in:)`, never `profiles.first`, and handle there being none (before launch has made one).

### SyncedSettings (`Services/SettingsSync.swift`)

- The profile's targets and settings as they travel through iCloud (`SharedSettingsValues`). The app always reads the profile; this is only its copy, written while iCloud sync is on. `useHealthSync` stays out because Health permission belongs to each device. A new profile setting that should sync goes in both, in `merged`, and in the CloudKit schema.
- `SettingsSync.reconcile` is a three-way merge against what both last agreed on (`settingsSyncBaseline`): a change made here stays, the rest follows iCloud. A joining device takes what iCloud has, unless its own setup is newer than the last change there. Untouched defaults and the 2,000 placeholder are never sent and never win.
- `.settingsSync(profile:)` on `ContentView` runs it half a second after either side changes, and never with iCloud off.

### ProfileStore (`Services/ProfileStore.swift`)

- The one place a profile is chosen, created (`current(in:)`, Health sync off unless the device already had access) and de-duplicated. Older builds could create dozens on first launch.
- `best(in:)` prefers entered body, goal or targets, then finished setup, then switched settings (including water tracking).
- `deduplicate(in:)` deletes a profile only when `isRedundant(_:keeping:)` says nothing would be lost: default body and goal, factory or identical targets, no switched setting the winner lacks, and no water choice the winner doesn't hold. Two edited profiles are both kept. **When in doubt, don't delete.**

## Calculation Services

### CalorieSummaryCalculator (`Services/CalorieSummaryCalculator.swift`)

- `dailyTotal(from:on:)`
- `weekRange(for:calendar:)`
- `weeklyTotal(from:around:calendar:)`
- `remainingWeeklyCalories(total:target:)`
- `dailyLimit(target:goal:activeCalories:includesActiveCalories:)`: the target plus `goal.burnMultiplier` (`NutritionGoal`: 0.8 for lose weight, else 1.0) × active calories when Adjusted max is on. Home and the Log form both use it, so they can't disagree.
- `remainingAfterMeal(calories:consumedAt:now:todayTotal:dailyLimit:calendar:)`: limit − today's total − the meal, negative when over. Nil without calories, without a limit (nil or ≤ 0), or when the meal isn't on today's date.

Important behavior:

- Weekly boundaries use a fixed Sunday-start Gregorian calendar.
- Home's week judgments (on-target days, heading over, above) come from `WeekConsistencyCalculator`, not from this type.

### WaterTargetCalculator (`Services/WaterTargetCalculator.swift`)

- `waterTurnover(...)` is eq. 1 of Yamada et al. 2022 (Science). Drinks are `0.85 × 0.80` of turnover.
- `target(for:activeCaloriesToday:weather:)` returns `WaterTarget` (base, heat, activity, isCustom, total), parts rounded to 50 mL. Base is the mild climate (20 °C, 50%), at least 1,000. Heat is the climate's difference from it, never negative; with `adjustsWaterForWeather` and a `DayWeather`, that temperature (clamped 0–45 °C) and humidity (0–100%) replace the climate preset. Activity (only with `adjustsWaterForActivity`) is 1 mL per active kcal beyond `BMR × (activityMultiplier − 1.1)`. Both scale with `SweatLevel` and are capped at 1,500 together, activity giving way first. A custom target replaces the total.
- `customTarget(fromInput:units:)` clamps to 1,000–5,000 mL. `dailyTotal(from:on:calendar:)` sums a day. Sum water only through it, `entries(_:on:)` or `unique(_:)`: two devices sharing iCloud and Health can each import a drink, and records with one ID count once.
- The target is an estimate; the Settings page says so and links the paper. See `docs/2027.1-water-plan.md`.

### WaterWeather (`Services/WaterWeather.swift`)

- "Heat where you are": optional, off by default. Approximate (`kCLLocationAccuracyReduced`, `NSLocationDefaultAccuracyReduced`), when-in-use, one-shot location, then WeatherKit hourly: the hottest hour's temperature and humidity (the daily forecast has no matching humidity).
- Only `DayWeather` (day, °C, humidity) is kept, in UserDefaults `waterWeather`, per device. Never store or log a coordinate, place or history, and don't print location or weather errors.
- `WaterWeather.shared.refresh()` fetches once a day, retries a failure after an hour (`waterWeatherFailedAt`), never prompts, and drops the cache when location isn't allowed. `.waterWeatherRefresh(profile:)` on `ContentView` runs it on launch, becoming active and switching on.
- Every target caller passes `DayWeather.cached(...)` for today (Home, Settings, reminders, widget snapshot), from `@AppStorage(DayWeather.defaultsKey)` in views. The widget's `baseTargetMl` passes nil, and no temperature goes into the widget.
- `requestPermission()` is only for the Settings switch. The switch shows on only where location is allowed, so on another device a synced-on setting reads off until it's switched on there.
- Wherever weather values show, show `WeatherAttributionView` (Apple Weather mark and legal link). Both app entitlement files have `com.apple.developer.weatherkit`; the App ID needs the capability.

### DishCalculator (`Services/DishCalculator.swift`)

- Total and per-serving calories (exact), `loggedCalories(perServing:portion:)` (rounded, nil outside 1–10,000), `payload(for:portion:consumedAt:)`, and the wording: `servingsText` ("1½ servings"), `quantityText`, `amountText(for:)` ("2 × 1 cup"), `recipeSteps`.

### WeekConsistencyCalculator (`Services/WeekConsistencyCalculator.swift`)

`WeekConsistencyCalculator.summarize(dayTotals:loggedDays:todayIndex:dailyTarget:weeklyTarget:dayBonuses:firstTrackedIndex:)` is a pure function that returns a `WeekConsistency`. Home's Today card, Week section and Consistency section all read it.

- Each finished day (`i < today`) is `.notLogged`, `.onTarget` (total ≤ `dailyTarget + dayBonuses[i]`, strict) or `.over`. Today and later days are `nil`: today is never judged until it's over.
- Week state: `.above` when the week's total is over the bonus-adjusted weekly target (`weeklyTarget + Σ bonuses up to today`), a fact with no band. Otherwise `.headingOver` when the projection is more than 5% over that target, else `.fine`. There is no "below" state, so being under the weekly total is never a warning.
- Projection = past totals + `max(today's total, today's limit)` + days left × plan. The plan per later day is `min(dailyTarget, weeklyTarget / 7)`, so a weekly target below 7 × daily is followed at its weekly share. Unlogged days count as 0, so a forgotten day never causes a warning.
- `fitPerDay` = (adjusted weekly target − past totals) ÷ (days left + 1); `fitPerDayRounded` rounds to the nearest 10 for copy.
- Days before `firstTrackedIndex` (from `FirstUseDay`, set by first-launch setup) with nothing logged are neither counted as missed nor listed. The bowl draws nothing for them and VoiceOver skips them. Days with logged meals are judged as usual.
- With a zero or negative daily or weekly target, `hasTargets` is false, nothing is judged, and Home hides the count and the concern row.
- Burn bonuses are per day (`B_i` = multiplier × that day's active energy). Home builds them from `weeklyActiveCaloriesByDay` and passes each day's `limit` to the bowl.

### StreakCalculator (`Services/StreakCalculator.swift`)

- Computes current streak and week logging consistency statistics for dashboard UI.

### FoodSuggestionService (`Services/FoodSuggestionService.swift`)

- `recents(from:now:calendar:days:limit:)`: most often logged name + amount pairs of the last 30 days; values come from the newest entry. Health meals without a name are left out.
- `UnnamedHealthMeal` (`Models/`) is the one place for the name and amount such a meal is stored with ("Health Entry" / "Imported"). Entries already in the store carry those words, so changing them needs a migration.
- `isNewFood(_:catalog:dishes:)`: a trimmed, case-insensitive name that isn't in the catalog or a dish yet (blank is false). Gates "Save to Your Foods" in the sheet and the Log form.
- `inlineMatches(query:recents:catalog:dishes:amount:calories:limit:)`: name matches for the Add Entry field, dishes first, then recents, Your Foods and Suggested. A dish hides a recent of the same name and has the origin `.dish(id)`, which opens the portion sheet instead of filling the form.
- `dishMatches(_:query:)`: the dishes that can be logged, for All Foods.
- `catalogSections(_:query:)`: the filtered All Foods list.

### Quick log and undo

- `QuickLogSession`: what was logged with one tap while the Add Entry sheet is open.
- `FoodEntryDeletionService.delete(ids:from:)`: every delete (Undo, swipe, Edit mode) goes through it.
- `FoodEntryHealthQueue`: runs Health pushes and deletes in order, and keeps a sync that started earlier from bringing a deleted entry back.

## HealthKit + Reminder Services

### HealthKitService (`Services/HealthKitService.swift`)

- Handles HealthKit authorization checks/requests.
- Reads dietary energy samples into `CalorieEntryPayload` through the pure `HealthKitService.payload(sampleUUID:start:end:kilocalories:metadata:)`. A valid `localEntryID` in the metadata marks Pasa's own sample (`source` manual, same ID); anything else is another app's entry (`source` healthKit, ID = sample UUID).
- Reads active energy for burn adjustments, one bucket per day (`fetchActiveCaloriesByDay(from:to:)`, an `HKStatisticsCollectionQuery` anchored at the Sunday week start). `ContentView` keeps `weeklyActiveCaloriesByDay`; the day's and week's burn are its entry for today and its sum.
- Saves/deletes diet entries in HealthKit.
- Performs read-first sync merge logic using `updatedAt` precedence.

### Water (`Services/WaterHealthStore.swift`, `Services/WaterHealthSync.swift`)

- `.dietaryWater`, read and write, in mL, only while `useHealthSync` and `tracksWater` are both on. Water has its own access (`WaterHealthAccess`); `hasCurrentAuthorization()`, `isSharingDenied()` and `HealthSyncPhase` are about meals only, and a denied water permission changes neither them nor `useHealthSync`.
- Asked only from a user action: Track water with Health sync on, Allow Health Access in Settings › Water (`Settings/WaterHealthAccessRow.swift`), or turning on Health sync / Allow Health Access while water is tracked (one sheet with meals). Never on launch or when a profile arrives from iCloud.
- `WaterHealthSync.sync` is the one entry point: pull (2 days, same as meals), merge by ID (newer `updatedAt` wins; `localEntryID` marks Pasa's own), then push own entries of the last 14 days, and edited ones, that lack an up-to-date sample. `.waterHealthSync` runs it on launch, foreground and any change to recent water, so widget and reminder logs need nothing of their own. The reminder action doesn't touch Health.
- Writes run in order through its own queue, and a deleted ID can't be merged back. Deleting removes Pasa's sample whenever access is granted.
- Another app's water (`source` healthKit) shows the heart, can be edited and deleted like imported meals, and is never written back. As with meals, deleting it in Health leaves it in Pasa, and deleting it in Pasa lets the next pull bring it back.

### FoodEntrySourceRepair (`Services/FoodEntrySourceRepair.swift`)

- Run by `ContentView.task` on every launch. Relabels entries that are `healthKit` but whose ID differs from their sample ID: those are Pasa's own entries that older builds mislabeled. Real Health entries always have ID == sample ID. Idempotent, local fields only.
- `FoodEntry.isFromAppleHealth` (`source == healthKit`) drives the Log heart marker and hides Log Again. Don't override `source` when merging; `FoodEntryMergeService` writes the payload's source as is.

### HealthKitSyncCoordinator (`Services/HealthKitSyncCoordinator.swift`)

- View-facing observable state for authorization and sync status. There is no free-text status message.
- `HealthSyncPhase` (`off`, `needsAccess`, `syncing`, `neverSynced`, `synced(Date)`, `failed(lastSuccess:)`) comes from `phase(useHealthSync:)`; the first match wins in that order. The pure `static phase(useHealthSync:hasAccess:activeOperations:lastSuccess:lastError:)` is what tests cover.
- `lastSuccessfulSyncAt` and `lastErrorDescription` persist in UserDefaults (`lastHealthSyncSuccessAt`, `lastHealthSyncError`). A pull or sync that succeeds sets the first and clears the error, but only when Health access is granted, because HealthKit returns nothing instead of failing without access. Failed active-calorie reads don't touch either; they show as "Unavailable".
- Delegates platform operations to `HealthKitService`.

### SyncStatusFormatter (`Services/SyncStatusFormatter.swift`)

- `homeValue(for:now:)` for the Home row ("9:24", "Yesterday", "Dec 18", "Not yet", "Needs access", "Couldn't sync", "Off") and `lastSyncedText(_:now:)` for Sync details ("Today, 9:24", "Never").

### ReminderManager (`Services/ReminderManager.swift`)

- Schedules/disables one daily notification per meal that is on in `ReminderSchedule`, through a `ReminderNotificationCenter` that tests replace. `permission()` never prompts.
- `ReminderSchedule` (`Services/ReminderSchedule.swift`): Breakfast, Lunch, Dinner and Evening, each with a switch and a time. Only Evening (20:00) starts on. It lives in UserDefaults (`reminderSchedule`), so it's per device. Turning reminders on with every meal off turns Evening back on.
- `enableReminders` is the switch over all of them and is shared between devices (`SyncedSettings`); permission belongs to each. Launch, returning to the app and a change arriving from iCloud schedule it when already allowed, never prompt, and never turn the preference off. Privacy & Sync says when this device can't deliver it (Allow Notifications, or Open Notification Settings).
- Returns explicit status values consumed by `SettingsView` and `ContentView`. Reminder failures are shown in Settings only, not on Home.

### History and deletions (`Services/HealthChanges.swift`)

- Besides the 2-day pull, meals and water each read Health's change feed (`HKAnchoredObjectQuery`). The first look on a device brings back every meal and drink Pasa ever saved to Health; other apps' samples still come only from the 2-day pull.
- An entry is deleted only when Health reports its sample (`healthKitSampleIdentifier`) deleted and no sample for it is left, since an edit replaces the sample. **A sample that is merely missing never deletes anything.** The first look deletes nothing, and when more than 3 entries and more than half of all matched ones would go at once, it's Health data being erased and Pasa keeps its copy.
- Changes are applied before every push, so a meal deleted on another device isn't written again. Another app's meal is never written back.
- A replaced sample is saved before the old one is deleted, so an edited entry is never missing from Health.
- Anchors are files left out of backups (`HealthAnchorStore`) and are saved only after the store is. IDs deleted in Pasa are remembered between launches (`DeletedEntryIDs`).

### HealthBodyReader (`Services/HealthBodyReader.swift`)

- Reads age, sex, height and the latest weight, only from "Fill In from Apple Health" (`FillFromHealthButton`, in About You and Settings › Profile), with its own Health sheet. Pasa never writes them.
- `readLeanBodyMassKg()` reads the latest lean body mass, only from "Fetch from Health" in the TDEE Equation page, which asks for that one type. Nil means Health has none or Pasa may not read it; the page says both.

## Widget (`PasaShared/`, `PasaWidgets/`)

The `PasaWidgets` extension (`dev.bitforger.simplytrack.widgets`) has one "Water" widget (small, medium, accessory circular and rectangular) and a "Log Water" Control Center control. It never opens the SwiftData store and has no HealthKit or iCloud entitlement. The app and extension share only files in the App Group `group.dev.bitforger.simplytrack` (`WaterWidgetStore`; with no group container everything does nothing):

- `water-widget.json`: `WaterWidgetSnapshot`, written by the app (on/off, the day's total and target, the target without activity, quick amounts, units, `importedIDs`).
- `inbox/<uuid>.json`: one file per drink logged outside the app (`WaterInbox`), so two processes never overwrite one another.
- A widget shows `displayTotal`: the snapshot's total if it is today's, plus today's inbox logs not in `importedIDs`. The timeline reads the inbox before the snapshot so a log being imported is never missed. A second timeline entry at midnight shows 0 and the base target.
- `LogWaterIntent` (buttons, control, Shortcuts) appends to the inbox, only when the snapshot says water is on, reloads timelines and posts `.waterLoggedOutsideApp`.
- `WaterWidgetSync.importPending(into:)` inserts each log as a `WaterEntry` with the same ID, saves, writes the snapshot, and only then removes the files. `ContentView` runs it on launch (after the profile step), on becoming active and on that notification, water on or off.
- The `.waterWidgetSync(...)` modifier on `ContentView` publishes when today's water, the target, units, `tracksWater` or the day change. `publish` reloads only when the snapshot differs.
- A widget log reaches SwiftData, and so other devices, only when Pasa next opens.
- Widget colors are copies of `PasaWater`, `PasaCard` and `PasaOnAccent` in `PasaWidgets/Assets.xcassets`; change both together. Tinted and vibrant modes draw the glass in the system foreground with translucent buttons.

### Water reminders (`Services/WaterReminder*.swift`)

- Only when behind. `WaterReminderSchedule` (UserDefaults `waterReminderSchedule`, per device): off, 9:00 to 20:00, at most 4 a day (2–6), window at least 2 hours. `checkpoints` are evenly spaced strictly inside the window, rounded to 5 minutes.
- `WaterReminderPlanner.plan(...)` is pure. Today keeps a future checkpoint only if the total is more than 250 mL under `target × elapsed share of the window`; the body names that gap, at most 500 mL (16 fl oz). The next 2 days get every checkpoint, so reminders stop if the app isn't opened. After 1,000 mL within an hour, checkpoints wait until an hour after it. One-shot calendar triggers, IDs `water-reminder-<yyyyMMdd>-<index>`.
- `WaterReminderManager.shared` makes the pending `water-reminder-` requests match the plan, never touching meal ones. Updates run one at a time and the newest wins. It removes them all with water or reminders off or without permission, and prompts only with `promptIfNeeded`.
- `WaterReminderRefresh` builds the input from the store (today's active energy is remembered for launches that read no Health data) and handles the "Log 250 mL" / "Log 500 mL" (8 / 16 fl oz) buttons, whose identifiers carry the mL. `WaterNotificationDelegate` is installed in `PasaApp.init` so a background launch gets the tap; it saves to the main context and reschedules. Nothing is shown while the app is open.
- `WaterReminderRefresher`, a modifier on `ContentView`, reschedules on launch, on becoming active and when today's water, the target, tracking, units or the day change.

## First-launch setup

- `OnboardingGate.evaluate` runs in `PasaApp.init`, before any view can write. Setup shows only on an install with no trace of earlier use: no `onboarding.v1.done`, no finished profile, no profile, catalog item, entry, water entry or earlier-build UserDefaults key. A store that can't be read skips setup. `onboarding.v1.pending` brings back a setup that was cut short.
- `RootView` stages: setup, restoring, finishing the restore, app. `ContentView` isn't mounted during setup, so nothing is created or requested early.
- Four steps (`Onboarding/`): Welcome, About You, Your Target, Optional (Apple Health, reminder, iCloud). Permissions are only requested from their buttons.
- `OnboardingFlowModel` holds the answers and writes them only at the end. Skip writes 2,000 / 14,000 and Home says the target is a placeholder, above "Personalize Target", until they change. `OnboardingCompletion` never overwrites a profile that already holds entered data.
- `OnboardingCompletion.finish…` throws when the answers can't be saved. Nothing counts as finished then: the answers are rolled back, no key is written, setup stays open with "Couldn't Save Setup", and it comes back on the next launch.
- The same flow runs from Settings (Run Setup Again) and Home (Personalize Target: About You, then Your Target). Cancel writes no answers; Health and reminder buttons take effect when tapped. Targets are written only if the shown number changed.
- Restore: `ICloudRestoreDetector` looks for the SwiftData CloudKit zone (3 s limit). Restore switches the container in place and waits in `RestoreWaitingView` for `SyncedSettings`. Then the same flow in `.restored` mode asks for what iCloud doesn't carry: About You (Continue works without answers) and Apple Health, which brings the meals back. Going on before anything arrives leaves the 2,000 placeholder, which gives way when the settings come. No Suggested foods are seeded during that launch. Until the body details are entered, Home shows BMR and TDEE as "Not set" (`asksForBodyKey`).

## Design System (`simply-track/DesignSystem/`)

See `BRAND.md` for the full palette, contrast values, type and voice.


- Build on iOS defaults: system `List`/`Form`, default Dynamic Type styles, system controls, Liquid Glass. Custom UI is limited to the palette, `PasaMark` and `SteamTallyWeekView`.
- Colors live in `Assets.xcassets` as color sets with light/dark values; Xcode generates `Color.pasaDaily`, `.pasaWeekly`, `.pasaAbove`, `.pasaBelow`, `.pasaBackground`, `.pasaCard`, `.pasaBowl`, `.pasaBowlRim`, `.pasaBowlLabel`, `.pasaStrike`, `.pasaOnAccent`. `AccentColor` is forest green.
- Status colors: on track `.pasaDaily`, above target `.pasaAbove`, below target `.pasaBelow`. Don't use stock `.green`/`.orange`/`.red`/`.blue`.
- `ContentView` applies `.tint(.accentColor)` at the root and on its sheets, so system switches and pickers use forest.
- `PasaProminentLabel.swift`: `.pasaProminentLabel()` goes on the label of every `.borderedProminent` / `.glassProminent` button so it stays readable in dark mode. Not on toolbar buttons.
- `PasaListStyle.swift`: `.pasaListBackground()` on lists/forms, `.pasaRowBackground()` on rows.
- `PasaMark`: the app icon's mark in code (three strokes, the strike, bowl and rim), for setup, the restore screen and the empty Log. Its geometry is the icon artwork's; see `BRAND.md`.
- `SteamTallyWeekView`: the Week section visual (one steam stroke per day over a bowl). `SteamTallyWeekView.dailyTotals(from:now:)` builds its data from entries using the Sunday-start week and also returns `loggedDays`. The view takes `dailyLimits` (each day's target plus its burn bonus) and `loggedDays`: a stroke is forest within its own day's limit, a finished day with no entries draws as a dot, and the dashed line and stroke scale follow today's limit.

## UI Layer Responsibilities

### ContentView

- Queries only recent water entries (`recentWater`); `currentDay` moves at midnight and on return so Home's water total rolls over. `addWater`/`deleteWater` share the meal's success haptic.
- Active calories are kept while either Adjusted max or water's Active days needs them. Water never asks for Health permission.
- Launch order (`runLaunchTasks`): profile, legacy preference migration, entry source repair, Suggested foods (`CatalogSeeder`), reminder (only if enabled, without prompting), Health refresh.
- Removes duplicate Suggested foods (never Your Foods) when iCloud changes their count, and redundant profiles that older builds left.
- Hosts top-level navigation/tabs and shared app-state orchestration.
- Owns `HealthKitSyncCoordinator` lifecycle.
- Triggers initial refresh and write-through flows for profile + entries.
- Plays one `.success` haptic per saved entry: `savedEntryCount` goes up in `addEntry` (Save, one-tap, Log Again) and `updateEntry`, never on delete or Undo. The modifier sits on the root view, so one-tap logging still plays while the Add sheet is up.
- Logging, editing and deleting a meal or a drink calls `save()` at once. Autosave can take seconds, long enough to lose a meal if the app is closed.
- Merge sync results into `storedEntries()` (a fresh fetch), never the `@Query` array: after an `await` that array can be stale, and merging into it inserts entries twice.

### HomeDashboardView

- `ContentView` shows it once there is a profile and passes that in. Until launch has made one, Home says "Your settings are loading.", as Settings does. Don't stand in a made-up profile: it would show a target nobody set.
- The Sync section is one row, "Apple Health", with a phase icon and short value (`SyncPhaseIcon`, `SyncStatusFormatter.homeValue`). It opens `SyncDetailsView` (status, last synced, error text, Health entries today, active calories, Sync Now / Allow Health Access, iCloud state). `ContentView.syncNow()` is the Sync Now action.
- The daily target is the headline. Order: Today, Water (only with `tracksWater`), Week, Consistency, Targets, Sync. The Sync section is hidden where HealthKit isn't available.
- Water (`WaterCard.swift`), after the quick log row and its Undo row: total / target, a `.pasaWater` progress bar, "N left today" or "Target reached", and + 250, + 500, Other (US: + 8, + 16), stacked at accessibility sizes. "Other" opens `WaterAmountSheet` (1–3,000 mL, no future times). A "Logged 250 mL" `LoggedEntryRow` with Undo appears under it, with the same lifetime as the food one.
- A quick log row sits right under the Today card (`QuickLogRow.swift`, always shown): `RecentFoodChips` with a filled "Log a Meal" chip first (opens the Add Entry sheet), then the recent foods. Tapping a recent logs it at the current time (`FoodSuggestion.payload(consumedAt:saveToCatalog:)`, the profile's `autoSaveToCatalog`) and a `LoggedEntryRow` with Undo appears under it until the next log, Undo, leaving Home or the entry disappearing. Recents are a snapshot refreshed on appear, when the app becomes active and when entries change while it's empty. There is no floating button, toolbar + or button in the Today card.
- After a skipped setup the Today card shows "2,000 is a placeholder until you set your own." above "Personalize Target", and BMR/TDEE read "Not set".
  - **Today** card: totals, progress, "N left today" or "N over today", then the steam tally bowl, then "2 of 3 days on target this week" (forest; secondary gray when the count is 0, "First day of the week" on Sunday, "No full days logged yet" with no finished logged day) and "Not logged: Tuesday".
  - **Week** section: a "This week" total row with "N left · Dec 20 – Dec 26". It stays quiet unless the week is `.headingOver` ("Heading over weekly target" + "About 1,880 a day fits the rest of the week.", or "About 1,200 fits today." on Saturday) or `.above` ("Above weekly target" + "1,300 over this week."), both terracotta.
  - **Consistency** section: "On target this week" (hidden with no finished logged day), Current streak, Logged this week.
- Applies burn-adjusted bonus when enabled, per day: each finished day is judged against its own bonus.
- At accessibility Dynamic Type sizes the Week totals row stacks and `SteamTallyWeekView` (now inside the Today card) switches geometry: a wide, shallow bowl (0.90 of the card width) with the day letters in a row under the rim, capped at `accessibility3`. Default sizes are unchanged. `SteamTallyWeekView.Geometry(size:isAccessibilitySize:)` holds the layout math and is unit tested.
- Judgments come from `WeekConsistencyCalculator.summarize(...)`.
- The bowl's today stroke moves when the total changes: `TodayStrokeAnimation.plan(...)` picks none, grow (0.5 s ease-out after a 0.15 s delay) or, with Reduce Motion, a 0.2 s cross-fade. Home remembers the last drawn total (`displayedTodayTotal`) and only updates it while on screen, so a meal logged from Log grows the stroke when Home next appears. `SteamTallyWeekView` is `Animatable` on `todayTotal`; its color is chosen per frame, so the stroke turns terracotta as it crosses the dashed line. Totals use `.contentTransition(.numericText)`. The bowl's VoiceOver value uses the real totals.

### KitchenView

- Dishes by name, each with a plus that opens `DishPortionSheet`; the rest of the row opens `DishDetailView`. Then a Your Foods row (`Settings/YourFoodsSettingsView.swift`), hidden until there's a profile. It owns the `HealthFoodImportModel` and its own `SettingsSaveController`.
- `DishDetailView` runs its own queries by dish ID and closes when the dish is deleted, here or through iCloud.
- `DishPortionSheet` (½, 1, 1½, 2, Other, and a time) holds a `DishPortionSnapshot`, not the dish. Log and Add Entry open it too when a dish is picked; Edit Entry doesn't offer dishes.
- `DishEditorSheet` takes a `DishEditorTarget` (the dish's ID and its `DishDraft`), never the dish, and writes to the store only on Save. A dish that can't be read has no target. A half-typed ingredient blocks Save. A dish can't be an ingredient. `DishAddButtonFollower` decides when the form scrolls to keep Add above the keyboard.
- Dish saves and deletes call `save()` at once and are undone if it fails (`DishDraft.save(to:in:)`, `ModelContext.deleteAndSave(_:)`).

### LogEntriesView

- The list starts with `LogEntryForm` (hidden in Edit mode), one line that opens. `FoodEntryDraft` (`Models/`) holds what's typed: `consumedAt` nil means "now" and is resolved at the moment of logging, `saveToCatalog` nil means the profile default. `LogEntriesView` owns the draft, `isFormOpen` (so hiding the form in Edit mode keeps the draft) and the `@FocusState`.
  - Closed: the name field with a magnifying-glass All Foods button, then a row of recent chips ("Pandesal 240 +") that log at the current time with one tap. Recents are a snapshot (`FoodSuggestionService.recents`) refreshed on appear, when the app becomes active, and when entries change while it's empty, so chips don't move under the finger.
  - Open (name focused or draft not blank): up to 3 suggestions, Amount | Calories, error, "Save to Your Foods" for a new name, then a time control ("Now" or a compact date picker) and a capsule Add. The form closes when focus leaves a blank draft with no custom time.
  - After a log from here one row offers Undo (`onUndoLog`). It stays until the next log, Undo, leaving the tab, or the entry disappearing. VoiceOver gets "Logged …" / "Removed …".
  - All Foods (`AllFoodsSheet.swift`, shared with the Add sheet) fills the draft on dismiss; "Add as New Food" focuses Amount.
  - `LogEntriesView` takes `dailyLimit: Double?` (from `ContentView`, nil without a profile). While the form is open and the calories are valid, its footer (`EntryFormFooter`, shared with the Add Entry sheet) says "640 left today after this" (secondary) or "160 over today after this" (`pasaAbove`) above the missing-fields message, via `CalorieSummaryCalculator.remainingAfterMeal` using the draft's time (or now). It is hidden for another day's time.
  - The floating Previous History button is hidden while a field is focused and in Edit mode.
- The recent chips and the "Logged … / Undo" row are `RecentFoodChips` and `LoggedEntryRow` from `QuickLogRow.swift`, shared with Home.
- Displays Today + Yesterday sections. Each header shows the day's total (same number as Home) when the day has entries.
- Entries from other apps via Apple Health show a `heart.fill` (`pasaAbove`) before the time and read "From Apple Health" to VoiceOver.
- Supports edit and delete operations. The view owns its `editMode`; while editing, the form and tab bar are hidden and Delete Selected sits in the bottom bar.
- While water is tracked, each day with water ends in one `WaterDayRow` ("Water, 4 times, 1,250 mL"), hidden in Edit mode. It opens `WaterDayView`: the day's drinks, newest first, to edit (`WaterAmountSheet(editing:)`) or delete. A day with only water shows no "Nothing logged" line, and its header has no calorie total.
- A leading swipe offers "Log Again", which copies the entry at the current time.
- When both days are empty the day sections are hidden and a `ContentUnavailableView` ("No Meals Yet", `PasaMark`) sits in a clear list row below the form; the Edit button is hidden. There is no Add Entry button since the field is right above. If only one day is empty its section shows "Nothing logged today." / "Nothing logged yesterday." and no total. `useHealthSync` (from `ContentView`) picks the description and, on iOS < 26, adds an Open in Health action.
- Provides Health app jump action for history on supported iOS versions.
- `#Preview` states cover both empty, Today empty and Yesterday empty.

### FoodEntrySheet

- Opened from Home (the "Log a Meal" chip in the quick log row); the Log tab has its own inline form instead.
- The form comes first. Inline title "Add Entry", Cancel (Done after a quick log) and Save. One headerless section: name row (`EntryNameRow`: field, Clear when any food field has text, All Foods button when the catalog isn't empty), up to 3 suggestions while the name is focused, Amount | Calories (`EntryAmountCaloriesRow`), calories error, "Save to Your Foods" for a new name, Time, then `EntryFormFooter`. Clear keeps the time. Below it, the Recent section.
- `EntryFormRows.swift` holds `EntryFormField` (name, amount, calories) and the two shared rows, used by this sheet and `LogEntryForm`. Submit goes name → amount → calories.
- Tapping a recent fills the form, clears focus and scrolls to the top of the form; its plus button logs at once and keeps the sheet open, with Undo.
- Detents `.medium` and `.large` with a selection the sheet owns. It opens at medium (large at accessibility Dynamic Type sizes), nothing is focused on open, and focusing any field switches to large. `.scrollDismissesKeyboard(.interactively)`.
- All Foods is a nested sheet with its own detents, applied on dismiss: a food fills the form; a new food sets the name, clears Amount and Calories and focuses Amount.
- Takes `todayTotal: Double` and `dailyLimit: Double?` from `ContentView` as plain lets (not state), so they stay live when a recent is logged with its plus button.
- Edit Entry (the Edit swipe in Log) is the same sheet in `Mode.edit`: the entry's values filled in, no Recent section, no dishes and no "Save to Your Foods". What only adding needs (dishes, quick log, Undo, the save default) lives in `Mode.add`, so the edit sheet has none of it. Its `todayTotal` leaves out the entry being edited, so the footer counts it once.
- `#Preview` states: with recents and catalog, editing, and with neither.

### Add and Edit Entry validation

- Both forms use `FoodEntryFormValidation` (`Models/`) for calorie limits and messages. The section footer names the empty fields that keep Save disabled.

### SettingsView (`SettingsView.swift`, `Settings/`)

The root is a short list: four links with a value each (Profile, Targets, Water, Privacy & Sync). Until launch has made the profile it says so instead of the four links.

- `ProfileSettingsView`: Body (units, sex, age, height, weight wheels, activity level; the footer shows the activity multiplier) and Metabolism (TDEE equation link, BMR, TDEE).
- `TargetsSettingsView`: Your Targets (daily and weekly fields, "Done" while one is focused), Goal, Recommendations, Active Calories. Field text is clamped by `TargetInput` (800–6,000 and 5,600–42,000). Typing stores a number once it reaches the minimum (`TargetInput.typed`), limited to the maximum; one below the minimum is raised to it when the field loses focus or the page closes. The Water page's own number works the same way (`WaterTargetCalculator.typedCustomTarget`). Field widths scale with Dynamic Type.
- `WaterSettingsView`: Track water; then, only when on, today's total, How It Adds Up (hidden with an own number), Adjust For (Heat where you are, climate, sweat, Active days, which needs Health sync) and Use my own number, with the estimate disclaimer and source link.
- `WaterReminderSection` (between Adjust For and Use my own number): Remind me when I'm behind, From, Until, At most. Turning it on asks for notification permission and stays off if refused. It shares `NotificationPermissionNotice` with Privacy & Sync.
- `PrivacySyncSettingsView`: iCloud (the switch, with a reason under it when iCloud is full or couldn't be opened), Apple Health (the Health toggle with its reason or Allow Health Access row right under it), Reminders (permission-aware message, then a switch and time per meal while reminders are on), Setup (Run Setup Again).
- `YourFoodsSettingsView` (opened from Kitchen): Saving (auto-save toggle), Apple Health import (reason rows from `ImportBlockReason`), the saved foods, which open `FoodEditorSheet` on a tap, with swipe to delete and Edit. A food that isn't in iCloud says "On this device", and its editor has Save in iCloud, off by default. The import sheet is presented from this page.
- `SettingsSaveController` (`@Observable`, owned by the root and passed to each destination with `.environment`; pushed pages don't inherit environment set inside the list) owns the debounced save, the immediate save (also on `onDisappear`) and the "Couldn't Save Settings" alert state. Every page attaches `.onChange` save hooks for its own fields and its own alert.
- `HealthFoodImportModel` (`@Observable`, owned by `KitchenView`) holds the scan state, the 10-minute cache and the status message, so the cache survives leaving Your Foods.
- `SettingsSummary` builds the root values ("30 · 175 cm · 75 kg", "2,300 a day", "Off" or "2,900 mL a day", "Health on").
- Says why a Health action is unavailable directly under its control.

## Persistence and Startup

### App entry (`PasaApp.swift`)

- Builds the SwiftData container from `SimplyTrackSchemaV11.models` with two stores in the app's own Application Support (`Services/StoreLayout.swift`): `default.store`, never opened with iCloud, and `synced.store`, which is a plain local file unless iCloud sync is on. Turning iCloud on or off opens the same two files.
- Every `ModelConfiguration` gives its full URL. The default resolves into the App Group now that the app has one, and would open an empty store in place of the user's history. Backup and recovery assume this location too.
- SwiftData makes every table in both files but reads and writes each model only in its own. A test reads `synced.store` to check it has no meal, drink or profile rows.
- **The split.** Earlier builds kept everything in `default.store`. At launch, if it still holds foods or dishes, it is backed up (`pre-split`), they are copied to `synced.store`, checked on disk, and only then removed. Earlier builds didn't mark imported foods, so one of Your Foods goes there only if a meal logged in Pasa has its name and no meal from another app does. The rest become `OnDeviceFood`s. An interrupted split runs again and matches by ID. If it fails, `default.store` is opened whole, on this device only, and the next launch tries again; iCloud can't be turned on until it succeeds. The check and the backup open the file with SQLite directly and wait up to 2 seconds for a lock (`lockWaitMilliseconds`), because iOS 27 can still hold one while it closes the previous container.
- Supports iCloud-backed mode (`useCloudKitPersistence`) with local fallback.
- Handles persistence failure recovery:
  - ensures app support directory
  - creates backup snapshots
  - removes stale SQLite sidecars, only of a store that doesn't open by itself
  - retries local container creation
- `AppPersistence` owns the container and `PersistenceStatus`, both passed through the environment. `enableCloudSync()` reopens the same store with iCloud while the app runs and bumps `generation`, which remounts the views. It never runs the recovery above, which must not touch sidecar files while a container is open.
- Opening the store never contacts iCloud, so a full iCloud account shows up later, as a failed upload. `AppPersistence` listens for those events, and `PersistenceStatus.recordUpload(error:)` keeps `error` set until an upload succeeds. `CloudStorageQuota.isExceeded(_:)` finds the reason in nested errors. If iOS leaves it out, nothing is reported. While iCloud sync is on, `ContentView` passes `error` to Settings as `iCloudError`: a "!" badge on the Settings tab, "iCloud full" with a mark on the Privacy & Sync row, and the reason under the iCloud switch. Nothing covers or moves the app.

## Schema and Migration

Current active schema:

- `SimplyTrackSchemaV11` (`Schema.Version(11, 0, 0)`): V10's models with a new `UserProfile` that adds `hasEnteredBody`, over two stores (`localModels`, `syncedModels`).
- `SimplyTrackSchemaV10` (`OnDeviceFood`, `SyncedSettings`), `SimplyTrackSchemaV9` (`Dish`) and `SimplyTrackSchemaV8` (meals, Your Foods and water) hold models V11 still uses. V8's `UserProfile` is only there for opening earlier stores.

CloudKit schema:

- `docs/cloudkit-schema.ckdb` is the whole CloudKit schema and matches Development. V10 uses `CD_Dish`, `CD_FoodCatalogItem` and `CD_SyncedSettings`.
- `CD_FoodEntry`, `CD_WaterEntry` and `CD_UserProfile` are from before V10. They were deployed to Production on December 28, 2026 and can't be removed, so they stay in the file, but **nothing may write to them**. Builds before 2027.2 with iCloud sync on still do.
- Production still needs `CD_SyncedSettings` before 2027.2 ships (CloudKit Console › CloudKit Database, with **Development** selected next to the container › Deploy Schema Changes at the bottom of the sidebar; it isn't shown for Production).
- A model change needs its fields added there and imported to Development (`cktool import-schema`), then deployed. Running a debug build isn't enough: it only creates fields that had a value, and it never made `CD_leanBodyMassKg`. String and Data attributes also need a `CD_<name>_ckAsset` field.
- Production fields and record types can't be deleted.
- `simply_track_minimal.entitlements` is the file both configurations sign with. Its `aps-environment` lets CloudKit push changes from other devices; distribution signing switches it to production. Reminders are local notifications and don't need it.

Historical versions retained for migration:

- `SimplyTrackSchemaV1` through `SimplyTrackSchemaV7`

Migration helpers:

- `SimplyTrackMigrationPlan.swift` contains compatibility aliases.
- `SimplyTrackSchemaV7.swift` contains V6 deduplication helper logic used by tests and migration-oriented checks.

## Test Coverage Snapshot

Tests live in `simply-trackTests/`. `simply_trackTests.swift` covers:

- V6 duplicate-resolution heuristics for entries, catalog items, and profiles.
- Week-range boundary semantics.
- Daily/weekly aggregation behavior and remaining weekly calories.
- TDEE equation calculations and weight-loss floor behavior.

Other files:

- `FoodSuggestionServiceTests.swift`: recents ranking, inline matching, All Foods filtering.
- `FoodEntryDraftTests.swift`: blank check, fill keeps the chosen time, payload time/trim/validity/save default, `isNewFood`.
- `QuickLogUndoTests.swift`: quick-log session, delete by ID, Health write ordering.
- `FoodEntryFormValidationTests.swift`: Save messages, calorie limits, import block reasons.
- `SyncStatusTests.swift`: phase precedence, persisted last sync/error, Home and Sync details text.
- `SteamTallyGeometryTests.swift`: default vs accessibility bowl geometry, stroke spacing and containment, stroke height.
- `DailyLimitTests.swift`: `burnMultiplier`, `dailyLimit` with and without active calories, `remainingAfterMeal` (left, over, other day, no limit, zero limit, no calories).
- `WeekConsistencyTests.swift`: the worked examples (Sunday, normal midweek, forgotten day, heavy start, Saturday party, burn bonus, weekly target ≠ 7 × daily), band and boundary cases, zero/negative target guards, and the bowl's VoiceOver text ("Tuesday not logged").
- `SettingsSummaryTests.swift`: root values (including an iCloud problem), target clamping, which numbers count while typing, debounced and immediate saves.
- `TodayStrokeAnimationTests.swift`: none / grow / cross-fade planning.
- `ReminderManagerTests.swift`: scheduling without prompting, turning off, per-meal times, and the saved schedule.
- `WaterReminderTests.swift`: schedule defaults and clamping, planner (pace, slack, hour pause, future days, amount cap, DST), manager (meal requests untouched, removal, prompting, overlap) and the notification actions.
- `HealthSourceTests.swift`: sample-to-payload source mapping, unnamed samples staying out of recents and the import, merge keeping `manual`, launch repair, import candidate filtering.
- `DishTests.swift`: calories, portions, stored and unreadable ingredients, wording, suggestions with dishes, and an on-disk V8 store opening as V9.
- `DishDraftTests.swift`: editor validation, half-typed ingredients, round trip and saving, a dish deleted while it's edited, and when the form scrolls to the Add button.
- `DishPortionTests.swift`: the portion sheet's choices, reasons and time, and dishes left out of the Health import.
- `WaterTests.swift`: turnover and target (paper and plan examples, heat, sweat, activity, cap, own number), volume text and conversion, daily total boundaries, and an on-disk V7 store opening as V11.
- `WaterWeatherTests.swift`: with fake location and weather, the day cache, once a day, retry delay, denied, no prompt on refresh, what is stored; weather against preset, clamping, cold days, the widget base target and reminders.
- `WaterWidgetTests.swift`: inbox round trip, two appends and a corrupt file; snapshot round trip; intent logging off and on; no group container; `displayTotal` with a just-imported log and across midnight; import (same ID and time, twice adds nothing, failed save keeps the files, water off); publish only on change; the store staying out of the App Group.
- `OnboardingGateTests.swift`: who sees setup, including every kind of earlier use.
- `ProfileStoreTests.swift`: scoring, redundant-only deletion, a finished profile arriving beside a default one, and body details that match the defaults.
- `OnboardingFoundationTests.swift`: unit conversion, first-use day, catalog seeding and duplicates, restore timeout, units text.
- `WaterHealthTests.swift`: sample mapping, merge, what needs pushing, deleted water not returning, switches, access and when it's asked for.
- `OnboardingFlowTests.swift`: estimate and own number, what finish, skip, rerun, Cancel and a restore write, that a failed save finishes nothing and can be tried again, and that someone who matches the default body counts as having answered.
- `YourFoodsTests.swift`: imported and re-logged Health foods staying on the device, editing with and without Save in iCloud, deleting.
- `CloudStorageQuotaTests.swift`: which upload errors mean a full iCloud account, and the reason coming and going with them.
- `StoreLayoutTests.swift`: on-disk V8, V9 and iCloud-mode stores splitting and V10 stores opening with nothing lost, an interrupted and a failed split, a store that is locked for a moment, iCloud on and off, and what each file holds.
- `SettingsSyncTests.swift`: two devices, each with its own store: joining, merging, placeholders, clearing a value, sync turned off for a while.
- `HealthChangesTests.swift`: which deletions are followed, the first look, erased Health data, anchors, remembered deletions, body values.

<<<<<<< HEAD
Most recent run in this workspace context: 352 passed, 0 failed on the iOS 18.6 and 26.5 simulators.
=======
Most recent run in this workspace context: 350 passed, 0 failed on the iOS 18.6 and 27.2 simulators.

## Builds and TestFlight

`.github/workflows/ci.yml` stands in for Xcode Cloud when its minutes run out. It is a copy of Chalk's.

- It is off unless the repository variable `USE_GITHUB_ACTIONS` is `true` (`gh variable set USE_GITHUB_ACTIONS --body false` goes back to Xcode Cloud). "Run workflow" on the Actions page works either way.
- While on, pull requests are tested, and every push to `main` that changes more than Markdown is tested and then sent to TestFlight.
- The App Store Connect key is in the `testflight` environment (`ASC_KEY_P8`, `ASC_KEY_ID`, `ASC_ISSUER_ID`), which only `main` can use.
- Build numbers are the highest one on App Store Connect plus the run, such as `90.12.1`. That is above Xcode Cloud's 90 and below its 91, so switching back and forth keeps them in order (`.github/scripts/latest_build.rb`).
- The archive is unsigned, because signing on a runner makes a new development certificate each time. The next step adds entitlements so the export keeps HealthKit and iCloud. An app extension needs its entitlements at `<Name>/<Name>.entitlements`.
- `DEVELOPER_DIR` and the simulator in the test step must both exist on GitHub's `xcode-27` image.
>>>>>>> fix/setup-and-icloud-status

## Operational Notes

- Main-actor classes: give every (non-`@Model`) class a `nonisolated deinit {}`. The project defaults to `MainActor`, and the Swift runtime in iOS 18.6 and 26.2 can crash ("pointer being freed was not allocated") when one main-actor object is released inside another's isolated deinit.
- Keep all week-based calculations aligned to `CalorieSummaryCalculator.weekRange(...)`.
- Keep burn-adjusted max logic symmetric between daily and weekly UI.
- Avoid duplicating nutrition math in views; prefer model/service methods.
- If schema model fields change, update tests and docs in the same PR.

---

Last updated: December 28, 2026
Active schema version: 11.0.0

## Recent Behavior Note (Oct 2026)

- Home keeps the `Sync` section visible at all times; it shows the Apple Health phase and links to Sync details.
- When Health sync is enabled, app launch/resume performs an initial passive active-calorie pull so burn-adjusted values stay current without forcing a new authorization prompt.
