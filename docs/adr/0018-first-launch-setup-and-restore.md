# ADR-0018: First-launch setup and restore

**Status:** Accepted
**Date:** 2026-12-28

## Context

Setup must appear on a new install and never for someone who already uses Pasa. A restore from iCloud brings targets, foods and dishes, but not body details or meals (ADR-0002).

## Decision

**Who sees it**
- It is decided once at launch, before any view can write to the store or UserDefaults.
- Any trace of earlier use skips setup, including any key an earlier build wrote. Every earlier build seeded foods and created a profile on first launch, so either one counts.
- A setup that was cut short comes back. It can only have started on an install with no data, and by then it may have written keys or pulled meals that look like earlier use.
- A store that can't be read skips setup, so setup is never shown over data that might be there.
- `ContentView` isn't mounted during setup, so none of its launch work runs.

**The answers**
- Nothing is written until the flow ends. Estimates come from an unsaved profile, so the math stays in the model.
- Targets are written only if the number on screen changed, so running setup again resets nothing, not even an unrounded recommendation. With a target already set, setup can continue without body answers.
- If a profile already holds someone's data, which shouldn't happen, it is kept and the answers go into one beside it.
- Run Setup Again and Personalize Target offer no restore, and Cancel writes nothing. Run Setup Again only records the iCloud choice, as the Settings toggle does.
- When setup turns on iCloud, that happens after the save, so the new profile is in the store that sync opens.
- After a skip, Home calls the target a placeholder and shows nothing personal until it changes.
- In a first run each permission has its own Not Now, so the last step has no Skip.

**Restoring**
- Pasa looks for the zone SwiftData's CloudKit sync uses. No account, no data, an error and no answer in time all count as no. CloudKit calls don't always stop when cancelled, so the timeout doesn't wait for them.
- The waiting screen creates nothing. Suggested foods aren't seeded during that launch, because the user's own may still be arriving.
- After a restore only About You and Optional are left. There is nothing to skip: Continue works without answers, and the targets are already back.
- Going on before anything arrives leaves a placeholder target, which gives way to the real one when it comes.
- Until body details are entered on this device, Home shows no estimates made from the default ones.

## Consequences

- A new UserDefaults key written before setup is decided would hide setup from new users.

## Applies to

- `simply-track/ContentView.swift`
- `simply-track/HomeDashboardView.swift`
- `simply-track/Onboarding/AboutYouStepView.swift`
- `simply-track/Onboarding/OnboardingFlowView.swift`
- `simply-track/Onboarding/PermissionsStepView.swift`
- `simply-track/Onboarding/RestoreWaitingView.swift`
- `simply-track/RootView.swift`
- `simply-track/Services/ICloudRestoreDetector.swift`
- `simply-track/Services/OnboardingCompletion.swift`
- `simply-track/Services/OnboardingFlowModel.swift`
- `simply-track/Services/OnboardingGate.swift`
- `simply-track/simply_trackApp.swift`
- `simply-trackTests/OnboardingFlowTests.swift`
- `simply-trackTests/OnboardingGateTests.swift`
