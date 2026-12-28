# Atlas Testing

## Automated tests

Swift Testing, in the `AtlasTests` target (hosted in the app). Every test builds its own in-memory SwiftData container. Seeding tests use a throwaway `UserDefaults` suite, so tests never touch real data.

```bash
xcodebuild test -project Atlas.xcodeproj -scheme Atlas -destination 'platform=iOS Simulator,name=iPhone 17'
```

### Latest result (2026-12-28, Xcode 27.2, iOS 27.2 Simulator, iPhone 17e)

```
✔ Test run with 192 tests in 22 suites passed. (5 skipped: Apple Intelligence isn't ready in this simulator.)
** TEST SUCCEEDED **
```

The 5 skipped tests were last run on 2026-12-25 on the iPhone 17 simulator, where Apple Intelligence was ready: all 5 passed with the real model.

### Coverage by requirement

| Requirement | Suite / tests |
|---|---|
| Trip selection | **Trip selection** (8): empty state; active beats upcoming; overlapping active trips resolve deterministically regardless of input order; nearest upcoming; past-only → empty; manual pick wins; a stale manual ID falls back; inclusive start and end boundaries |
| Date validation and the Create Trip flow | **Validation and Create Trip** (7): trip dates, at least one night for a stay, arrival after departure, name; `TripDraft` needs a destination and valid dates; the auto-name is suggested until the user edits it and duplicate destinations are ignored; the draft persists as an empty trip |
| Time zones and overnight journeys | **Dates and time zones** (6): `DayKey` arithmetic and leap years; local day independent of the device's zone; IAH→NRT departs 10:50 CDT and arrives 14:25 JST the next day (+1, 13 h 35 m); eastbound date-line arrival (offset −1); passing time never completes a journey; untimed events sort after timed ones |
| Itinerary | **Itinerary** (3): one stay → check-in and check-out rows counted once; empty days, city titles, day numbers and today; filters hide rows but not data |
| Persistence and relationships | **Persistence and relationships** (5): dining visit + memory + photo bytes round-trip through a fresh context, inverses maintained; date-only values stay dates; deleting a trip cascades to every record, memory and media asset but keeps `Place`s; deleting a record removes its memories but keeps the trip; catalog places are de-duplicated |
| Restaurant counts and Footprints aggregation | **Footprints statistics** (11): distance by year (the last six, with empty ones) or by month; one hotel window for each night, or an equal share when there are too many; country outlines without faraway territories; stays are grouped by brand, Airbnb and Other, add up to the totals, and include hotels typed in by hand; visits vs. unique restaurants, with planned and skipped excluded; only completed journeys count, with time and distance; connections are transit stops and returning home isn't a visit; a long layover with a visit *is* a visit; places de-duplicated across trips, plus the year filter; sample-data totals are internally consistent |
| No duplicate seeding | **Sample data** (6): seeding twice, or with the version flag lost, never duplicates; the sample data meets the brief (Japan is the next trip, New York follows, nothing in a future trip looks finished, at least 2 complete dining visits with memories, past road trip, honest flight routes); Japan has the same dates on five launch days from December to May 18, and moves on a year after that; Reset removes only sample data; friends saved by an earlier version are deleted with their trips, and the traveler's own trips are untouched |
| Shared panel | **Map panel** (11): the three heights are ordered and fit on screen; the position survives laying out another page; drags snap to the nearest height, including interrupted ones; opened pages go back one at a time or straight to the first page; going back from an item reopens the Footprints sheet it came from, as it was left; worldwide travel is centered above the panel; a trip opens on its places, not on the flight from home; dragging content raises the panel before scrolling and lowers it only from the top of the content; a flick moves one height |
| Street map | **Offline street map** (8): every place in the sample trips has building-level data; the whole world has coastlines; sample drives and trains follow real roads and tracks end to end; tiles contain roads, buildings and English names; missing detail falls back to a wider tile; tiles draw into an image; two maps on screen both load fully; damaged or missing files don't crash |
| Offline operation | **Offline resources** (4): the world map loads from the bundle (more than 150 countries); search works offline, including codes and diacritics; Houston→Tokyo great circle arcs north at about 10,700 km; projection round-trips |

### Removing Friends

Checked by hand in the iPhone 17e simulator (2026-12-28): a store saved by the version with friends opens with its 5 own trips and all their journeys, stays, places, meals and memories, and without the 3 friends and their 5 trips; Trip and its menu, Memories, Footprints, About. Checks dated earlier in this file mention the Friends tab, which no longer exists.

### Memories

`MemoryTests` (6): a photo goes to the nearest plan, or by time without a location, or to the journey under way; hand-typed places aren't trusted; date and location are read from a real JPEG and left out of the saved copy; imported photos join existing memories, in the order taken, without duplicates; albums, months and notes; every sample picture can be drawn.

Checked by hand in the iPhone 17e simulator (2026-12-28): albums, all photos and favorites; the viewer (swipe, zoom, hide the text, delete, Show in Trip); prints in the timeline and on the map; the Memories filter on your own and a friend's trip (words only); adding eight test photos through the system picker, all matched as expected, and moving one; dark mode and large text; the empty tab; a store saved by the previous version. **Not checked:** real camera photos, sharing a photo to another app, fifty photos at once, iPad.

### Wallet, guide, reminders and lists

`WalletTests` (8): files save and open again; unusable files are refused with a reason; deleting an item or trip removes its files; the lock follows the device; examples say they aren't real; the boarding pass becomes the main action an hour before departure; the suitcase menu says what the trip has; the header leaves the year out only while it is obvious. `CountryGuideTests` (4): every fact has a secure source; the emergency numbers one by one; adapters between countries; every sample trip has its guide. `RemindersTests` (6): when check-in and leaving reminders come; order and limit; nothing private; the same moment in any time zone; unfinished lists; suggestions from the trip.

Checked by hand in the iPhone 17e simulator (2026-12-27): all four pages, the lock with simulated Face ID and with no passcode, and adding a picture. On 2026-12-28, after they moved behind the suitcase button: the menu, the guide opened from it, the map button's Whole Trip, With Flights and cities (also a city the filter hides), a friend's trip without the suitcase, and dark mode with large text. A temporary test confirmed that iOS delivers a reminder, that 35 are scheduled for the Japan trip, and that turning reminders off removes them.

### Next-step buttons

`ItemActionsTests` (11): the main action of a flight and a hotel through time; companies recognized by name, code or brand without guessing; every sample airline has a check-in page; Japanese domestic flights; secure links only; map links carry the name and city, correctly encoded; booking codes never appear in a link; phone numbers and web addresses as people type them; empty form fields don't erase saved contact details.

Checked by hand in the iPhone 17e simulator (2026-12-27): flight, hotel and restaurant pages, the maps question, Apple Maps with the destination filled in, falling back to Safari, the offline message, calling on a device without a phone, adding a phone number, large text, and a store saved by an earlier version. **Not checked:** the airline, hotel, Google Maps and Uber apps themselves, which the simulator can't install.

### Show This to Staff

`StaffCardTests` (17): every request exists in every language, mode and end of the journey; every Japanese station, airport and hotel has its local name; the Kyoto card word for word; arriving, reported delays, other countries, missing and renamed details; seat, room, booking reference, price and notes never appear; when the button is offered. For hotels: the ryokan card word for word at check-in and check-out; hotel and journey requests stay apart; no card for apartments or finished stays; an arrival after midnight still opens on check-in.

Checked by hand in the iPhone 17 simulator (2026-12-25): open the card from the row and the journey page, switch ends, change the request, long airport names, dark mode, and the largest text size. The Japanese wording was compared with Apple's offline translation back into English, which catches big mistakes only. **A fluent speaker has not checked it.**

At the largest text sizes the Trip page itself is cramped: names are cut off and the header icons touch. The card is not affected.

### Field Atlas theme

`ThemeTests` checks that every text and category colour has a contrast of at least 4.5 : 1 on paper and on cards, in light and dark, and that the map redraws when the appearance changes.

Checked by hand in the iPhone 17 simulator (2026-12-25): Trip, Friends and Footprints; flight, train and restaurant pages; a memory; Check My Plan, Add Stay, Paste Confirmation, Add Trip, Your Trips, Plans Changed with its preview, and the staff card. Dark mode was checked on Trip, Add Trip and the Tokyo street map, and the largest text sizes on the Trip page only. Screenshots from before this date in the table below describe the older dark-blue look.

### Check My Plan and Paste Confirmation

`PlanCheckTests` covers every check with a planted mistake and with a similar plan that is fine (overnight flights, day trips, two rooms in one hotel, different airports days apart), the fixes, hiding a warning, and every sample trip: Japan has exactly one thing to check, the others none.

`BookingReaderTests` covers date and time formats, dates with two readings, missing years, disagreements in a message, and the whole flow with scripted answers. `BookingReaderLiveTests` asks the real model and runs only where Apple Intelligence is ready. [ARCHITECTURE.md](ARCHITECTURE.md) has the results for 48 messages. All of them were made up.

Checked by hand in the iPhone 17 simulator (2026-12-25), where Apple Intelligence was ready:

- With the real model: the sample booking up to the review screen, a bus ticket declined, and "My train gets in five hours late. Keep dinner." up to the preview, with the ryokan's late-arrival notice.
- With prepared answers: the sample booking to the end (warning, one-tap fix, save, warning gone).
- With planted mistakes: three warnings in the list, hide one, open an entry from its tile, the warning in the flight form, dark mode, and the list at a large accessibility text size.
- Existing data: a store created by the previous version opened in this one with all 10 trips, 23 stays and 39 journeys.

### Trip Rescue

`TripRescueTests` covers conflicts, options, both preview days, apply, undo, turning the model's answers into minutes, the fact check, and the flow with a scripted reader and with none.

`TripRescueLiveTests` asks the real on-device model. It is skipped unless Apple Intelligence is ready, so run it on a supported iPhone or iPad. "My Mac (Designed for iPad)" also works, once Xcode has registered the Mac with your developer team.

Before that, the same code was run on a Mac from the command line against 60 sentences and 32 replies. [ARCHITECTURE.md](ARCHITECTURE.md) has the results. They were repeated on 2026-12-21 with Japan as a future trip, which gives the model five journeys to choose from instead of four: same results, plus 14 of 14 new sentences about the flights and trains.

Checked by hand in the iPhone 17 simulator (2026-12-19): open the train, set 3 h, preview Sunday and Monday, apply, see the new arrival and the Undo card, undo. The Apple Intelligence screens were checked for layout only, with prepared answers, including dark mode and large text.

Repeated on 2026-12-21 with the fixed dates, up to the preview: **Next Trip · May 19 – 28, 2027**, Transport filter, Kyoto train on Sunday, May 23, 3 h, preview May 23 and 24.

## Manual verification in the iOS Simulator (2026-12-08)

The Japan trip was still under way ("Day 4 of 10") in these checks. Since 2026-12-21 it is an upcoming trip, so Footprints now shows 4 countries, 15 cities, 3 trips and 17 journeys.

Run on an **iPhone 17 simulator (iOS 27.2)** with the Debug build. Each check below was performed by actually launching the app and taking screenshots.

| Area | What was checked | Result |
|---|---|---|
| Launch and sample data | First launch seeds data and opens on **Japan Discovery · Current Trip · Day 4 of 10** | ✅ |
| Trip map | Great-circle IAH→Tokyo route; city summaries | ✅ after fix: Tokyo and Osaka summaries overlapped at world zoom, so nearby cities now merge ("Tokyo +3") |
| City focus | Choosing Kyoto (a chip until 2026-12-28, now in the map button's menu) zooms to Kyoto; places, clusters and the dashed approximate rail route show | ✅ |
| Row → map | Tapping the flight row opens its detail: route highlighted, a plane marker at the midpoint, times in local zones with a +1 day | ✅ after fix: Tokyo showed "GMT+9" and now shows "JST" |
| Footprints | 5 countries (Frankfurt correctly treated as a connection), 16 cities, 3 trips, 18 journeys; year filter chips; airport, station and stay breakdowns | ✅ |
| Create Trip | Add Trip tab → sheet → destination search → Lisbon → auto-name "Lisbon Trip" → Create → empty overview with four add tiles | ✅ after fixes: the search field now focuses automatically; "Popular" lists one city per country; the empty trip shows a destination pin at country zoom |
| Footprints front page and inner pages (2026-12-28) | All cards and pages on iPhone 17e; All Time and 2025; keys, countries and markers move the map; a stay and a flight open and go back to the page they came from; dark mode; large text on the front page, Journeys and Stays | ✅ after fixes: Back used to land on the trip's timeline; at the largest text sizes VoiceOver found the map instead of the Back button; the red card glared in dark mode. Not checked: Reduce Motion, iPad, a real iPhone |
| Footprints pages as sheets (2026-12-28) | All five sheets on iPhone 17e: keys, countries, groups of pins and a pin move the small map; a hotel and a meal open on the panel at half height and Back returns to the same scroll position, open list and map; the year carries over; each sheet's top in its card's color; dark mode; large text on Food | ✅ after fixes: the panel stayed at full height and hid the big map; the title on the colored top was invisible |
| Detached Add button (2026-12-15) | "+" sits in its own circle beside Trip, Friends and Footprints; from Footprints it opens the Add Trip sheet, and Cancel returns to Footprints | ✅ on iOS 27.2; the iOS 26 fallback was not run |
| Shared map-and-panel layout (2026-12-15) | Panel edge, title and buttons line up on Trip, Friends and Footprints; the height carries over when switching tabs at compact, medium and large; checked in light and dark mode, and with no data | ✅ after fixes: the end of a list could sit behind the tab bar at full height; header text shrank at compact height |
| Pages inside Friends and Footprints (2026-12-15) | Open a trip from a map marker, a row and a flight's Details; go back by button, edge swipe and tapping the tab again; friend and year filters move the map; delete a past trip opened from Footprints | ✅ after fixes: deleting a year's last trip left that year selected; a drag interrupted by a closing page left the panel between heights |
| Scroll to expand (2026-12-15) | On Trip: one slow drag raises the panel and carries on into scrolling, and back down again; quick flicks on Trip, Friends and Footprints; also on a flight's detail page | ✅ after fix: the list jumped when it took over from the panel |
| Street map, Tokyo (2026-12-15) | Region, city, neighbourhood and building zoom; fade at the edge of the data; labels clear of pins; OpenStreetMap credit. Zooming in held 60 frames per second in a Debug build on the simulator | ✅ after fix: the camera crossed empty ocean on its way to a city |
| Street maps, all sample places (2026-12-16) | Kyoto and the Highway 1 drive in the app; all 29 towns drawn onto a check sheet at city and street zoom with the app's own renderer; world view on Trip and Footprints; memory 164 MB | ✅ after fixes: a small map could stop the big one from loading; routes had short spurs; land and sea were too alike |
| Universal add | Add Transportation menu (5 modes), flight form, Add Restaurant → "In Lisbon" suggestions → Pastéis de Belém → appears on Day 1 and the counts update | ✅ |
| Offline | The code makes no network requests (`URLSession`, MapKit, `AsyncImage`: none found; `NWPathMonitor` only watches the connection); all map and catalog data is bundled | ✅ by inspection (the simulator was not physically disconnected) |

### App playground (`Submission/Atlas.swiftpm`)

| Check | Result |
|---|---|
| `xcodebuild` builds the generated package for the iPhone 17 simulator | ✅ No errors, no code warnings |
| The app bundle contains `world.atlasmap`, `catalog.json`, the compiled assets and icons | ✅ |
| Launches into Japan Discovery (Day 4 of 10) with the map drawn and sample data seeded | ✅ |
| The Atlas icon appears on the home screen | ✅ |
| A fresh unzip of `Atlas.zip` builds | ✅ |
| Opening it in the Swift Playground app | ❌ Not verified (not run on this Mac) |

### Not verified

- Trip Rescue and Paste Confirmation with Apple Intelligence on a real iPhone or iPad.
- Paste Confirmation with real hotel messages, and pasting with the system Paste button.
- **VoiceOver.** Not run end-to-end. Labels and traits were audited in code only.
- **Large Dynamic Type sizes, iPad layout and landscape.**
- **PhotosPicker import.** Not exercised; it needs photos in the simulator library.
- **Physical device.**
