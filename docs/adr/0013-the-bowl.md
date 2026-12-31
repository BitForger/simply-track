# ADR-0013: The bowl, its motion and the mark

**Status:** Accepted
**Date:** 2026-12-28

## Context

`SteamTallyWeekView` draws the week as steam strokes over a bowl. `PasaMark` draws the app icon in code.

## Decision

**What the bowl shows**
- The dashed line is today's limit, the number on the Today card, and every stroke is scaled to it.
- A stroke is forest within its own day's limit and terracotta over it.
- A finished day without entries is a dot, like a day that hasn't come yet. Days before Pasa was in use draw nothing.
- The rim is drawn last, so strokes rise from behind it. Dots sit a point higher, so most of a dot shows above the rim.

**Sizes**
- By default the bowl is narrow and holds the day letters. At accessibility sizes it is wide and shallow, which spreads the strokes far enough for large letters, and those move to a row under the rim.
- The bowl's width is capped, so that a wide card can't push the rim above the 132 pt canvas.
- The letter row stops growing at `accessibility3`, where a "W" is already as wide as the gap between days. VoiceOver reads full day names from the bowl.

**Motion**
- `todayTotal` is the animatable value. The canvas redraws every frame from it, so the stroke grows and turns terracotta as it crosses the line. The total in `dailyTotals` is only used for VoiceOver.
- Home remembers the last total it drew and updates it only while on screen, so a meal logged in another tab grows the stroke when Home next appears.
- The animation is stored in state and read by `.animation(_:value:)`. That also works during the tab's first appearance.
- With Reduce Motion the view gets a new ID instead, so the stroke cross-fades to its new height.

**The mark**
- `PasaMark` uses the numbers of the icon that ships, `AppIcon.icon`, including its layer offsets, in its 1024 × 1024 box. The older SVGs in `IconAssets/TallyBowl` place the strokes and the bowl differently. Don't take numbers from them.

## Consequences

- A change to the shipped icon needs the same change in `PasaMark`.

## Applies to

- `simply-track/DesignSystem/PasaMark.swift`
- `simply-track/DesignSystem/SteamTallyWeekView.swift`
- `simply-track/HomeDashboardView.swift`
- `simply-track/Services/TodayStrokeAnimation.swift`
