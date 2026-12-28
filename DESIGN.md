# Atlas Design

## Principles

1. **The map is the home screen.** The trip is something you *see*. Trip, Memories and Footprints all use the same layout: a full-screen map with a content panel over it. The panel never fully hides the map, and the tab bar stays visible.
2. **One timeline.** Transport, stays, places and restaurants share one chronological list, grouped by local day. A stay is one record that shows up twice: as a check-in and as a check-out.
3. **Honest data.**
   - Atlas never invents operational status such as delays or gates.
   - It never marks a journey "completed" just because time passed. Only the user confirms.
   - Approximate routes are drawn dashed. Straight-line fallbacks are drawn dotted.
   - Sample data is labelled as illustrative.
4. **Private by default.** Everything stays on the device: there is no account and no server. A photo leaves Atlas only when you share it yourself, through the system's share sheet.
5. **Native first.** The app uses system components where they fit: Form, List, `searchable`, PhotosPicker, `sensoryFeedback` and the `Tab` API. Custom components exist only where the system has no equivalent (the offline map, the always-visible panel) or where the Field Atlas look needs them (buttons, tabs, badges).

## Visual language

**Field Atlas**: parchment, ink and thin rules, like a printed atlas or a traveler's notebook. It fits the name, and it keeps the app quiet so the places stand out. Everything is defined in `DesignTokens.swift` and `StreetMapStyle`.

- **Map.** Pale sea, parchment land, soft green parks, with lines of latitude and longitude at world zoom. Routes are drawn in ink on top.
- **Paper and rules.** Pages are paper, cards are a lighter sheet with a thin outline, and the panel's top edge has the same thin line. No textures, no fake folds.
- **Light and dark.** Dark mode is the same atlas by lamplight: the map, the panel and every colour have a dark version. The map redraws when the appearance changes.
- **Category colours**:

  | Category | Colour |
  |---|---|
  | Flight | brick red |
  | Train | forest green |
  | Road | sepia |
  | Ferry | teal |
  | Stay | ochre |
  | Place | ink blue |
  | Dining | plum |

  The same colour is used on the map, in itinerary icons and in Footprints bars. Tests check that text in these colours has a contrast of at least 4.5 : 1 on paper and on cards, in both appearances.
- **Typography.** Names and titles are set in the system serif, details in the system sans serif. Both follow Dynamic Type. Section labels are written normally, not in capitals. Times use monospaced digits.
- **Buttons.** The main action is a solid brick-red block, others are outlined. Cancel and Done stay neutral, so red never suggests a warning there.
- **Status.**
  - Status badges look like small rubber stamps and are used sparingly. Completed rows show a small check on the icon.
  - Cancelled and skipped rows are muted.
  - "+1" or "−1" in amber flags an arrival on a different local day.
- **Time zones.** Every time is shown in the local zone of the event, with its abbreviation: "10:50 AM CST → 2:25 PM JST". A small table supplies the familiar abbreviations (JST, CET, BST…) where Foundation would print "GMT+9".

## Interaction

- **Tab bar.** Trip, Memories and Footprints share one bar. Add Trip is an action, not a place, so it sits apart in its own circle. It uses the system's `.prominent` tab role on iOS 27 and the search role's placement on iOS 26.
- **Apple's corners.** Cards have the 26-point corner of the system's own lists, the panel the 38 of its sheets, and anything one line high is a capsule. Pictures use 20 and small tiles 12. Text sits 18 points inside a card, and the title above a card lines up with it. All of it is in `Metrics`. Only drawings of real things keep their own shape: stamps, the bill, the hotel.
- **One frame for every tab.** Switching tabs changes only the content. The panel keeps its height, and the title, buttons and chips stay in the same places. Opening an album or a past trip keeps the same frame too.
- **Scroll to expand.** Dragging up anywhere on the panel raises it before its content scrolls. Dragging down at the top of the content lowers it. A quick flick moves one height at a time.
- **A short trip header.** The name, one line for dates and cities, three round buttons and the filters. The year appears only when it isn't obvious. Choosing a city moves only the map, so the cities are in the map's own button, with Whole Trip and With Flights.
- **Back means back.** An item opened from a Footprints sheet or an album returns there, not to the trip's timeline.
- **Lists that add up.** Footprints groups stays by the big hotel groups, Airbnb and Other, so every stay is in the list and the rows add up to the totals. Planned stays are mentioned but not counted.
- **Panel heights.**
  - *Compact*: the header only, so the whole map is visible.
  - *Medium*: the default.
  - *Large*: maximum list space.
- **Bidirectional selection.** Tapping a row selects its map object and scrolls the map to it. Tapping a marker or route selects its row and opens a callout.
- **Zoom-dependent detail.** At world zoom you see routes and city summaries. Zooming in reveals individual places, then labels.
- **Rapid add.** After saving, "Add Another" keeps the last date and city, so a whole day of restaurants and sights can be entered quickly.
- **Empty states always offer the next action.** A new trip shows four large add tiles. With no trip at all, the app offers Create Trip and past trips.

### Memories

- **Three ways in.** The Memories tab, the small print beside an item in the timeline, and the Memories filter of a trip. All open the same viewer.
- **Sorted by the trip, not by the camera roll.** An album goes by day, then by plan, so a photo sits under the place it shows. Words stay with their photos, and a note without a photo is a card of its own.
- **Suggest, then ask.** Adding many photos shows where each would go before anything is saved. Groups and single photos can be moved.
- **Prints on the map.** Photos have a white border, on a pile when there are several, so they can't be mistaken for places.
- **Black only around photos.** The viewer is the one place without paper, so nothing tints the picture. A tap hides the text.

### Footprints

- **One card, one number, one graph.** Miles by year, a hotel with a lit window for each night, a stack of plates for each kind of food, the countries' own shapes. The whole card opens its page.
- **Pages are sheets.** They are for reading and playing with, so they get the whole screen, like Add Trip. Stays, Food, Places and Countries have a small map that follows what you tap. A flight, a hotel or a meal opens on the panel with the big map, like everywhere else, and Back returns to the sheet exactly as it was. The top of each sheet has its card's color, so it feels like the card, opened up.
- **One drawing for each page, and the drawing is the data.** A plane flies the real distance around a globe. Every key on the rack is a real stay, every stamp a place, and the bill adds up meals instead of prices. Plain lists follow underneath.
- **Our own drawings.** No airline or hotel logos, which are trademarks, and nothing borrowed from other travel apps.
- **Deep colors at night.** Large colored cards keep dark backgrounds in dark mode.
- **Nothing invented.** Time on the way says "Over 7 hours" when some journeys have no times. When there are too many nights to draw, the card says how many each window stands for.

### Plans Changed

- **One set of controls.** What Apple Intelligence understood appears in the same delay and keep controls the traveler can set by hand. Mistakes are visible and easy to correct.
- **Preview before saving.** The map can't show "moved to another day", so the preview shows one day at a time with numbered stops. The plan that moves is faded and struck through on its old day and orange on its new one.
- **Honest labels.** Text written by the model says so. Suggestions mention what Atlas doesn't know, such as opening hours.
- **No accidental apply.** "Apply to Trip" ignores taps for the first moment, because it appears where "See New Plan" was. Undo stays on the journey.

### Check My Plan

- **Show both sides.** A warning puts the two entries next to each other, so the traveler can see the problem and not just read about it.
- **Where the decision is made.** In a form, the warning sits directly above the dates, and disappears the moment they fit.
- **A suggestion, not an error.** Orange, never red. "This Is Fine" is always there, and saving is never blocked.
- **Paste Confirmation shows its sources.** Every detail has the line it came from under it and its own switch.

### Wallet, guide, lists and reminders

- **One button on the trip page.** The suitcase beside + opens a menu of the four. Each line says what it is for, then what it holds ("3 of 8 done"). They used to be a row of their own, which left the trip with 16 things to tap before its first day.
- **Say it first, prove it second.** Each guide entry leads with the answer ("Safe to drink"), then a sentence, then its source.
- **Show the schedule.** Reminders lists exactly what will come and when, instead of asking for trust.
- **Honest limits.** A country without checked facts says so. The leaving time is chosen, not guessed.

### Next-step buttons

- **One main button.** It changes with the time, so the most likely next step is always the red one. Everything else is a small button beside the others.
- **Say what will happen.** The button names the company and says when it copies a code. An arrow marks buttons that leave Atlas.
- **No dead ends.** Without a connection, Atlas shows the place or the code and offers the staff card.

### Show This to Staff

- **Made to be read by someone else.** Black on white even in dark mode, the request largest, the local language first with English under it. The screen stays awake.
- **One tap.** The button sits beside the itinerary row, not inside it, so the row still opens the journey or stay. A hotel's check-in and check-out rows each open the card on their own side. The last request used comes back next time, separately for journeys and hotels.
- **Text never breaks inside a word.** It shrinks to fit the longest word or phrase, then the card's height, and scrolls only when nothing fits.

## Empty tabs

Trip, Memories and Footprints share one empty page (`EmptyPages.swift`), so an empty app still feels like Atlas.

- **Something odd at sea.** Old atlases filled empty seas with monsters. Trip shows a suitcase that sailed without you, Memories a photo in a bottle, and Footprints an island with a couch and a fridge. They are drawn in ink on a wave line that runs across the panel.
- **Same shape every time.** Three header lines, a drawing, a headline, a short text and one hint about what to do next.
- **An arrow, not a second button.** Add Trip is already in the tab bar, so a dashed arrow points to it. On iPad the tab bar is at the top, so a button takes the arrow's place.
- **Dry, not cute.** One joke per page, and the text still says what the tab is for.
- With Reduce Motion on, the drawings stand still. VoiceOver reads a short description of each.

## Accessibility

- Every icon-only control has an accessibility label. Map markers expose their name and category as buttons.
- The panel grabber is adjustable, so VoiceOver users can swipe up or down to change the detent.
- With Reduce Motion on, camera moves happen without animation and pan momentum is disabled.
- Colour is never the only signal: modes have distinct SF Symbols, and statuses have text.
- The rating control reports the selected star.

## Known design limitations

- **Street detail only where it's bundled.** Every place in the sample trips has streets and buildings. Elsewhere the map shows coastlines, land cover, borders and big cities, but no streets. Adding areas makes the app larger; see `Tools/street_map_areas.json`.

## Credits

The idea of a full-screen trip map with a panel over it comes from travel apps such as Flighty. The look, the offline map and the features are Atlas's own.
