# ADR-0012: Daily limits and how the week is judged

**Status:** Accepted
**Date:** 2026-12-28

## Context

Pasa is about consistency from day to day. The daily target is the headline, and the week is there to support it. Warnings that come too early, or for eating too little by Tuesday, push people away.

## Decision

- Weeks start on Sunday. Arrays with a value per day have seven, Sunday first, and day indexes count from Sunday = 0.
- A day's limit is the daily target plus that day's own share of active calories. Each day is judged against its own bonus. Without Health data the bonuses are empty.
- Today is not judged until it's over. A finished day is on target up to and including its limit.
- There is no "below" state. Being under the weekly total in the middle of the week is never a warning, and the Week section stays quiet unless the week is heading over or already above.
- The projection assumes that today ends at least at its limit and that later days follow the plan. The plan is the daily target, or a seventh of the weekly target when that is tighter, so following your own targets never raises a warning by itself. The weekly target isn't forced to be seven times the daily one.
- The projection may exceed the target by 5% before the week counts as heading over.
- "Fits per day" covers today and the rest of the week, against the week's bonus-adjusted target.
- Days that haven't happened, and days without entries, count as 0 in the totals.
- With a target of zero or less there is nothing to judge against, so nothing is judged.
- Days before Pasa was first used on this device aren't counted as missed. Only first-launch setup records that day, so people who used Pasa before it have none.
- A count of zero days on target is gray, because forest means on track.
- "Left today after this" exists only for a meal on today's date with calories and a limit. A negative number means over.
- Katch-McArdle needs a lean body mass. Until there is one, Mifflin-St Jeor is used.

## Consequences

- All of this lives in `WeekConsistencyCalculator` and `CalorieSummaryCalculator`. Views don't do nutrition math.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/HomeDashboardView.swift`
- `simply-track/Models/Schemas/SimplyTrackSchemaV4.swift`
- `simply-track/Services/CalorieSummaryCalculator.swift`
- `simply-track/Services/FirstUseDay.swift`
- `simply-track/Services/WeekConsistencyCalculator.swift`
