# ADR-0005: Choosing one profile

**Status:** Accepted
**Date:** 2026-12-28

## Context

Builds before 2027.0 could create dozens of profiles on first launch. Those are still in people's stores. Profiles no longer sync (ADR-0002), so new duplicates from another device aren't expected.

## Decision

- `ProfileStore` is the only place a profile is chosen, created or removed.
- Entered data outranks a finished setup, which outranks settings someone switched. Targets aren't added into the score, as the V6 clean-up did, because that ranked an untouched 2,336 default above a person's own 1,400.
- `useHealthSync` doesn't count. Older builds turned it on by default and this one turns it off, so it says nothing about which profile was used.
- On a tie the first one wins, which is the one earlier builds showed. Finished profiles that tie go by lowest ID.
- A duplicate is deleted only when nothing can be lost: it holds nothing a person entered, it has no setting switched that the winner lacks, and the winner has the same water choices. When in doubt, both stay.
- A new profile starts with Health sync off, unless this device already had Health access.

## Consequences

- There is no profile until the launch task has run, so views have to handle none.
- A new profile field has to be considered in `isRedundant`, or a duplicate that holds it could be deleted.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/Services/ProfileStore.swift`
- `simply-trackTests/ProfileStoreTests.swift`
