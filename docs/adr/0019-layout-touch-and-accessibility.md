# ADR-0019: Layout, touch and accessibility

**Status:** Accepted
**Date:** 2026-12-28

## Context

Pasa uses system lists and forms. These are the places where the default didn't work, and what is done instead.

## Decision

**Taps**
- Two buttons in one list row each get `.borderless` or `.plain`. Otherwise a tap anywhere triggers both.
- A row that is tappable across its width has a rectangular `contentShape`. Without it the gap in the middle is dead.
- Undo is 44 pt high but reaches into the row's own padding (`QuickLogLayout.rowOverlap`), so the row keeps its normal height.
- Deleting a dish by swipe isn't marked destructive, because that role removes the row before the user has answered.

**Text sizes**
- At accessibility sizes, labels with a value and a stepper stack, and a reminder's time goes under its name.
- The dish editor keeps its Add button above the keyboard by scrolling when the visible area changes, not after a delay. It stops as soon as someone drags the form, and suggestions that appear while typing don't scroll it, because the field being typed in would move away. `DishAddButtonFollower` holds these rules.
- The dish editor doesn't scroll to its Add button at accessibility sizes. The rows don't fit together, and the field being typed in would scroll away.
- Quantity and Add share a row, so both stay above the keyboard.
- The restore screen scrolls only when the largest text doesn't fit, and stays centered otherwise.

**VoiceOver and contrast**
- A label, its value and its stepper are read as one stepper.
- Labels on accent fills use `pasaProminentLabel()`. The system's white is only 2.2:1 on the light forest of dark mode. It goes on the label, not the button, and a disabled button keeps the system's dimmed label.

**Lists and Edit mode**
- `LogEntriesView` owns its edit mode, because the environment's value above it doesn't change when its Edit button is tapped. The mode is turned off when the last entry goes, since the button goes with it.
- In Edit mode the tab bar is hidden, as it would cover Delete Selected, and so are the form and the water row, because Edit mode is for meals.
- `LogEntryForm` returns list sections and `DishIngredientAddRows` returns rows, so they belong directly inside a `List` and a `Section`.

**Choices**
- Sex is a menu instead of a picker, so nothing is selected until the user picks. Goals are radio rows, so each reads as something to tap.
- A measurement wheel shows a value as soon as it opens, so opening it also sets that value and the row says the same.

## Consequences

- These are workarounds for system behavior. Check them again when the deployment target moves.

## Applies to

- `simply-track/DesignSystem/BodyMeasurementRows.swift`
- `simply-track/DesignSystem/PasaProminentLabel.swift`
- `simply-track/DishEditorSheet.swift`
- `simply-track/DishIngredientForm.swift`
- `simply-track/FoodEntrySheet.swift`
- `simply-track/KitchenView.swift`
- `simply-track/LogEntriesView.swift`
- `simply-track/LogEntryForm.swift`
- `simply-track/Onboarding/RestoreWaitingView.swift`
- `simply-track/Onboarding/TargetStepView.swift`
- `simply-track/QuickLogRow.swift`
- `simply-track/Settings/PrivacySyncSettingsView.swift`
- `simply-track/Settings/YourFoodsSettingsView.swift`
- `simply-track/WaterCard.swift`
