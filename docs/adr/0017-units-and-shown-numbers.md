# ADR-0017: Units and shown numbers

**Status:** Accepted
**Date:** 2026-12-28

## Context

Pasa shows metric or US units. Converting back and forth changes a number a little each time.

## Decision

- Centimetres, kilograms and millilitres are always what is stored, bound and passed between types. Units only change what is shown. Water values without a unit in their name are millilitres.
- A number is compared as it is shown. "98 of 98 fl oz" never reads as short, a widget total that reads as the target isn't short, and 1.001 isn't "1 servings".
- A number the user didn't touch isn't converted back, which would nudge it in fluid ounces. The amount sheet and the water target compare the text to find out.
- The parts of the water target are differences of rounded running totals, so they still add up to the total on screen.
- Weight read from Health keeps one decimal, so it doesn't come back a pound off.
- The weight-loss deficits are the same in both units. Only the label changes, 0.5 kg or 1 lb a week.
- Typed digits are read as `Double`, because very long input would overflow an `Int`.

## Consequences

- A new measurement needs a stored unit first and a display for each system second.

## Applies to

- `PasaShared/BodyUnits.swift`
- `PasaShared/WaterVolume.swift`
- `PasaWidgets/WaterWidgetViews.swift`
- `simply-track/DesignSystem/BodyMeasurementRows.swift`
- `simply-track/Models/WeightLossPace.swift`
- `simply-track/Services/DishCalculator.swift`
- `simply-track/Services/HealthBodyReader.swift`
- `simply-track/Services/TargetInput.swift`
- `simply-track/Services/WaterTargetCalculator.swift`
- `simply-track/Settings/WaterSettingsView.swift`
- `simply-track/WaterAmountSheet.swift`
- `simply-track/WaterCard.swift`
