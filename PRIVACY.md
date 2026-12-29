# Privacy Policy

**Effective date:** December 29, 2026

Pasa ("Pasa," "we," or "the app") is a calorie-tracking app maintained by Bitforger. This Privacy Policy explains what information the app handles and how it is used.

## Information the App Handles

Depending on the features you use, Pasa may handle:

- Profile information, such as your age, biological sex, height, weight, lean body mass, activity level, nutrition goal, and weight-loss pace.
- Food and calorie entries, including food names, amounts, calorie values, dates, and times.
- Dishes you create, including their names, ingredients, servings, calories, and recipes.
- Water entries, including amounts, dates, and times, and the settings used to estimate your water target, such as climate and how much you sweat. Water tracking is off until you turn it on.
- App preferences, such as whether HealthKit synchronization, iCloud sync, reminders, or burn-adjusted calorie targets are enabled.
- Health information made available through Apple Health, including dietary energy consumed, water consumed, and active energy burned, when you grant permission. Pasa reads your date of birth, biological sex, height, and weight only if you tap "Fill In from Apple Health," and your lean body mass only if you tap "Fetch from Health."
- Your approximate location, only if you turn on "Heat where you are" for your water target and allow location access.

You choose what information to enter and which optional permissions to grant. The app does not require an account.

## How Information Is Used

The app uses this information only to provide its features, including:

- Calculating daily and weekly calorie targets, and a daily water target if you track water.
- Recording and displaying food and water entries, dishes, and progress.
- Synchronizing food and water entries with Apple Health when enabled.
- Reading active energy burned from Apple Health when enabled, so burn-adjusted calorie targets and activity-adjusted water targets can be calculated.
- Synchronizing your dishes, saved foods, targets, and settings between your own devices through iCloud when enabled.
- Filling in your age, biological sex, height, weight, and lean body mass from Apple Health when you ask it to.
- Checking the day's heat and humidity near you when "Heat where you are" is on, so your water target can account for it.
- Scheduling local reminders when you enable reminders.

The app does not use your information for advertising, profiling, or sale.

## Storage and Sharing

Pasa stores its app data locally on your device using Apple's SwiftData framework. If you add a Pasa widget, the water information it shows and the drinks you log from it are also kept on your device. Based on the current app implementation, Pasa does not operate a developer-controlled server, user account system, analytics service, or advertising SDK, and it does not send your personal or health information to Bitforger.

When you enable HealthKit features, information is exchanged with Apple Health according to the permissions you approve in Apple's HealthKit authorization prompt. The app may read dietary energy, water, and active energy, and may write dietary energy and water entries to Apple Health. If you tap "Fill In from Apple Health," it also reads your date of birth, biological sex, height, and weight to fill in your profile. If you tap "Fetch from Health" on the TDEE Equation page, it reads your lean body mass. It never writes any of these to Apple Health. If you have turned on Health in your iCloud settings, Apple syncs your Apple Health data between your devices, which is how your meals and water reach them. Apple handles HealthKit data under Apple's own terms and privacy policies.

### iCloud

iCloud sync is off unless you turn it on or choose to restore your data from iCloud. When it is on, your dishes, saved foods, calorie and water targets, and app settings, including your activity level, nutrition goal, and weight-loss pace, are stored in the private iCloud database of your own Apple Account so they can sync between your devices. Pasa does not store your food entries, water entries, age, biological sex, height, weight, or lean body mass there. Foods you import from Apple Health into Your Foods stay on your device, unless you edit one and choose to save it in iCloud. If you use one as an ingredient in a dish, its name, amount, and calories become part of that dish. The app works fully with iCloud sync off. During first-time setup, Pasa checks whether your iCloud already holds Pasa data so it can offer to restore it. Bitforger cannot see the contents of your private iCloud database. Apple handles iCloud data under its own terms and privacy policy.

### Location and Weather

"Heat where you are" is optional and off by default. When it is on and you allow location access, Pasa asks your device for its approximate location while you are using the app, usually once a day, and sends that location to Apple's WeatherKit service to get the day's weather. Pasa keeps only the date, temperature, and humidity on your device. It does not save your location or keep a location history. Apple handles weather requests under its own terms and privacy policy.

### Other Companies

Except for the Apple services described above, which you choose to turn on, Pasa does not share your information with other companies. The project may include links to third-party websites, including Ko-fi. Opening those links takes you outside the app and is subject to the third party's privacy policy and terms.

## Notifications

If you enable reminders, the app requests notification permission and schedules local notifications on your device. Meal reminders arrive at the times you choose. Water reminders are scheduled from the water you've logged, your target, and the hours you choose. Reminder content is generated by the app and does not require sending your data to a notification server.

When iCloud sync is on, Apple may also send Pasa silent notifications that your data changed on another device. These are only used to sync and are not shown to you.

## Your Choices and Deletion

You can:

- Decline or revoke HealthKit permission in Apple's device settings.
- Turn off "Heat where you are" in the app's water settings, or revoke location access in Apple's device settings.
- Turn iCloud sync on or off in the app's settings. Turning it off stops syncing but does not delete what is already in iCloud. You can delete that from the iCloud storage settings on your device.
- Disable reminders in the app's settings or device notification settings.
- Delete food entries, water entries, dishes, and saved foods using the app's controls.
- Delete the app's locally stored data by deleting the app from your device, subject to Apple's device behavior and backups. This does not delete data in iCloud or Apple Health.
- Manage or delete the app's HealthKit entries through the app and Apple Health.

Because the app does not maintain a developer-controlled account or server, Bitforger does not have a copy of your app data to retrieve or delete.

## Children's Privacy

Pasa is not directed to children under 13. We do not knowingly collect personal information from children.

## Changes to This Policy

This Privacy Policy may be updated when the app's data practices change. The latest version will be available in this repository with its effective date.

## Contact

For questions about this Privacy Policy or Pasa's privacy practices, please open an issue in the project repository or use the project's published support channel.
