# Pasa Roadmap

Pasa means "to pass", as in passing a dish at the table. It's a calorie tracker for people who find traditional counters overwhelming, without being dumbed down.

## Goals

Every feature should support at least one of these and work against none of them.

- **Simple.** Clear daily and weekly progress. No clutter, no upsells.
- **Beautiful.** Built on iOS defaults (system lists, Dynamic Type, Liquid Glass) with Pasa's own palette.
- **Personal.** Your targets, your foods, your dishes, and the regional foods you actually eat.
- **Private.** Data stays on device. Apple Health and iCloud are optional, and iCloud never gets meals, water or body details. No Pasa accounts or servers.

## Releases

### 2027.0: Visual refresh (done)

- Palette taken from the app icon: forest, sea-teal, terracotta, ochre, cream and charcoal, in light and dark.
- The existing Home, Log and Settings screens are kept and refined, not redesigned.
- The steam tally week bowl is added to Home's Week section.
- The version moves to 2027.0 because App Store Connect needs a number higher than 2026.2.1.

### 2027.1: Water

- Opt-in water tracking with a target, reminders, a widget and Apple Health sync.

### 2027.2: Dishes

- A dish is a named meal with ingredients and an optional recipe.
- Log a dish by the serving. Its calories come from the ingredients.
- Dishes live in a Kitchen tab, along with Your Foods.
- Meals and water sync through Apple Health, and dishes, foods, targets and settings through iCloud. Body details stay on the device.
- Needs new SwiftData schemas (V9 and V10) and splits the store in two.

### 2027.3: Pasa Dish Format

- An open, documented file format (`.pasa`) for dishes.
- Share dishes with friends and family through AirDrop, Messages or anything else that can send a file.
- The format is a standard anyone can read, write and post anywhere, not just in Pasa.

### 2027.4: Libraries

- Libraries are collections of dishes, such as a family's cooking or a region's common foods.
- Food is regional. Libraries let people share the dishes they actually eat.
- Libraries are hosted on GitHub as the source of truth, so anyone can publish one without a Pasa server.

## Business model

Pasa is free with no paid tiers. People who want to support it can leave a tip of any amount on Ko-fi.
