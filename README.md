# Planner Scan

Scan a handwritten monthly planner page and add its entries to a shared iCloud calendar.

## Setup

1. Open `PlannerScan.xcodeproj` in Xcode 16 or later.
2. In the target's Signing & Capabilities, pick your team and change the bundle identifier from `com.example.PlannerScan`.
3. Run on an iPhone (the document scanner needs a real camera; "Choose a photo" works in the simulator).
4. In the app: gear icon, paste an Anthropic API key. Allow calendar access and pick the shared calendar.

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
