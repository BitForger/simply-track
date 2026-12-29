# ADR-0016: The water widget and its inbox

**Status:** Accepted
**Date:** 2026-12-28

## Context

The widget, the Control Center control and Shortcuts can log water while the app isn't running, or while it is. Two processes writing one SwiftData store is a risk Pasa doesn't take.

## Decision

- The app and the widgets share files in the App Group. The SwiftData store is not among them.
- Each drink logged outside the app is its own file in an inbox, so two processes never overwrite one another. Nothing is written unless the app has said that water is on.
- The app imports a log under its own ID. The file is removed only after the entry is saved and the snapshot counts it, so an interrupted import loses nothing and adds nothing twice.
- The snapshot lists the entries it already counts (`importedIDs`), so a log still in the inbox isn't counted twice. The widget reads the inbox before the snapshot, so it can't miss one that is being imported.
- The snapshot belongs to one day. It also holds a target without that day's activity and weather, for the days after.
- The snapshot is built from the store, not from a view's query, which can lag behind an import. The IDs are sorted, so an unchanged snapshot compares equal and the widgets aren't reloaded.
- Logging posts a notification in whichever process runs the intent, so a running app imports at once.
- Without the App Group everything here does nothing.

**Appearance**
- Where widgets are tinted or vibrant the glass uses the system's foreground, and buttons aren't solid, because a solid capsule would swallow its label once both are tinted.
- Text stops growing at `xLarge`, because widgets can't scroll.
- The widget gallery shows a filled glass, not a message.

## Consequences

- A widget log reaches Health and other devices only when Pasa next opens.

## Applies to

- `PasaShared/LogWaterIntent.swift`
- `PasaShared/WaterInbox.swift`
- `PasaShared/WaterWidgetSnapshot.swift`
- `PasaShared/WaterWidgetStore.swift`
- `PasaWidgets/WaterTimeline.swift`
- `PasaWidgets/WaterWidgetViews.swift`
- `simply-track/Services/WaterWidgetSync.swift`
