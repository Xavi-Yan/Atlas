# Atlas

**Your World, Your Story.**

Atlas is a native iOS travel companion built entirely with SwiftUI and SwiftData. It keeps every part of a trip in one place: flights, trains, buses, drives, ferries, stays, places and restaurants. Everything appears on one offline map and in one chronological timeline, and over time it builds a record of your travel footprints.

It is designed to run completely offline, which makes it suitable for the Swift Student Challenge.

## Requirements

- Xcode 26 or later (developed with Xcode 27.2)
- iOS 26 SDK or later. The app uses the `Tab` API and `searchFocused`.
- No third-party dependencies, and Atlas itself makes no network requests. Buttons can open other apps and websites, and say so when there is no connection.

## Run it

1. Open `Atlas.xcodeproj`.
2. Select the **Atlas** scheme and an iPhone simulator, then press Run.
3. On first launch, Atlas seeds illustrative sample data. That includes an upcoming Japan trip (May 19–28, 2027), a New York trip after it, past trips and three fictional friends.

Launch arguments, useful for testing:

| Argument | Effect |
|---|---|
| `-AtlasInMemory` | Uses a throwaway in-memory store |
| `-AtlasNoSampleData` | Starts with no sample data (empty state) |
| `-AtlasOffline` | Makes the buttons that open other apps behave as if there were no connection |

Japan and New York have fixed dates, after Swift Student Challenge judging, so everyone sees the same trip still ahead. To move them, change `japanStart` in `SampleDataSeeder.swift`. If Atlas is first opened on or after May 19, 2027, the same plans move about a year later. Past trips and friends' trips are set relative to the first launch. **Footprints → ⓘ → Reset Sample Data** recreates the samples and keeps your own trips.

## Run the tests

```bash
xcodebuild test -project Atlas.xcodeproj -scheme Atlas -destination 'platform=iOS Simulator,name=iPhone 17'
```

See [TESTING.md](TESTING.md) for what is covered and the latest results.

## Tour

| Tab | What it does |
|---|---|
| **Trip** | Offline map with a three-state itinerary sheet. Picks the current trip automatically, or the next one. Tapping a row or a marker highlights the matching item on the other. Filters narrow the list and the map, and the map's top button shows the whole trip, its flights or one city. The suitcase opens the wallet, guide, lists and reminders. |
| **Plans Changed** (on an upcoming journey) | Say what happened in your own words. Apple Intelligence reads it on the device, Atlas finds what no longer fits, and you preview the new day on the map before applying it. Works with manual controls where Apple Intelligence isn't available. |
| **Show This to Staff** (the card button on an upcoming flight, train, bus, ferry or hotel) | One tap opens a full-screen, large-print card to hold up at a station: the station, the train and one request, such as "Could you point me to the elevator?" At a hotel it covers check-in, check-out, luggage, a taxi and more. In Japan it is in Japanese and English. Every phrase is bundled, so it works offline. |
| **Check My Plan** (the orange row on a trip, or its ••• menu) | Finds entries that don't fit together: a night with no stay, two stays on one night, no transport between hotels, journeys that clash. The same warnings appear while you add or edit an entry, with both entries side by side. Plain Swift, no AI. |
| **Paste Confirmation** (when adding or editing a stay) | Paste a hotel's message. Apple Intelligence reads it on the device, and you compare every detail with the line it came from before it fills in the form. Everything can also be typed by hand. |
| **Next-step buttons** (on every upcoming item) | One main button that fits the item and the time: manage the booking, check in from a day before, directions once it's time to leave. Beside it: flight status, staff card, ride, call, website. Opens the company's app if it's installed, otherwise its website, and copies your code first. |
| **Travel Wallet** (on a trip and on every item) | Tickets, boarding passes and bookings as PDFs or pictures, offline. They open with Face ID or the passcode, and the boarding pass becomes the main button shortly before departure. |
| **Country Guide** | Emergency numbers, tap water, tipping, plugs and spoken phrases for the countries of a trip. Every fact links to the page it was checked against. |
| **Lists and Reminders** | Packing and before-you-go lists suggested from the trip itself. Reminders for check-in, leaving, plans with a time and unfinished lists, delivered by iOS without a connection. |
| **Friends** | The same map-and-panel layout, showing fictional friends' shared trips, sharing permissions, and a privacy explainer. |
| **Add Trip** (the separate + button) | A native sheet with destination search, validated dates and an automatic name. |
| **Memories** | Photos and notes from every trip: one album per trip, sorted by day and place, plus all photos by month and favorites. Photos lie on the map where they were taken. Add up to 50 at once: Atlas reads each photo's date and location on the device and suggests the day and place. A full-screen viewer to swipe, zoom, share and delete. |
| **Footprints** | The same layout: every route and visited country on the map, and a card with a number and a graph for journeys, stays, food, countries and places, with past trips listed below. Each card opens its own page: a globe and past journeys, a key rack, a restaurant bill, country shapes, a sheet of stamps. A year filter applies to all of them. Everything is computed from saved records. |

## Swift Student Challenge package

```bash
sh Tools/make_swiftpm.sh
```

This generates `Submission/Atlas.swiftpm` and `Submission/Atlas.zip` (about 67 MB) from this project. See [ROADMAP.md](ROADMAP.md).

## Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md): modules, data model, key algorithms
- [DESIGN.md](DESIGN.md): visual and interaction design decisions
- [ROADMAP.md](ROADMAP.md): what's next, including Swift Student Challenge packaging
- [PROGRESS.md](PROGRESS.md): what is done and what was verified
- [TESTING.md](TESTING.md): test plan and results

## Data and credits

- Country shapes come from [Natural Earth](https://www.naturalearthdata.com/) (1:50m admin-0 countries, public domain). They are preprocessed by `Tools/build_world_map.py` into a compact 308 KB binary file, `world.atlasmap`.
- Street maps contain data © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors, available under the [Open Database License](https://opendatacommons.org/licenses/odbl/). They were prepared from the [Protomaps](https://protomaps.com) basemap into `streets.atlasmap`. The whole world has coastlines, land cover and big cities; every place in the sample trips has streets and buildings. The sample drives and train rides follow OpenStreetMap roads and tracks. The app shows the credit on the map and under **Footprints → ⓘ**.
- The place catalog (`catalog.json`, 435 entries) is hand-curated sample data with approximate coordinates. `Tools/build_catalog.py` generates it.
- The app icon is drawn with Core Graphics by `Tools/make_app_icon.swift`.
- All flight numbers, schedules, reservations and people in the sample data are **illustrative**. They are not live or verified information.
