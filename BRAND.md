# Pasa Brand Guide

Pasa means "to pass", as in passing a dish at the table. The brand comes from the Tally Bowl app icon: a bowl with steam strokes that double as tally marks.

The app should feel simple, beautiful, personal and private. It is built on iOS defaults and only adds Pasa's palette and two custom visuals, the steam tally week and the water widget's small glass.

## Palette

Colors live in `simply-track/Assets.xcassets` as color sets with light and dark values. Use the generated `Color.pasa…` names in code and never hard-code hex values.

| Role | Asset | Light | Dark | Use |
|---|---|---|---|---|
| Forest (accent) | `AccentColor`, `PasaDaily` | `#2D6A4F` | `#6FBF95` | Tint, on-track status, daily progress, switches |
| Sea-teal | `PasaWeekly` | `#2F7566` | `#69B6A6` | Secondary actions, sync, iCloud |
| Terracotta | `PasaAbove` | `#C4462A` | `#F07254` | Above target, errors, the tally strike |
| Ochre | `PasaBelow` | `#966B1A` | `#D9A441` | Below target, notes, warnings |
| Cream | `PasaBackground` | `#F6EEE0` | — | Light list background |
| Card | `PasaCard` | `#FFFDF8` | `#2A2723` | List rows and cards |
| Charcoal | `PasaBackground` | — | `#1C1B18` | Dark list background |
| Bowl | `PasaBowl`, `PasaBowlRim`, `PasaBowlLabel` | forest bowl, cream labels | cream bowl, charcoal labels | Brand mark, steam tally week and glyph |
| On accent | `PasaOnAccent` | `#FFFFFF` | `#1C1B18` | Labels on prominent (filled forest) buttons |
| Water | `PasaWater` | `#2B6685` | `#7DB6D3` | Water only: its card, buttons, progress and Settings icon |
| Strike | `PasaStrike` | `#E85D3D` | `#E85D3D` | The brand mark's tally strike, a fill and never text |

### Icon colors and app colors

The app icon uses terracotta `#E85D3D` and ochre `#B7832A`. Those are fills, not text, so they can be bright. In the app, terracotta, ochre and sea-teal also show up as text (for example "Above weekly target"). Their light values are deepened so text meets WCAG AA (4.5:1) on cream cards. Dark-mode values already pass.

| Light value | Contrast on `#FFFDF8` |
|---|---|
| Forest `#2D6A4F` | 6.3:1 |
| Sea-teal `#2F7566` | 5.4:1 |
| Terracotta `#C4462A` | 4.9:1 |
| Ochre `#966B1A` | 4.7:1 |

### Rules

- Status colors are fixed: on track is forest, above target is terracotta, below target is ochre. A color always means the same thing on every screen.
- `PasaWater` is only for water. Passing the water target is never a warning: it reads "Target reached" in `PasaWater`, not terracotta.
- The label of every `.borderedProminent` or `.glassProminent` button takes `.pasaProminentLabel()`: white is 6.3:1 on light forest but only 2.2:1 on dark-mode forest. Don't put it on toolbar Save or Import buttons; they aren't filled, so the label would disappear.
- Don't use stock `.green`, `.orange`, `.red` or `.blue`. Use `.secondary` and `.tertiary` for supporting text.
- The app root sets `.tint(.accentColor)`, so system switches, pickers and buttons use forest instead of the system green or blue. Sheets presented from `ContentView` set it too.
- Dark mode uses warm charcoal, not pure black.

## Type

- Use the system font and default Dynamic Type styles (`.body`, `.caption`, `.headline`, and so on). Don't use fixed point sizes.
- Calorie numbers use `.fontDesign(.rounded)` to match the round-capped strokes in the icon. Use `.monospacedDigit()` where numbers line up in a column.
- Totals read as `consumed / target cal`, with the target in `.secondary`.

## Brand mark

`PasaMark` (`simply-track/DesignSystem/PasaMark.swift`) is the app icon's artwork drawn in code: three round-capped strokes with the middle one tallest, a terracotta tally strike across them, a half-circle bowl and a darker pill rim. Its numbers match the icon that ships, `simply-track/AppIcon.icon`. Forest strokes and bowl on light, cream on dark.

- Use it where Pasa introduces itself and in empty states: first-launch setup, the iCloud restore screen, the empty Log and the empty Kitchen.
- Don't redraw, recolor or rearrange it. If the icon artwork changes, change `PasaMark` with it.
- The week bowl is a data drawing, not the mark.

## Shapes and visuals

- Strokes are solid with round caps. No gradients, blur or drop shadows.
- Besides the brand mark there are two custom visuals: the steam tally week (`SteamTallyWeekView`) and, in the water widgets only, a smaller one, the glass (`WaterGlass`): a flat tumbler with a pill rim in `PasaWater`, filled from the bottom as the day's water adds up, with the empty part at 15%.
- In the steam tally week, each day is a steam stroke over the bowl: forest when within that day's limit (the daily target plus that day's burn bonus) and terracotta when over. A finished day with nothing logged is a small gray dot, like a day that hasn't happened. Days before Pasa was first used show nothing. The dashed line marks today's limit. The bowl sits in the Today card, under today's number.
- Motion is small and calm: today's stroke grows over half a second when a meal is logged, and cross-fades instead when Reduce Motion is on. Saving plays the system success haptic.
- At accessibility text sizes the bowl gets wider and shallower and the day letters move to a row under it, so nothing overlaps. The bowl stays 132 pt tall.
- Everything else is a system `List` or `Form` with `.pasaListBackground()` and `.pasaRowBackground()`, system controls and Liquid Glass.

## Icons

- Use SF Symbols in `Label`s, tinted with a palette color that matches the row's meaning: Health is terracotta, iCloud and sync are sea-teal, reminders and estimates are ochre, food is forest.
- The shipped app icon is `simply-track/AppIcon.icon`. The SVGs in `IconAssets/TallyBowl` are earlier sources with different stroke and bowl positions (see `IconAssets/README.md`).

## Voice

- Plain and calm. Say what happened and what to do next.
- Don't shame, and don't celebrate too much. "Above weekly target", not "You went over!"
- Daily first. Being under the weekly total is never a warning, so there is no "below" status. The week speaks up only when it's heading over or above its target, in terracotta with a concrete number ("About 1,880 a day fits the rest of the week.").
- A count of zero ("0 of 3 days on target") reads in secondary gray, since forest means on track.
- Use title case for navigation titles, section headers and buttons ("Run Setup Again"), following Apple's guidelines. Use sentence case for toggle labels, captions and messages ("Enable Health sync").
