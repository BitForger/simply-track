# Architecture decision records

Why Pasa is built the way it is. Code here has no comments ([ADR-0001](0001-no-comments-in-code.md)), so the reasons are in this folder.

Before changing a file, look for its name:

```sh
grep -l HealthKitService.swift docs/adr/*.md
```

When a decision changes, edit its record in the same pull request. When one is replaced as a whole, keep the old record, set its status to "Superseded by ADR-NNNN" and write a new one. To add a record, take the next number, use the sections of an existing one (Context, Decision, Consequences, Applies to) and add it below.

| | Record |
| --- | --- |
| 0001 | [No comments in code](0001-no-comments-in-code.md) |
| 0002 | [Health data stays on the device](0002-health-data-stays-on-the-device.md) |
| 0003 | [Two stores, the split and startup recovery](0003-two-stores-and-startup-recovery.md) |
| 0004 | [Settings sync by three-way merge](0004-settings-sync.md) |
| 0005 | [Choosing one profile](0005-choosing-a-profile.md) |
| 0006 | [Apple Health sync rules](0006-apple-health-sync-rules.md) |
| 0007 | [Permission prompts only follow a tap](0007-permission-prompts-follow-a-tap.md) |
| 0008 | [When changes are saved](0008-when-changes-are-saved.md) |
| 0009 | [Views hold values, not live models](0009-views-hold-values.md) |
| 0010 | [Dishes](0010-dishes.md) |
| 0011 | [Logging meals](0011-logging-meals.md) |
| 0012 | [Daily limits and how the week is judged](0012-limits-and-week-judgments.md) |
| 0013 | [The bowl, its motion and the mark](0013-the-bowl.md) |
| 0014 | [The water target and the weather](0014-water-target-and-weather.md) |
| 0015 | [Reminders](0015-reminders.md) |
| 0016 | [The water widget and its inbox](0016-water-widget.md) |
| 0017 | [Units and shown numbers](0017-units-and-shown-numbers.md) |
| 0018 | [First-launch setup and restore](0018-first-launch-setup-and-restore.md) |
| 0019 | [Layout, touch and accessibility](0019-layout-touch-and-accessibility.md) |
| 0020 | [Main-actor classes have a nonisolated deinit](0020-nonisolated-deinit.md) |
