# Atlas Architecture

Atlas is a single-target SwiftUI app (iOS 26+, Swift 6, default `MainActor` isolation). It persists data with SwiftData and has no third-party dependencies or network access. Pure value types such as `DayKey`, the enums and geometry structs are declared `nonisolated`, so services and tests can use them from any context.

```
Atlas/
  App/            AtlasApp (container, seeding, AppState), RootTabView (3 tabs + detached Add Trip button)
  Models/         SwiftData @Models, AtlasSchema + value types (DayKey, enums, geo types)
  Persistence/    SampleDataSeeder (versioned, idempotent)
  Services/       Pure logic: TripSelector, ItineraryBuilder, FootprintsCalculator,
                  PlaceCatalog/PlaceResolver, Geo, Formatters
  Components/     Design tokens, MapPanel (shared page layout), shared views, form helpers
  Features/       Map, Trip, CreateTrip, Transportation, Stays, Places, Dining,
                  Memories, Footprints
  Resources/      world.atlasmap + streets.atlasmap (offline maps), catalog.json, asset catalog
AtlasTests/       Swift Testing suites (90 tests; 3 need Apple Intelligence)
Tools/            Data, icon and .swiftpm generators (not shipped)
Submission/       Generated Atlas.swiftpm + Atlas.zip (do not edit by hand)
```

Views are thin. Every rule that matters, such as which trip to show, how the itinerary is ordered, what counts in Footprints, and how routes are drawn, lives in `Services/` as a plain function. Each one is unit-tested.

## Data model (SwiftData)

| Entity | Purpose | Key relationships |
|---|---|---|
| `Trip` | The organizing unit. Holds name, date-only range, purpose and destinations (JSON). | cascade → `journeys`, `stays`, `visits`, `diningVisits`, `memories`, `documents`, `listItems` |
| `Journey` | One transport segment of any mode | `origin`/`destination: Place`; cascade → `memories` |
| `Stay` | One accommodation record. Check-in and check-out rows are *derived* from it. | `place: Place`; cascade → `memories` |
| `Visit` | One visit to an attraction | `place: Place` |
| `DiningVisit` | A first-class restaurant experience: rating, dishes, price, party size | `place: Place` |
| `Place` | A reusable geographic identity (airport, station, hotel, restaurant…) | nullify inverses from journeys, stays, visits and dining |
| `Memory` / `MediaAsset` | A memory attached to a trip and optionally to one record. An empty `dayKey` means its photos have no date. Photos use `.externalStorage`. | cascade → `media` |
| `FriendProfile` / `TripParticipant` | Not used any more. An earlier version had fictional friends; the types stay so its saved files still open and `AtlasSchema.removeFriends` can delete those friends and their trips at launch | cascade → their trips |

Conventions:

- **Identifiers.** Every entity has `@Attribute(.unique) var id: UUID`.
- **Enums.** Stored as raw-value strings, with computed typed accessors. This avoids schema churn.
- **Date-only facts.** Trip range, untimed visits and check-in days are stored as `DayKey` strings (`yyyy-MM-dd`), never as a made-up midnight.
- **Exact moments.** Stored as an absolute `Date` plus the IANA time zone of the place. A journey has separate departure and arrival zones. The arrival day offset (+1 / −1) is computed in each endpoint's own zone.
- **Place vs. visit.** A `Place` is *where*; a `Visit` or `DiningVisit` is *when you went*. Two dinners at the same restaurant are one `Place` and two `DiningVisit`s, which is how Footprints counts "visits" and "unique restaurants" separately.
- **De-duplication.** `PlaceResolver` reuses an existing `Place` by catalog ID. For manual entries, a place with the same name within 300 m counts as the same place.

## Key algorithms

### Trip selection (`TripSelector.select`)

1. A manually picked trip, if it still exists. The pick is persisted in `UserDefaults`.
2. Otherwise the active trip. When trips overlap, the order is earliest start, then name, then UUID, so the result is deterministic. Every active trip is returned so the UI can offer a switcher.
3. Otherwise the nearest upcoming trip.
4. Otherwise an empty state. Past trips remain reachable from the picker.

Lifecycle depends only on dates. It never depends on the status of individual records.

### Itinerary (`ItineraryBuilder`)

- **One flat stream.** Every record is flattened into `ItineraryEntry` rows, and each stay produces two rows (check-in and check-out).
- **Sort key.** Rows sort by the exact moment of the event. Untimed rows sort at the end of their day.
- **Grouping.** Rows are grouped by local `DayKey`, and every trip day is included, even empty ones.
- **Day titles.** Each day is titled "Travel Day", with the city you sleep in, or with the dominant city.
- **Filters.** Filters hide rows but never change day titles.

### Memories (`MemoryLibrary`, `PhotoSorter`, `PhotoImport`, `PhotoStore`)

- **Albums aren't stored.** `MemoryLibrary` derives days, months, covers and the viewer's order from the trips' memories, so they always match the plans.
- **Where a photo goes.** `PhotoSorter` uses plain rules. With a location, the nearest plan of that day within 1 km; places typed in by hand are skipped, because they sit in the middle of their city. Without one, the plan that began last (up to 2.5 hours for a place, 2 for a meal). Otherwise the journey under way, by the clock at either end. Otherwise just the day. Photos without a date are "Unsorted".
- **Local clock.** Cameras save the time without a time zone, so `MediaAsset.takenLocal` keeps it as text. It is optional, so older stores open unchanged.
- **Location left out.** Saved copies are at most 2048 pixels and carry no metadata, so a photo shared from Atlas doesn't say where it was taken.
- **Memory use.** ImageIO decodes straight to the size needed, away from the main thread, and photos are read one at a time. `PhotoStore` caches small versions.
- **No duplicates.** A photo with the same second and size as one already in the trip is skipped.

### Footprints statistics (`FootprintsCalculator.compute`)

`FootprintsGraphs.swift` turns the statistics into what each graph shows (bars, windows, plates, outlines), apart from the drawing, so it can be tested. `CountryOutline` keeps the largest landmass and the islands near it, so France isn't a speck beside French Guiana. The front page is `FootprintsCards`; the pages behind it are sheets (`FootprintsSheet`), which share one year filter. What a sheet looks like (scroll position, chosen item, filter, open lists, map) is in a `FootprintsPage`, which outlives it: `AppState` keeps it while one of its items is open on the panel, and presents it again when that item closes.

- **What counts.** Only Completed journeys, Stayed stays and Visited places or restaurants count. Planned, skipped and cancelled records never count.
- **No double counting.**
  - Places are de-duplicated by `Place` identity.
  - Cities are de-duplicated by (city, country code).
  - Countries are counted from the union of all confirmed records.
- **Connections.** If the next journey leaves the same city within 24 h, and there is no stay, visit or meal there, the arrival is a *transit stop*, not a visited city. For example, Frankfurt on the way to Athens.
- **Return home.** The final arrival back in the trip's starting city is not counted as a visit.

### Offline map (`Features/Map`)

- **Street maps.** `streets.atlasmap` (68 MB) holds the map itself: coastlines, land cover and big cities for the whole world, and roads, railways, parks, buildings and names for the areas in `Tools/street_map_areas.json`.
  - `StreetMap` reads tiles from the memory-mapped file. If a tile isn't there, it uses a less detailed one around it.
  - `StreetTileRenderer` draws a tile into an image off the main thread. `StreetTileStore` caches the recent ones, sized to the screen, so panning only moves finished images. All maps on screen share one queue.
  - Labels are drawn live on top, so they stay upright and sharp and keep clear of pins.
  - Where the data ends, tiles fade into the world map.
  - To rebuild it after changing the sample trips, run from the repository root:
    1. `python3 -I Tools/make_street_map_areas.py` works out the areas from the sample data.
    2. `python3 -I Tools/fetch_street_tiles.py <build> Tools/street_map_areas.json <cache>` downloads about 220 MB. Add `--plan` to see the size first.
    3. `python3 -I Tools/build_street_map.py <cache>/<build> Tools/street_map_areas.json Atlas/Resources/OfflineMap/streets.atlasmap`
    4. `python3 -I Tools/trace_routes.py <cache>/<build> Atlas/Resources/SampleData/sample_routes.json` makes the sample drives and trains follow real roads and tracks.
- **Country shapes.** Used for visited countries, country names, and as a stand-in while map tiles are being drawn. Natural Earth 1:50m countries are quantized to int16 deltas in a 308 KB binary file. `WorldAtlas` decodes it once into low- and high-detail `Path`s per country.
- **Projection.** Web Mercator onto the unit square (`MapProjection`).
- **Camera.** The `MapCamera` (centre and zoom) is `Animatable`, so camera moves interpolate smoothly inside a single `Canvas` pass.
- **Opening view.** A trip opens on `MapContentBuilder.tripArea`: its destinations, stays, places, restaurants and the ground travel between them. Flights and the way to and from home are left out. The map button returns to that view, and a second tap includes the flights.
- **Antimeridian.** Longitudes are unwrapped and three world copies are drawn. Bounds use the *circular* longitude range, so a Tokyo–Houston trip frames the Pacific.
- **Routes.** Flights are geodesic great circles (`Geo.greatCircle`). Rail, road and ferry routes use stored geometry where available. Each route carries a `RouteSource` (recorded, provider, approximate, greatCircle, straight), and approximate or straight routes are drawn dashed or dotted, so they are labelled honestly.
- **Progressive detail.**
  - Below zoom 6.2, places are summarized per city. Nearby city summaries then merge greedily in screen space ("Tokyo +3").
  - Above zoom 6.2, places cluster on a 44 pt grid.
  - Labels appear only at higher zoom levels. The names of stations and airports move clear of nearby pins, and are left out when there is no room.
- **Interaction.** Hit-testing for routes and markers happens in screen space. Pan has momentum, which is disabled under Reduce Motion. Pinch zoom is anchored at the touch point.

### Trip Rescue (`TripRescue`, `RescueAssistant`)

"Plans Changed" on a journey turns a sentence like "My train gets in three hours late. Keep dinner." into a checked proposal.

| Step | Who | Where |
|---|---|---|
| Read the sentence: timing, which journey, what to keep | Apple Intelligence (on-device Foundation Models) | `OnDeviceRescueReader` |
| Turn the reading into minutes | Swift | `RescueTiming` |
| Find conflicts, work out options, preview a day | Swift | `TripRescue.plan`, `.options`, `.preview` |
| Put the result into words | Apple Intelligence, then checked by Swift | `explain`, `RescueWording.isFaithful` |
| Understand a typed reply to the options | Apple Intelligence | `choice` |
| Save, undo | Swift | `TripRescue.apply`, `.undo` |

Why it is split this way. These are measurements with the real model on a Mac (macOS 27.2), using the sample Japan trip:

| Design | Result |
|---|---|
| One big form for everything | 3 of 34 sentences fully right; it marked nearly every plan as "keep" |
| The model calls Swift tools and plans by itself | 6 of 14; wrong time arithmetic and assumed requests |
| Small separate requests with examples (used) | 59 of 60 fully right, including 26 of 26 written after the prompts were tuned |
| Replies to the options, described by button title only | 11 of 16 |
| Replies, with each option described in full (used) | 31 of 32 |
| Explanation, conflict first, with examples (used) | 11 of 11 passed the fact check |

Rules that follow from this:

- Guided generation limits answers to records that exist, so the model can't invent a booking.
- A clock time the model copied beats any arithmetic it did.
- An explanation is shown only if its times match the plan, every conflict is mentioned, and nothing that fits is called a problem. Otherwise Atlas shows its own plain text.
- The delay controls and "Keep as planned" switches are the same state the model fills in, so the flow works without Apple Intelligence, after a safety-filter refusal, or after an unclear answer.
- Reservations start protected. Only one plan is moved at a time, nothing is saved before "Apply to Trip", and the scheduled arrival is never overwritten (`Journey.expectedArrival` holds the new one).

### Check My Plan (`PlanCheck`, `PlanWarning`)

`PlanCheck.warnings(in:today:)` is a pure function over plain values (`PlannedTrip`), so an unsaved form can be checked by adding its draft to a copy of the trip. It uses no AI and no network.

| Check | Rule |
|---|---|
| Night with no stay | Nights at home and nights spent on a journey don't count. Empty nights in a row are one warning. A trip with no stays at all stays quiet. |
| Two stays on one night | Unless they are at the same place. |
| No transport between hotels | Over 30 km apart, and no journey that ends nearer the next hotel than the last one. Day trips don't count. |
| Arriving after check-in day, or later than the hotel's late-arrival time | The first uses dates, the second the rule saved with the stay. |
| Journeys that clash, or leave from another airport | In real time, across time zones. |
| A plan during a journey | Timed plans only. |

- **Only your own current and upcoming trips** are checked. Cancelled entries are ignored.
- **A fix is offered only when there is one clear answer.** Warnings never stop a save.
- **"This Is Fine"** saves the warning's identity in `Trip.hiddenWarnings`. The identity includes the dates, so the warning returns if they change.
- **What it can't see**: opening hours, availability, travel time on foot, or live times. The screen says so.

### Paste Confirmation (`BookingText`, `BookingReader`)

| Step | Who |
|---|---|
| Say what the text is; politely decline tickets, restaurants and anything else | Apple Intelligence |
| Find every date and time, in many formats, English and Japanese | Swift (`BookingText`) |
| Say what each date and each time means | Apple Intelligence, one small question each |
| Check order, nights and trip dates; ask how 05/06 is written | Swift (`BookingFacts`) |
| Compare each detail with the line it came from | The traveler |

- **Why the model doesn't write dates.** In a first design it answered "what is the check-in date?" directly and got 2 of 8 messages wrong. Now it can only label a date that is really in the message, so it can't invent one.
- **Measured** with the real model on a Mac (macOS 27.2), on 48 made-up messages, including tickets, receipts, Japanese, Spanish, French and German: 43 fully right, 3 with something left blank or declined, 2 with a wrong late-arrival time (a parking gate and an end of check-in). No wrong date. The rules were adjusted using these messages, so expect a little less on real ones; that is why the review screen exists.
- **Privacy.** The pasted text is never saved. Only the details the traveler keeps are.

A late-arrival time saved with a stay is also used by Plans Changed: if the new arrival is later, "Needs you" quotes the hotel's own line.

### Shared map-and-panel layout (`Components/MapPanel.swift`)

Trip, Memories and Footprints are all built on `MapPanelScreen`: a full-screen map with a draggable panel in front. Each page supplies only its map content, map buttons, callout and panel content.

- **One panel position.** `RootTabView` owns a single `SheetState` and shares it through the environment, so the panel keeps its size and place when switching tabs. Each page keeps its own `MapController`, so every map remembers where it was left.
- **Why a custom panel.** It has three heights (compact, medium, large) and replaces `.sheet`, so the tab bar stays visible and the map stays interactive behind it. If the system cancels a drag, the panel still snaps to a height. The grabber is an accessibility-adjustable control.
- **Scrolling moves the panel first.** The header drags the panel directly. Scrolling content does it through `movesPanelWhenScrolled()` (`Components/PanelScrollLink.swift`): dragging up raises the panel and then scrolls the content, and dragging down returns the content to its top and then lowers the panel, all in one gesture. SwiftUI can't hand a drag over between two views, so this small UIKit bridge listens to the scroll view's own pan gesture. The rules themselves are in `SheetState` and are unit-tested.
- **Pages inside a tab.** `PanelStack` opens an album or a past trip on top of the tab's first page with a cross-fade, so the panel doesn't move. The back button, a swipe from the left edge, or tapping the current tab again goes back. The open pages are stored in `AppState.memoriesPath` and `footprintsPath`.
- **Performance.** Only small wrapper views read the live panel height, so dragging doesn't redraw the map.

### Search (`PlaceCatalog`)

`PlaceSearchProvider` is a protocol, and the bundled catalog is one implementation of it. Results are ranked by:

- prefix match
- word match
- code match (IATA or station)
- proximity to the trip

Matching is diacritic- and width-insensitive. A future MapKit or provider-backed search can implement the same protocol.

### Next-step buttons (`ItemActions`, `TravelServices`, `ItemActionsView`)

- **`ItemActions`** is a pure function from an item and a time to one main action and the others in order. Rules: a flight's booking until a day before, check-in until four hours before, then directions, then flight status; a hotel's app until the day of arrival, then directions; places and restaurants lead with directions.
- **`TravelServices`** lists 14 airlines, Eurostar, 5 hotel groups and Airbnb. App links come from each company's `apple-app-site-association` file and web pages from their official sites (2026-12-27). Hotel brands were checked against each group's own brand list (2026-12-28); everyday names such as W, Thompson and Pullman count only at the start of a hotel's name. Apple's on-device model was tried for this and got 15 of 30 hotels wrong, so it isn't used. A company is matched by name or brand, whole words only; a flight number's code is used only when no company is named.
- **App first, website second.** iOS 27 deprecates `canOpenURL`, so Atlas opens the universal link with `universalLinksOnly` and falls back to the web page if no app takes it. When offline it shows the place or code instead of a dead page. `NWPathMonitor` only watches the connection.
- **Directions use the name and city**, never coordinates: bundled ones are approximate, and places typed in by hand sit at their city's centre.
- **Private codes** never go into a link. They are copied on this device only and leave the clipboard after ten minutes.

### Travel wallet (`WalletDocument`, `WalletStore`, `WalletLock`)

- **Files stay out of the database.** `WalletStore` writes each one to Application Support with complete file protection, so iOS encrypts it and it can't be read while the device is locked. The record holds only a name, a type and what it belongs to.
- **No leftovers.** Deleting a document, its item or its trip removes the record by cascade; `removeOrphans` then removes files without one, at launch and after a delete. A run with throwaway data uses a temporary folder.
- **Lock.** `WalletLock` asks for Face ID, Touch ID or the passcode, and locks again when the app is left. A device with no passcode can't lock, and the viewer says so. Simulators claim to have a passcode but never ask for it, so without simulated Face ID they count as having none.
- **One viewer.** A picture becomes a one-page PDF. The viewer covers itself in the app switcher and turns the screen up for a scanner.
- **Examples** in the sample trip are drawn by `SampleTicket`, without barcodes or company designs, and say they are samples.

### Country guide (`CountryGuide`, `GuideBook`)

`country_guide.json` is built by `Tools/build_country_guide.py`, which holds the facts with their sources. Tests fail if a fact has no source. Countries come from destinations, stays and places, not from airports on the way. Plug advice compares the device's region with the destination.

### Reminders and lists (`ReminderPlanner`, `ReminderCenter`, `ListSuggestions`)

- **`ReminderPlanner`** is a pure function from a trip to its reminders. It leaves out codes, seats and addresses, because reminders show on the lock screen.
- **`ReminderCenter`** replaces all scheduled notifications when the app is opened, left, or a setting changes, so a changed plan never leaves a stale reminder. iOS keeps 64 at most, so the 60 soonest are scheduled.
- **Leaving times are the traveler's choice.** Atlas can't see traffic and doesn't pretend to.

### Show This to Staff (`StaffCard`, `StaffPhrasebook`, `StaffCardView`)

A large-print card for station, airport, pier and hotel staff, made from a saved `Journey` or `Stay` (`StaffSubject`).

- **Bundled phrases.** `staff_phrases.json` holds every request in English and Japanese, with versions for flights, buses, ferries and arriving. `|` marks where a line may break, because Japanese has no spaces.
- **Hotels** have their own requests (`settings` in the file) and share a few, such as the elevator. The two ends are check-in and check-out. Airbnbs and vacation rentals have no front desk, so they don't offer a card.
- **No machine translation.** In a test of 8 requests with the on-device model, "I use a wheelchair. Could you help me board?" was refused by the safety filter, "write that down" came back as "finish writing", and "I'm on the wrong platform" lost the platform. Apple's Translation framework needs language packs that an offline device may not have.
- **Local names** come from `localName` in the place catalog, found by `Place.catalogID`, so saved trips need no migration. A station the traveler renamed or typed shows exactly what they typed.
- **Language** follows the country of the station shown. Without bundled phrases the card is in English and says so.
- **Adding a language**: add an entry to `languages`, a text for every request, and local names in `Tools/build_catalog.py`. The tests fail if a phrase is missing.
- **Private details** (seat, room, booking reference, price, notes) are not part of `StaffCard` at all.

## App lifecycle

`AtlasApp` builds the `ModelContainer`. If the on-disk store fails to open, it falls back to an in-memory store and shows a non-blocking error instead of crashing. On launch it runs `SampleDataSeeder.seedIfNeeded`. Seeding is guarded both by a dataset version in `UserDefaults` and by checking for existing `isSample` trips, so it can never duplicate data. The upcoming trips start on a fixed date (`SampleDataSeeder.japanStart`), so every judge sees the same trip still ahead; past trips are relative to the first launch.
