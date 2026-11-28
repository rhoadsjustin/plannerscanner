# Planner Scan

Scan a handwritten monthly planner page and add its entries to a shared iCloud calendar.

## Setup

1. Open `ios/PlannerScan.xcodeproj` in Xcode 16 or later.
2. In the target's Signing & Capabilities, pick your team. The bundle identifier is `com.rhoadsjustin.PlannerScan`.
3. Run on an iPhone (the document scanner needs a real camera; "Choose a photo" works in the simulator).
4. In the app: gear icon, paste an Anthropic API key. Allow calendar access and pick the shared calendar.

## Building for TestFlight with EAS

The app is fully native Swift. `package.json`, `app.json`, `eas.json` and `ios/Podfile` exist only so EAS Build can build it on Expo's cloud Macs; there is no JavaScript and no pods.

1. `npx eas-cli init` once to link an Expo project.
2. `npx eas-cli build --platform ios --profile production`
3. `npx eas-cli submit --platform ios --profile production --latest`

Build numbers are kept by EAS (`appVersionSource: remote`) and increase on every build. EAS writes the number into `ios/PlannerScan/Info.plist`, which is why the project uses that plist directly instead of a generated one.

## Trying it without an API key

A Debug build launched with the `-sampleScan` argument skips the API and uses a canned page, so you can exercise review, duplicate detection and saving in the simulator. Release builds ignore it.

## How it works

- `ScannerView` wraps the system document scanner (VisionKit).
- `PlannerReader` sends the page images to the Anthropic Messages API and gets JSON back: day number, title, optional times, confidence.
- `DraftBuilder` (in `Models.swift`) turns day numbers into dates for the month you picked.
- `ReviewView` lets you fix titles, dates and times and untick anything wrong before saving.
- `CalendarService` writes to the chosen calendar with EventKit and flags entries that already exist (same title, same day), so re-scanning a page as the month fills in doesn't create duplicates.

## Notes

- The API key lives in the device Keychain and calls go straight from the phone to the API. Fine for a personal app; route through your own server before distributing it.
- Entries with no written time become all-day events.
- If an entry is reworded on paper after it was scanned, the next scan treats it as new. Delete the old event by hand.
